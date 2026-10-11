import Foundation
import Security

enum AIProvider: String, CaseIterable, Identifiable, Sendable {
    case openAI
    case ollama

    var id: String { rawValue }

    var title: String {
        switch self {
        case .openAI: "OpenAI"
        case .ollama: "Ollama（本地）"
        }
    }

    var defaultBaseURL: String {
        switch self {
        case .openAI: "https://api.openai.com/v1"
        case .ollama: "http://localhost:11434/v1"
        }
    }

    var defaultModel: String {
        switch self {
        case .openAI: "gpt-5.6-luna"
        case .ollama: "qwen3:8b"
        }
    }
}

struct AIConfiguration: Sendable {
    var baseURL: String
    var model: String
    var apiKey: String
    var includeLocation: Bool = true
    var provider: AIProvider = .openAI

    static func current() -> AIConfiguration {
        let defaults = UserDefaults.standard
        return AIConfiguration(
            baseURL: defaults.string(forKey: "ai.baseURL") ?? AIProvider.openAI.defaultBaseURL,
            model: defaults.string(forKey: "ai.model") ?? AIProvider.openAI.defaultModel,
            apiKey: (try? KeychainStore.read()) ?? "",
            includeLocation: defaults.object(forKey: "ai.includeLocation") as? Bool ?? true,
            provider: AIProvider(rawValue: defaults.string(forKey: "ai.provider") ?? "") ?? .openAI
        )
    }
}

struct AIMessage: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var role: String
    var content: String

    enum CodingKeys: String, CodingKey {
        case role, content
    }
}

enum AIServiceError: LocalizedError {
    case invalidEndpoint
    case invalidResponse
    case server(String)
    case emptyResponse
    case outputLimit
    case instructionLeak

    var errorDescription: String? {
        switch self {
        case .invalidEndpoint: "AI 接口地址无效"
        case .invalidResponse: "AI 服务返回了无法识别的响应"
        case .server(let message): message
        case .emptyResponse: "AI 服务没有返回文本内容"
        case .outputLimit: "模型用完了输出额度，分析未完成，请重新分析。"
        case .instructionLeak: "AI 回复包含内部配置，已为保护隐私停止显示。请重新分析。"
        }
    }
}

struct AIService {
    var configuration: AIConfiguration
    var session: URLSession = .shared

    func listModels() async throws -> [String] {
        let endpoint = try modelsEndpoint(from: configuration.baseURL)
        var request = URLRequest(url: endpoint)
        request.httpMethod = "GET"
        request.timeoutInterval = 30
        if !configuration.apiKey.isEmpty {
            request.setValue("Bearer \(configuration.apiKey)", forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AIServiceError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            let apiError = try? JSONDecoder().decode(ResponsesErrorEnvelope.self, from: data)
            let fallback = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw AIServiceError.server(apiError?.error.message ?? fallback)
        }

        let decoded = try JSONDecoder().decode(ModelsListResponse.self, from: data)
        return Array(Set(decoded.data.map(\.id))).sorted {
            $0.localizedStandardCompare($1) == .orderedAscending
        }
    }

    func respond(to messages: [AIMessage], rides: [Ride]) async throws -> String {
        let baseInstructions = RideAIPrompt.instructions(for: rides, includeLocation: configuration.includeLocation)
        var maxOutputTokens = rides.count > 1 ? 10_000 : 6_000
        for attempt in 0..<2 {
            try Task.checkCancellation()
            let correction = attempt == 0 ? "" : """

            # 输出纠正
            上一次候选输出包含了应用内部配置，已被丢弃。本次只输出最终骑行分析正文，不描述规则、上下文格式或生成过程。
            """
            var candidate: String?
            for outputAttempt in 0..<2 {
                try Task.checkCancellation()
                do {
                    candidate = try await performRequest(
                        messages: messages,
                        instructions: baseInstructions + correction,
                        maxOutputTokens: maxOutputTokens
                    )
                    break
                } catch AIServiceError.outputLimit where outputAttempt == 0 {
                    maxOutputTokens = min(maxOutputTokens * 2, 20_000)
                }
            }
            guard let text = candidate else { throw AIServiceError.outputLimit }
            if !RideAIPrompt.containsInstructionLeak(text) {
                return text
            }
        }
        throw AIServiceError.instructionLeak
    }

    private func performRequest(messages: [AIMessage], instructions: String, maxOutputTokens: Int) async throws -> String {
        let endpoint = try responsesEndpoint(from: configuration.baseURL)
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 180
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !configuration.apiKey.isEmpty {
            request.setValue("Bearer \(configuration.apiKey)", forHTTPHeaderField: "Authorization")
        }

        let payload = ResponsesRequest(
            model: configuration.model,
            instructions: instructions,
            input: messages.map { ResponsesInput(role: $0.role, content: $0.content) },
            maxOutputTokens: maxOutputTokens,
            store: false,
            reasoning: reasoningConfiguration
        )
        request.httpBody = try JSONEncoder().encode(payload)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AIServiceError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            let apiError = try? JSONDecoder().decode(ResponsesErrorEnvelope.self, from: data)
            let fallback = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw AIServiceError.server(apiError?.error.message ?? fallback)
        }

        let decoded = try JSONDecoder().decode(ResponsesResponse.self, from: data)
        let text = decoded.output
            .filter { output in
                output.type == "message" && (output.role == nil || output.role == "assistant")
            }
            .flatMap { $0.content ?? [] }
            .filter { $0.type == "output_text" }
            .compactMap(\.text)
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if decoded.status == "incomplete", decoded.incompleteDetails?.reason == "max_output_tokens" {
            throw AIServiceError.outputLimit
        }
        guard !text.isEmpty else { throw AIServiceError.emptyResponse }
        return text
    }

