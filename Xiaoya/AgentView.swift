import SwiftUI

// ============================================================
//  AI 助手页 —— 沉浸式对话 + 全主题高对比适配
// ============================================================
struct AgentView: View {
    @StateObject private var agent = AgentModel()
    @EnvironmentObject var vm: AppModel
    @FocusState private var inputFocused: Bool
    @State private var showClear = false

    private let quickPrompts = [
        "今天还有哪些课",
        "检查当前签到状态",
        "帮我生成今日监控时段",
    ]

    var body: some View {
        VStack(spacing: 0) {
            header
            Sep()
            conversation
            errorBar
            inputBar
        }
        .hardBackdrop(0.55)
        .onAppear { AppModelHolder.shared = vm }
        .sheet(isPresented: Binding(
            get: { agent.showSettings },
            set: { agent.showSettings = $0 }
        )) {
            AgentSettingsSheet(agent: agent)
                .environmentObject(vm)
        }
        .confirmationDialog("清空全部对话？", isPresented: $showClear) {
            Button("清空", role: .destructive) { agent.clear() }
            Button("取消", role: .cancel) {}
        }
    }

    // ---------------- 顶栏 ----------------
    private var header: some View {
        HStack(spacing: S.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text("AI 助手")
                    .font(.xy(T.h1, .bold))
                    .foregroundColor(A.ink)
                    .tracking(-0.4)
                HStack(spacing: 6) {
                    Circle()
                        .fill(agent.configured ? A.green : A.orange)
                        .frame(width: 6, height: 6)
                    Text(agent.configured
                         ? "\(agent.model) · \(agent.personaName)"
                         : "未配置模型")
                        .font(.xy(T.caption, .medium))
                        .foregroundColor(agent.configured ? A.stone : A.orange)
                        .lineLimit(1)
                }
            }

            Spacer()

            if !agent.messages.isEmpty {
                Button {
                    Haptic.tap()
                    showClear = true
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(A.stone)
                        .frame(width: 36, height: 36)
                        .background(A.card)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(A.border, lineWidth: 0.6))
                }
                .buttonStyle(PressableStyle())
                .hit44()
            }

