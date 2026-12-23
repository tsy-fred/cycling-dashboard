import SwiftUI
import AppKit

final class AnalysisSessions {
    var conversations: [[String]: (messages: [AIMessage], draft: String, saved: Set<UUID>)] = [:]
    var selection: [String: Set<String>] = [:]
}

struct AIAnalysisView: View {
    @Binding var primaryRide: Ride?
    @Binding var pinned: Bool
    let sessions: AnalysisSessions
    @State private var activeKey: [String] = []

    var onClose: () -> Void

    @Environment(DataStore.self) private var store
    @AppStorage("ai.provider") private var providerRaw = AIProvider.openAI.rawValue
    @AppStorage("ai.includeLocation") private var includeLocation = true
    @AppStorage("ai.baseURL") private var baseURL = AIProvider.openAI.defaultBaseURL
    @State private var selectedRideIDs: Set<String> = []
    @State private var messages: [AIMessage] = []
    @State private var input = ""
    @State private var isSending = false
    @State private var errorMessage: String?
    @State private var showRidePicker = false
    @State private var showPrimaryPicker = false
    @State private var savedMessageIDs: Set<UUID> = []
    @State private var copiedMessageID: UUID?
    @State private var requestTask: Task<Void, Never>?
    @State private var requestID: UUID?
    @State private var pendingQuestion: String?

    private var provider: AIProvider {
        AIProvider(rawValue: providerRaw) ?? .openAI
    }

    private var selectedRides: [Ride] {
        guard let primaryRide else { return [] }
        let comparisons = store.rides
            .filter { selectedRideIDs.contains($0.id) && $0.id != primaryRide.id }
            .sorted { ridePrecedes($1, $0) }
        guard let current = store.rides.first(where: { $0.id == primaryRide.id }) else { return [] }
        return [current] + comparisons
    }

    var body: some View {
        VStack(spacing: 0) {
            panelHeader
            Divider()
            if primaryRide == nil {
                emptyState
            } else {
                conversation
                Divider()
                composer
            }
        }
        .background(AppTheme.background)
        .sheet(isPresented: $showPrimaryPicker) {
            AIPrimaryRidePicker(rides: store.rides) { ride in
                pinned = true
                primaryRide = ride
            }
        }
        .sheet(isPresented: $showRidePicker) {
            if let primaryRide {
                AIComparisonRidePicker(
                    primaryRide: primaryRide,
                    rides: store.rides,
                    initialSelection: selectedRideIDs
                ) { selection in
                    guard selection != selectedRideIDs else { return }
                    selectedRideIDs = selection
                    switchContext()
                }
            }
        }
        .task(id: primaryRide?.id) {
            if let primaryRide {
                selectedRideIDs = (sessions.selection[primaryRide.id] ?? [primaryRide.id]).intersection(store.rides.map(\.id))
            } else { selectedRideIDs = [] }
            switchContext()
        }
        .onChange(of: store.rides.map(\.id)) { _, ids in
            if let primaryRide, !ids.contains(primaryRide.id) {
                stopRequest()
                self.primaryRide = nil
                messages = []
            } else if !selectedRideIDs.isSubset(of: Set(ids)) {
                selectedRideIDs.formIntersection(Set(ids))
                switchContext()
            }
        }
        .onDisappear { cacheConversation() }
    }