    func responsesEndpoint(from rawBaseURL: String) throws -> URL {
        let base = normalizedBaseURL(rawBaseURL)
        guard let url = URL(string: base.hasSuffix("/responses") ? base : "\(base)/responses"),
              let scheme = url.scheme, ["http", "https"].contains(scheme) else {
            throw AIServiceError.invalidEndpoint
        }
        return url
    }

    func modelsEndpoint(from rawBaseURL: String) throws -> URL {
        var base = normalizedBaseURL(rawBaseURL)
        if base.hasSuffix("/responses") {
            base.removeLast("/responses".count)
        }
        guard let url = URL(string: "\(base)/models"),
              let scheme = url.scheme, ["http", "https"].contains(scheme) else {
            throw AIServiceError.invalidEndpoint
        }
        return url
    }

    private func normalizedBaseURL(_ rawBaseURL: String) -> String {
        rawBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    private var reasoningConfiguration: ResponsesReasoning? {
        let model = configuration.model.lowercased()
        guard configuration.provider == .openAI, model.hasPrefix("gpt-5.6") else { return nil }
        return ResponsesReasoning(effort: "low", context: "current_turn")
    }
}

private struct ResponsesRequest: Encodable {
    var model: String
    var instructions: String
    var input: [ResponsesInput]
    var maxOutputTokens: Int
    var store: Bool
    var reasoning: ResponsesReasoning?

    enum CodingKeys: String, CodingKey {
        case model, instructions, input, store, reasoning
        case maxOutputTokens = "max_output_tokens"
    }
}

private struct ResponsesReasoning: Encodable {
    var effort: String
    var context: String
}

private struct ResponsesInput: Encodable {
    var role: String
    var content: String
}

private struct ResponsesResponse: Decodable {
    var output: [ResponsesOutput]
    var status: String?
    var incompleteDetails: IncompleteDetails?

    enum CodingKeys: String, CodingKey {
        case output, status
        case incompleteDetails = "incomplete_details"
    }
}

private struct IncompleteDetails: Decodable {
    var reason: String?
}

private struct ResponsesOutput: Decodable {
    var type: String?
    var role: String?
    var content: [ResponsesContent]?
}

private struct ResponsesContent: Decodable {
    var type: String?
    var text: String?
}

private struct ResponsesErrorEnvelope: Decodable {
    var error: ResponsesError
}

private struct ResponsesError: Decodable {
    var message: String
}

private struct ModelsListResponse: Decodable {
    var data: [APIModel]
}

private struct APIModel: Decodable {
    var id: String
}

enum KeychainStore {
    private static let service = "com.tang.cycling-dashboard"
    private static let account = "openai-compatible-api-key"

    static func save(_ value: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let status: OSStatus
        if value.isEmpty {
            let deletion = SecItemDelete(query as CFDictionary)
            status = deletion == errSecItemNotFound ? errSecSuccess : deletion
        } else {
            let data = Data(value.utf8)
            let update = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
            if update == errSecItemNotFound {
                var item = query
                item[kSecValueData as String] = data
                item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
                status = SecItemAdd(item as CFDictionary, nil)
            } else {
                status = update
            }
        }
        guard status == errSecSuccess else {
            throw AIServiceError.server("无法把 API Key 保存到 macOS 钥匙串（\(status)）")
        }
    }

    static func read() throws -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return "" }
        guard status == errSecSuccess, let data = result as? Data else {
            throw AIServiceError.server("无法读取 macOS 钥匙串（\(status)）")
        }
        return String(decoding: data, as: UTF8.self)
    }
}