            Button {
                Haptic.tap()
                agent.showSettings = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(A.graphite)
                    .frame(width: 36, height: 36)
                    .background(A.card)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(A.border, lineWidth: 0.6))
            }
            .buttonStyle(PressableStyle())
            .hit44()
        }
        .padding(.horizontal, S.page)
        .padding(.top, S.s)
        .padding(.bottom, S.m)
    }

    // ---------------- 对话区 ----------------
    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: S.m) {
                    if agent.messages.isEmpty {
                        emptyState
                    }
                    ForEach(Array(agent.messages.enumerated()), id: \.element.id) { _, m in
                        if m.role != .system {
                            bubble(m).id(m.id)
                        }
                    }
                    Spacer().frame(height: 8)
                }
                .padding(.horizontal, S.page)
                .padding(.top, S.l)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: agent.messages.count) { _, _ in
                if let last = agent.messages.last {
                    withAnimation(.easeOut(duration: 0.2)) {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }
            .onChange(of: agent.messages.last?.text) { _, _ in
                if let last = agent.messages.last {
                    proxy.scrollTo(last.id, anchor: .bottom)
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: S.l) {
            EmptyState(
                icon: "sparkles",
                title: agent.configured ? "有什么可以帮你" : "连接一个模型",
                detail: agent.configured
                    ? "支持查询课表、签到状态与开关监控"
                    : "配置任意 OpenAI 兼容接口即可开始对话",
                actionTitle: agent.configured ? nil : "配置 API",
                action: agent.configured ? nil : { agent.showSettings = true }
            )

            if agent.configured {
                VStack(spacing: S.s) {
                    ForEach(quickPrompts, id: \.self) { prompt in
                        Button {
                            Haptic.tap()
                            agent.input = prompt
                            Task { await agent.send() }
                        } label: {
                            HStack {
                                Text(prompt)
                                    .font(.xy(T.label, .medium))
                                    .foregroundColor(A.graphite)
                                Spacer()
                                Image(systemName: "arrow.up.right")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(A.stone)
                            }
                            .padding(.horizontal, 14)
                            .frame(height: 42)
                            .xyCard(S.radiusMd)
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
                .padding(.horizontal, S.s)
            }
        }
        .padding(.top, 24)
    }

    private func bubble(_ m: AgentAPI.Message) -> some View {
        let isUser = m.role == .user
        let isToolResult = m.role == .tool
        return HStack {
            if isUser { Spacer(minLength: 44) }
            VStack(alignment: .leading, spacing: 4) {
                if isToolResult {
                    HStack(spacing: 5) {
                        Image(systemName: "wrench.and.screwdriver")
                            .font(.system(size: 10, weight: .semibold))
                        Text("工具调用")
                            .font(.xy(T.micro, .semibold))
                    }
                    .foregroundColor(A.orange)
                }
                Text(m.text.isEmpty && m.streaming ? "…" : m.text)
                    .font(.xy(T.body))
                    .foregroundColor(isToolResult ? A.graphite
                                     : (m.failed ? A.red : (isUser ? A.paper : A.ink)))
                    .lineSpacing(4)
                    .textSelection(.enabled)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                isToolResult ? A.orangeSoft
                : (isUser ? A.blue : (m.failed ? A.redSoft : A.card))
            )
            .clipShape(RoundedRectangle(cornerRadius: S.radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: S.radius, style: .continuous)
                    .stroke(isToolResult ? A.orange.opacity(0.32) : (isUser ? .clear : A.border),
                            lineWidth: 0.6)
            )
            if !isUser { Spacer(minLength: 44) }
        }
    }

    // ---------------- 错误条 ----------------
    @ViewBuilder
    private var errorBar: some View {
        if !agent.errorText.isEmpty {
            HStack(spacing: S.s) {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.system(size: T.label))
                    .foregroundColor(A.red)
                Text(agent.errorText)
                    .font(.xy(T.caption))
                    .foregroundColor(A.red)
                    .lineLimit(3)
                Spacer(minLength: 0)
                Button {
                    agent.errorText = ""
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(A.stone)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, S.page)
            .padding(.vertical, S.s)
            .background(A.redSoft)
        }
    }

    // ---------------- 输入栏 ----------------
    private var inputBar: some View {
        let canSend = !agent.input.trimmingCharacters(in: .whitespaces).isEmpty
        return VStack(spacing: 0) {
            Sep()
            HStack(alignment: .bottom, spacing: S.s) {
                TextField("发消息…", text: $agent.input, axis: .vertical)
                    .font(.xy(T.body))
                    .foregroundColor(A.ink)
                    .lineLimit(1...5)
                    .focused($inputFocused)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(A.card)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(A.border, lineWidth: 0.6)
                    )

                if agent.streaming {
                    Button {
                        Haptic.tap()
                        agent.stop()
                    } label: {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(A.paper)
                            .frame(width: 40, height: 40)
                            .background(A.orange)
                            .clipShape(Circle())
                    }
                    .buttonStyle(PressableStyle())
                } else {
                    Button {
                        Haptic.tap()
                        inputFocused = false
                        Task { await agent.send() }
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(canSend ? A.paper : A.stone)
                            .frame(width: 40, height: 40)
                            .background(canSend ? A.blue : A.cardAlt)
                            .clipShape(Circle())
                    }
                    .buttonStyle(PressableStyle())
                    .disabled(!canSend)
                }
            }
            .padding(.horizontal, S.page)
            .padding(.vertical, 10)
        }
        .background(A.paper)
    }
}

// ============================================================
//  AI 设置面板（自动跟随当前主题深浅色）
// ============================================================
struct AgentSettingsSheet: View {
    @ObservedObject var agent: AgentModel
    @EnvironmentObject var vm: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: S.xl) {
                    apiSection
                    modelSection
                    personaSection
                    behaviorSection
                    Spacer().frame(height: 24)
                }
                .padding(S.page)
            }
            .hardBackdrop()
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("AI 设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        agent.saveConfig()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .foregroundColor(A.green)
                }
            }
        }
    }

    private var apiSection: some View {
        PlainGroup("接口") {
            Panel {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Base URL")
                        .font(.xy(T.caption, .medium))
                        .foregroundColor(A.stone)
                    TextField("https://api.deepseek.com", text: $agent.baseURL)
                        .font(.system(size: 14, design: .monospaced))
                        .foregroundColor(A.ink)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                }
                .padding(.horizontal, S.card)
                .padding(.vertical, S.m)

                Sep(startInset: S.card)

                VStack(alignment: .leading, spacing: 6) {
                    Text("API Key")
                        .font(.xy(T.caption, .medium))
                        .foregroundColor(A.stone)
                    SecureField("sk-…", text: $agent.apiKey)
                        .font(.system(size: 14, design: .monospaced))
                        .foregroundColor(A.ink)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                .padding(.horizontal, S.card)
                .padding(.vertical, S.m)
            }
        }
    }

    private var modelSection: some View {
        SectionPanel(
            "模型",
            trailing: AnyView(
                Button {
                    Haptic.tap()
                    Task { await agent.fetchModels() }
                } label: {
                    HStack(spacing: 5) {
                        if agent.loadingModels {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: A.green))
                                .scaleEffect(0.65)
                        } else {
                            Image(systemName: "arrow.down.circle")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        Text(agent.loadingModels ? "获取中" : "获取列表")
                            .font(.xy(T.caption, .semibold))
                    }
                    .foregroundColor(A.green)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(A.greenSoft)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(agent.loadingModels)
            )
        ) {
            VStack(alignment: .leading, spacing: S.m) {
                TextField("deepseek-chat", text: $agent.model)
                    .font(.system(size: 14, design: .monospaced))
                    .foregroundColor(A.ink)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                if !agent.models.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(agent.models) { m in
                                let selected = agent.model == m.id
                                Button {
                                    Haptic.tap()
                                    agent.model = m.id
                                } label: {
                                    Text(m.id)
                                        .font(.system(size: 12, design: .monospaced))
                                        .foregroundColor(selected ? A.green : A.graphite)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(selected ? A.greenSoft : A.cardAlt)
                                        .clipShape(Capsule())
                                        .overlay(
                                            Capsule().stroke(selected ? A.green.opacity(0.45) : A.border,
                                                             lineWidth: 0.6)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
        }
    }

    private var personaSection: some View {
        SectionPanel("角色") {
            VStack(spacing: S.s) {
                ForEach(Array(AgentPersona.presets.enumerated()), id: \.offset) { i, p in
                    personaButton(p.name, selected: agent.personaIndex == i) {
                        agent.personaIndex = i
                    }
                }
                personaButton("自定义", selected: agent.personaIndex == -1) {
                    agent.personaIndex = -1
                }

                if agent.personaIndex == -1 {
                    TextEditor(text: $agent.customPersona)
                        .font(.xy(T.label))
                        .foregroundColor(A.ink)
                        .scrollContentBackground(.hidden)
                        .frame(height: 110)
                        .padding(10)
                        .background(A.cardAlt)
                        .clipShape(RoundedRectangle(cornerRadius: S.radiusSm, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: S.radiusSm, style: .continuous)
                                .stroke(A.border, lineWidth: 0.6)
                        )
                }
            }
        }
    }

    private func personaButton(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptic.tap()
            action()
        } label: {
            HStack {
                Text(title)
                    .font(.xy(T.label, selected ? .semibold : .medium))
                    .foregroundColor(selected ? A.ink : A.graphite)
                Spacer()
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundColor(A.green)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 42)
            .background(selected ? A.greenSoft : A.cardAlt)
            .clipShape(RoundedRectangle(cornerRadius: S.radiusSm, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: S.radiusSm, style: .continuous)
                    .stroke(selected ? A.green.opacity(0.42) : A.border, lineWidth: 0.6)
            )
        }
        .buttonStyle(.plain)
    }

    private var behaviorSection: some View {
        PlainGroup("参数与工具") {
            Panel {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("随机性")
                            .font(.xy(T.body))
                            .foregroundColor(A.ink)
                        Spacer()
                        Text(String(format: "%.1f", agent.temperature))
                            .font(.system(size: 13, weight: .medium, design: .monospaced))
                            .monospacedDigit()
                            .foregroundColor(A.stone)
                    }
                    Slider(value: $agent.temperature, in: 0...2, step: 0.1)
                        .tint(A.green)
                }
                .padding(.horizontal, S.card)
                .padding(.vertical, S.m)

                Sep(startInset: S.card)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("本机工具")
                            .font(.xy(T.body))
                            .foregroundColor(A.ink)
                        Text("允许读写课表、状态与监控开关")
                            .font(.xy(T.caption))
                            .foregroundColor(A.stone)
                    }
                    Spacer()
                    Toggle("", isOn: $agent.enableTools)
                        .labelsHidden()
                        .tint(A.green)
                }
                .padding(.horizontal, S.card)
                .padding(.vertical, 12)
            }
        }
    }
}