    private var panelHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .foregroundStyle(AppTheme.accentInk)
                Text("AI 骑行分析")
                    .font(.sectionTitle)
                    .foregroundStyle(AppTheme.text)
                Spacer()
                Button {
                    pinned.toggle()
                } label: {
                    Label(pinned ? "取消固定" : "固定分析对象", systemImage: pinned ? "pin.fill" : "pin")
                        .labelStyle(.iconOnly)
                }.buttonStyle(.plain).help(pinned ? "取消固定" : "固定分析对象")
                Button(action: onClose) {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.plain)
                .help("关闭 AI 侧栏")
                .accessibilityLabel("关闭 AI 侧栏")
            }

            HStack(spacing: 8) {
                Button {
                    showPrimaryPicker = true
                } label: {
                    Label(primaryRide == nil ? "选择主骑行" : "更换主骑行", systemImage: "bicycle")
                }
                .buttonStyle(.bordered)

                if primaryRide != nil {
                    Button {
                        showRidePicker = true
                    } label: {
                        Label("添加对比", systemImage: "plus")
                    }
                    .buttonStyle(.bordered)
                    .disabled(isSending)

                    Button {
                        messages = []
                        requestAnalysis()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                    .disabled(isSending)
                    .help("重新分析")
                    .accessibilityLabel("重新分析")
                }
            }
            .controlSize(.small)
        }
        .padding(16)
        .background(AppTheme.surface)
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("选择一条骑行开始", systemImage: "bicycle.circle")
        } description: {
            Text("AI 会分析主骑行，也可以加入其他路线或日期的骑行进行对比。")
        } actions: {
            Button("选择主骑行") { showPrimaryPicker = true }
                .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    privacyBanner
                    analysisScope
                    if let main = selectedRides.first {
                        if selectedRides.count == 2 {
                            let other = selectedRides[1]
                            VStack(alignment: .leading, spacing: 10) {
                                Label("本次变化", systemImage: "arrow.left.arrow.right")
                                    .font(.headline).foregroundStyle(AppTheme.accentInk)
                                VStack(spacing: 8) {
                                    LabeledContent("里程", value: String(format: "%+.1f km", main.distanceKm - other.distanceKm))
                                    LabeledContent("均速", value: String(format: "%+.1f km/h", main.avgSpeedKmh - other.avgSpeedKmh))
                                    if main.avgHr > 0 && other.avgHr > 0 {
                                        LabeledContent("心率", value: String(format: "%+.0f bpm", main.avgHr - other.avgHr))
                                    }
                                }.monospacedDigit()
                            }.padding(14).background(AppTheme.accentWash, in: .rect(cornerRadius: 13))
                        }
                        if let previous = store.rides.filter({ !$0.route.isEmpty && $0.route == main.route && ridePrecedes($0, main) }).max(by: ridePrecedes),
                           selectedRideIDs == [main.id] {
                            Button("对比同路线上一次 · " + previous.date) {
                                selectedRideIDs = [main.id, previous.id]
                                switchContext()
                            }.disabled(isSending)
                        }
                        if messages.isEmpty && !isSending && errorMessage == nil {
                            Button { requestAnalysis() } label: {
                                Label("开始 AI 分析", systemImage: "sparkles").frame(maxWidth: .infinity)
                            }.buttonStyle(.borderedProminent).controlSize(.large).tint(AppTheme.action)
                        }
                    }
                    ForEach(messages) { message in
                        messageBubble(message)
                            .id(message.id)
                    }
                    if let pendingQuestion {
                        Text(pendingQuestion)
                            .textSelection(.enabled)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .background(AppTheme.primary.opacity(0.18))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    if isSending {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("正在分析骑行数据…")
                        }
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.textMuted)
                        .padding(.vertical, 8)
                    }
                    if let errorMessage {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(errorMessage)
                                .foregroundStyle(AppTheme.danger)
                            Button("重试") { retryQuestion() }
                                .disabled(isSending)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(AppTheme.danger.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
                .padding(16)
            }
            .onChange(of: messages.count) { _, _ in
                if let last = messages.last {
                    withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }
        }
    }

    private var privacyBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: provider == .ollama ? "desktopcomputer" : "lock.shield")
                .foregroundStyle(AppTheme.accentInk)
            Text(dataScopeLabel)
                .font(.caption)
                .foregroundStyle(AppTheme.textMuted)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var dataScopeLabel: String {
        let destination = URL(string: baseURL.trimmingCharacters(in: .whitespacesAndNewlines))?.host ?? "所配置的 AI 服务"
        return includeLocation
            ? "\(destination) · 含抽样路线位置"
            : "\(destination) · 不含 GPS 坐标"
    }

    private var analysisScope: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("分析范围", systemImage: "rectangle.stack")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(selectedRides.count) 条")
                    .font(.caption)
                    .foregroundStyle(AppTheme.textMuted)
            }
            ForEach(Array(selectedRides.enumerated()), id: \.element.id) { index, item in
                HStack(spacing: 8) {
                    Circle()
                        .fill(index == 0 ? AppTheme.primary : AppTheme.secondary)
                        .frame(width: 6, height: 6)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(index == 0 ? "主骑行" : "对比 \(index)")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(index == 0 ? AppTheme.primary : AppTheme.secondary)
                        Text("\(item.route.isEmpty ? "未命名路线" : item.route) · \(item.date)")
                            .font(.caption)
                            .foregroundStyle(AppTheme.text)
                            .lineLimit(1)
                    }
                }
            }
        }
        .padding(12)
        .background(AppTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func messageBubble(_ message: AIMessage) -> some View {
        VStack(alignment: message.role == "user" ? .trailing : .leading, spacing: 6) {
            HStack {
                if message.role == "user" { Spacer(minLength: 44) }
                Text(message.content)
                    .textSelection(.enabled)
                    .foregroundStyle(AppTheme.text)
                    .padding(12)
                    .background(message.role == "user" ? AppTheme.primary.opacity(0.18) : AppTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                if message.role != "user" { Spacer(minLength: 12) }
            }

            if message.role == "assistant" {
                HStack(spacing: 12) {
                    Button {
                        copyMessage(message)
                    } label: {
                        Label(copiedMessageID == message.id ? "已复制" : "复制", systemImage: copiedMessageID == message.id ? "checkmark" : "doc.on.doc")
                    }
                    Button {
                        saveMessage(message)
                    } label: {
                        Label(savedMessageIDs.contains(message.id) ? "已保存" : "保存到骑行", systemImage: savedMessageIDs.contains(message.id) ? "checkmark.circle.fill" : "bookmark")
                    }
                    .disabled(savedMessageIDs.contains(message.id) || primaryRide == nil)
                }
                .buttonStyle(.borderless)
                .controlSize(.small)
                .foregroundStyle(AppTheme.textMuted)
            }
        }
        .frame(maxWidth: .infinity, alignment: message.role == "user" ? .trailing : .leading)
    }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("继续追问…", text: $input, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(1...4)
                .disabled(isSending)
                .onSubmit { sendInput() }
            if isSending {
                Button("停止") { stopRequest() }
                    .buttonStyle(.bordered)
            }
            Button {
                sendInput()
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.title2)
            }
            .buttonStyle(.plain)
            .foregroundStyle(AppTheme.primary)
            .disabled(isSending || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityLabel("发送")
        }
        .padding(14)
        .background(AppTheme.surface)
    }

    private func cacheConversation() {
        stopRequest()
        guard let primary = activeKey.first else { return }
        sessions.selection[primary] = Set(activeKey)
        sessions.conversations[activeKey] = (messages, input, savedMessageIDs)
    }

    private func switchContext() {
        cacheConversation()
        activeKey = selectedRides.map(\.id)
        let previous = sessions.conversations[activeKey]
        messages = previous?.messages ?? []
        input = previous?.draft ?? ""
        savedMessageIDs = previous?.saved ?? []
        copiedMessageID = nil
    }

    private func copyMessage(_ message: AIMessage) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(message.content, forType: .string)
        copiedMessageID = message.id
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            if copiedMessageID == message.id { copiedMessageID = nil }
        }
    }

    private func saveMessage(_ message: AIMessage) {
        guard let primaryRide else { return }
        let comparisons = selectedRides.dropFirst().map(\.id)
        guard store.addAINote(
            rideID: primaryRide.id,
            content: message.content,
            comparisonRideIDs: Array(comparisons)
        ) != nil else { return }
        savedMessageIDs.insert(message.id)
    }

    @MainActor
    private func requestAnalysis() {
        guard !selectedRides.isEmpty, messages.isEmpty, !isSending else { return }
        let request = selectedRides.count == 1
            ? "请分析主骑行，并给出最值得关注的问题和下一次骑行建议。"
            : "请以主骑行为重点，对比当前选择的 \(selectedRides.count - 1) 条骑行，指出关键变化、可能原因和下一次建议。"
        send(request)
    }

    @MainActor
    private func sendInput() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isSending, !selectedRides.isEmpty else { return }
        input = ""
        send(text)
    }

    @MainActor
    private func retryQuestion() {
        guard let pendingQuestion, !isSending else { return }
        send(pendingQuestion)
    }

    @MainActor
    private func stopRequest() {
        requestID = nil
        requestTask?.cancel()
        requestTask = nil
        isSending = false
        if let pendingQuestion {
            input = pendingQuestion
        }
        pendingQuestion = nil
        errorMessage = nil
    }

    @MainActor
    private func send(_ text: String) {
        guard !isSending, !selectedRides.isEmpty else { return }
        pendingQuestion = text
        let config = AIConfiguration.current()
        if provider == .openAI && config.apiKey.isEmpty {
            errorMessage = "请先在统一设置的 AI 页填写 OpenAI API Key，或切换为本地 Ollama。"
            return
        }

        // 只有成功完成的一问一答进入历史；失败重试不重复追加问题。
        let question = AIMessage(role: "user", content: text)
        let history = messages + [question]
        let rides = selectedRides
        let primaryID = primaryRide?.id
        let id = UUID()
        requestID = id
        isSending = true
        errorMessage = nil
        requestTask = Task { @MainActor in
            defer {
                if requestID == id {
                    isSending = false
                    requestTask = nil
                    requestID = nil
                }
            }
            do {
                let response = try await AIService(configuration: config).respond(to: history, rides: rides)
                guard !Task.isCancelled, requestID == id, primaryRide?.id == primaryID else { return }
                messages.append(contentsOf: [question, AIMessage(role: "assistant", content: response)])
                pendingQuestion = nil
            } catch {
                guard !Task.isCancelled, requestID == id, primaryRide?.id == primaryID else { return }
                errorMessage = error.localizedDescription
            }
        }
    }
}

