import SwiftUI

struct AISettingsView: View {
    @State private var providerRaw = AIProvider.openAI.rawValue
    @State private var baseURL = AIProvider.openAI.defaultBaseURL
    @State private var model = AIProvider.openAI.defaultModel
    @State private var includeLocation = true
    @State private var apiKey = ""
    @State private var errorMessage: String?
    @State private var availableModels: [String] = []
    @State private var isLoadingModels = false
    @State private var modelsStatus: String?
    @State private var didLoadKey = false
    @State private var savedValues: [String] = []

    private var currentValues: [String] {
        [providerRaw, baseURL, model, apiKey, String(includeLocation)]
    }

    private var hasUnsavedChanges: Bool { didLoadKey && currentValues != savedValues }

    private var provider: AIProvider {
        AIProvider(rawValue: providerRaw) ?? .openAI
    }

    private var modelOptions: [String] {
        availableModels.contains(model) || model.isEmpty ? availableModels : [model] + availableModels
    }

    var body: some View {
        Form {
            Section("AI 服务") {
                Picker("服务", selection: Binding(
                    get: { providerRaw },
                    set: { newValue in
                        providerRaw = newValue
                        let selected = AIProvider(rawValue: newValue) ?? .openAI
                        baseURL = selected.defaultBaseURL
                        model = selected.defaultModel
                        availableModels = []
                        modelsStatus = nil
                        errorMessage = nil
                    }
                )) {
                    ForEach(AIProvider.allCases) { provider in
                        Text(provider.title).tag(provider.rawValue)
                    }
                }
                .pickerStyle(.segmented)


                TextField("接口地址", text: $baseURL)
                    .textFieldStyle(.roundedBorder)

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    TextField("模型", text: $model)
                        .textFieldStyle(.roundedBorder)
                    Button {
                        Task { await fetchModels() }
                    } label: {
                        if isLoadingModels {
                            ProgressView()
                                .controlSize(.small)
                                .frame(width: 72)
                        } else {
                            Label("获取模型", systemImage: "arrow.triangle.2.circlepath")
                        }
                    }
                    .disabled(isLoadingModels || baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (provider == .openAI && apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
                    .help("使用当前连接信息获取可用模型")
                }

                if !availableModels.isEmpty {
                    Picker("可用模型", selection: $model) {
                        ForEach(modelOptions, id: \.self) { modelID in
                            Text(modelID).tag(modelID)
                        }
                    }
                    .pickerStyle(.menu)
                }
            }

            Section("访问凭证") {
                SecureField(provider == .openAI ? "OpenAI API Key" : "API Key（本地通常留空）", text: $apiKey)
                    .textFieldStyle(.roundedBorder)

                HStack {
                    Button("保存 AI 设置") { save() }
                        .buttonStyle(.borderedProminent)
                        .disabled(!didLoadKey || !hasUnsavedChanges || baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button("还原") { restoreSavedValues() }
                        .disabled(!hasUnsavedChanges)
                    Spacer()
                    if let modelsStatus {
                        Text(modelsStatus)
                            .font(.caption)
                            .foregroundStyle(AppTheme.success)
                    }
                }

                Text(hasUnsavedChanges ? "有未保存的修改；保存后才会用于 AI 分析。" : "AI 配置点击保存后生效；外观和保养设置修改后立即生效。")
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)

                if let errorMessage {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(AppTheme.danger)
                }
            }

            Section("发送给 AI 的骑行数据") {
                Toggle("包含路线位置", isOn: $includeLocation)
                Text(includeLocation
                     ? "会发送最多 32 个按时间顺序抽样的 GPS 点及对应速度、心率、海拔和踏频，坐标约保留到 10 米精度。"
                     : "不会发送 GPS 坐标；路线名称仍会作为骑行标签发送。")

                DisclosureGroup("查看完整数据范围") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("• 路线名称、日期、距离、移动时间和热量")
                        Text("• 速度、心率、海拔、踏频及心率区间")
                        Text("• 五等分时序统计、波动值和骑手备注")
                        Text(includeLocation ? "• 抽样路线坐标及对应传感器值（已开启）" : "• 路线坐标（未开启）")
                        Text("不会上传 FIT 文件，也不会读取或上传 Markdown 文件。")
                    }
                    .padding(.top, 4)
                }
            }
            .font(.caption)
            .foregroundStyle(AppTheme.textMuted)

            Section("隐私与存储") {
                if provider == .ollama {
                    Text("请先拉取所选模型。请求发往上方配置的接口地址；使用 localhost 或 127.0.0.1 时连接本机，填写远程地址则会向该服务发送骑行数据。")
                } else {
                    Text("API Key 只保存在 macOS 钥匙串。Responses 请求使用 store=false；OpenAI 仍可能按账号的数据控制策略保留安全监测日志。")
                }
            }
            .font(.caption)
            .foregroundStyle(AppTheme.textMuted)
        }
        .formStyle(.grouped)
        .padding(20)
        .onChange(of: baseURL) { _, _ in
            availableModels = []
            if hasUnsavedChanges { modelsStatus = nil }
        }
        .onChange(of: apiKey) { _, _ in
            availableModels = []
            if hasUnsavedChanges { modelsStatus = nil }
        }
        .onChange(of: currentValues) { _, _ in
            if hasUnsavedChanges { modelsStatus = nil; errorMessage = nil }
        }
        .task {
            guard !didLoadKey else { return }
            let defaults = UserDefaults.standard
            providerRaw = defaults.string(forKey: "ai.provider") ?? AIProvider.openAI.rawValue
            baseURL = defaults.string(forKey: "ai.baseURL") ?? AIProvider.openAI.defaultBaseURL
            model = defaults.string(forKey: "ai.model") ?? AIProvider.openAI.defaultModel
            includeLocation = defaults.object(forKey: "ai.includeLocation") as? Bool ?? true
            do {
                apiKey = try KeychainStore.read()
                didLoadKey = true
                savedValues = currentValues
            } catch {
                errorMessage = "无法读取已保存的凭证：\(error.localizedDescription)"
            }
        }
    }

    private func save() {
        do {
            let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
            try KeychainStore.save(key)
            baseURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            model = model.trimmingCharacters(in: .whitespacesAndNewlines)
            apiKey = key
            let defaults = UserDefaults.standard
            defaults.set(providerRaw, forKey: "ai.provider")
            defaults.set(baseURL, forKey: "ai.baseURL")
            defaults.set(model, forKey: "ai.model")
            defaults.set(includeLocation, forKey: "ai.includeLocation")
            savedValues = currentValues
            modelsStatus = "AI 设置已保存。"
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func restoreSavedValues() {
        guard savedValues.count == 5 else { return }
        providerRaw = savedValues[0]
        baseURL = savedValues[1]
        model = savedValues[2]
        apiKey = savedValues[3]
        includeLocation = savedValues[4] == "true"
        availableModels = []
        errorMessage = nil
        modelsStatus = nil
    }

    @MainActor
    private func fetchModels() async {
        let requestedURL = baseURL
        let requestedProvider = providerRaw
        let requestedKey = apiKey
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard provider != .openAI || !key.isEmpty else {
            errorMessage = "请先填写 OpenAI API Key。"
            return
        }

        isLoadingModels = true
        errorMessage = nil
        modelsStatus = nil
        defer { isLoadingModels = false }

        do {
            let models = try await AIService(
                configuration: AIConfiguration(
                    baseURL: baseURL.trimmingCharacters(in: .whitespacesAndNewlines),
                    model: model,
                    apiKey: key,
                    provider: provider
                )
            ).listModels()
            guard baseURL == requestedURL, providerRaw == requestedProvider, apiKey == requestedKey else { return }
            availableModels = models
            modelsStatus = availableModels.isEmpty
                ? "没有返回可用模型，可继续手动填写。"
                : "已获取 \(availableModels.count) 个可用模型。"
        } catch {
            guard baseURL == requestedURL, providerRaw == requestedProvider, apiKey == requestedKey else { return }
            availableModels = []
            errorMessage = "获取模型失败：\(error.localizedDescription)"
        }
    }
}