private struct AIPrimaryRidePicker: View {
    var rides: [Ride]
    var onSelect: (Ride) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    private var candidates: [Ride] {
        rides
            .filter {
                let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
                return query.isEmpty || $0.route.localizedCaseInsensitiveContains(query) || $0.date.contains(query)
            }
            .sorted { ridePrecedes($1, $0) }
    }

    var body: some View {
        NavigationStack {
            List(candidates) { ride in
                Button {
                    onSelect(ride)
                    dismiss()
                } label: {
                    rideLabel(ride, symbol: "bicycle.circle")
                }
                .buttonStyle(.plain)
            }
            .overlay {
                if candidates.isEmpty { ContentUnavailableView.search(text: searchText) }
            }
            .searchable(text: $searchText, prompt: "搜索路线名或日期")
            .navigationTitle("选择主骑行")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
        .frame(minWidth: 620, minHeight: 580)
    }
}

private struct AIComparisonRidePicker: View {
    var primaryRide: Ride
    var rides: [Ride]
    var onApply: (Set<String>) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    @State private var draftSelection: Set<String>

    init(primaryRide: Ride, rides: [Ride], initialSelection: Set<String>, onApply: @escaping (Set<String>) -> Void) {
        self.primaryRide = primaryRide
        self.rides = rides
        self.onApply = onApply
        _draftSelection = State(initialValue: initialSelection.union([primaryRide.id]))
    }

    private var candidates: [Ride] {
        rides
            .filter { ride in
                guard ride.id != primaryRide.id else { return false }
                let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
                return query.isEmpty || ride.route.localizedCaseInsensitiveContains(query) || ride.date.contains(query)
            }
            .sorted { ridePrecedes($1, $0) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("主骑行（固定）") {
                    rideLabel(primaryRide, symbol: "star.circle.fill")
                }
                Section("可添加的其他骑行") {
                    ForEach(candidates) { candidate in
                        Button {
                            if draftSelection.contains(candidate.id) {
                                draftSelection.remove(candidate.id)
                            } else {
                                draftSelection.insert(candidate.id)
                            }
                        } label: {
                            rideLabel(candidate, symbol: draftSelection.contains(candidate.id) ? "checkmark.circle.fill" : "circle")
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .overlay {
                if candidates.isEmpty && !searchText.isEmpty { ContentUnavailableView.search(text: searchText) }
            }
            .searchable(text: $searchText, prompt: "搜索路线名或日期")
            .navigationTitle("添加对比骑行")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("应用（\(max(0, draftSelection.count - 1)) 条对比）") {
                        onApply(draftSelection.union([primaryRide.id]))
                        dismiss()
                    }
                }
            }
        }
        .frame(minWidth: 620, minHeight: 580)
    }
}

private func rideLabel(_ ride: Ride, symbol: String) -> some View {
    HStack(spacing: 12) {
        Image(systemName: symbol)
            .foregroundStyle(AppTheme.accentInk)
            .font(.title3)
        VStack(alignment: .leading, spacing: 3) {
            Text(ride.route.isEmpty ? "未命名路线" : ride.route)
                .foregroundStyle(AppTheme.text)
            Text("\(ride.date) · \(String(format: "%.1f", ride.distanceKm)) km · 均速 \(String(format: "%.1f", ride.avgSpeedKmh)) km/h")
                .font(.caption)
                .foregroundStyle(AppTheme.textMuted)
        }
        Spacer()
    }
    .contentShape(Rectangle())
    .padding(.vertical, 4)
}
