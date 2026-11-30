import SwiftUI

// ============================================================
//  AI Agent 页
// ============================================================
struct AgentView: View {
    @StateObject private var agent = AgentModel()
    @EnvironmentObject var vm: AppModel
    @FocusState private var inputFocused: Bool
    @State private var showClear = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Sep()
            conversation
            errorBar
            inputBar
        }
        .background(A.paper)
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
                    .font(.xy(T.h2, .bold))
                    .foregroundColor(A.ink)
                Text(agent.configured
                     ? "\(agent.model)，\(agent.personaName)"
                     : "未配置 API")
                    .font(.xy(T.micro))
                    .foregroundColor(agent.configured ? A.stone : A.orange)
                    .lineLimit(1)
            }
            Spacer()
            if !agent.messages.isEmpty {
                Button { showClear = true } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(A.stone)
                        .frame(width: 44, height: 44)
                        .background(A.cardAlt)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
            Button { agent.showSettings = true } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(A.graphite)
                    .frame(width: 44, height: 44)
                    .background(A.cardAlt)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(A.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, S.page)
        .padding(.vertical, S.m)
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
                .padding(.top, S.m)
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
        EmptyState(
            icon: "sparkles",
            title: agent.configured ? "有什么可以帮你" : "先配置一个 API",
            detail: agent.configured
                ? "支持任意 OpenAI 兼容端点，可自定义人设与工具。"
                : "打开设置，填 API 地址与 Key，再点一键获取模型。",
            actionTitle: agent.configured ? nil : "打开设置",
            action: agent.configured ? nil : { agent.showSettings = true }
        )
    }

    private func bubble(_ m: AgentAPI.Message) -> some View {
        let isUser = m.role == .user
        let isToolResult = m.role == .tool
        return HStack {
            if isUser { Spacer(minLength: 40) }
            VStack(alignment: .leading, spacing: 3) {
                if isToolResult {
                    HStack(spacing: 5) {
                        Image(systemName: "wrench.and.screwdriver")
                            .font(.system(size: 9, weight: .semibold))
                        Text("工具结果")
                            .font(.xy(T.micro, .semibold))
                    }
                    .foregroundColor(A.orange)
                }
                Text(m.text.isEmpty && m.streaming ? "…" : m.text)
                    .font(.xy(T.body))
                    .foregroundColor(isToolResult ? A.graphite
                                     : (m.failed ? A.red : (isUser ? Color(hex: 0x0C0E11) : A.ink)))
                    .lineSpacing(4)
                    .textSelection(.enabled)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 10)
            .background(
                isToolResult ? A.orangeSoft
                : (isUser ? A.blue : (m.failed ? A.redSoft : A.card))
            )
            .clipShape(RoundedRectangle(cornerRadius: S.radiusContainer, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: S.radiusContainer, style: .continuous)
                    .stroke(isToolResult ? A.orange.opacity(0.35) : (isUser ? .clear : A.border),
                            lineWidth: 1)
            )
            if !isUser { Spacer(minLength: 40) }
        }
    }

    // ---------------- 错误条 ----------------
    @ViewBuilder
    private var errorBar: some View {
        if !agent.errorText.isEmpty {
            HStack(spacing: S.s) {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.system(size: T.caption))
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
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(A.stone)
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
        VStack(spacing: 0) {
            Sep()
            HStack(alignment: .bottom, spacing: S.s) {
                TextField("发消息…", text: $agent.input, axis: .vertical)
                    .font(.xy(T.body))
                    .foregroundColor(A.ink)
                    .lineLimit(1...5)
                    .focused($inputFocused)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 10)
                    .background(A.cardAlt)
                    .clipShape(RoundedRectangle(cornerRadius: S.radiusContainer, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: S.radiusContainer, style: .continuous)
                            .stroke(A.border, lineWidth: 1)
                    )

                if agent.streaming {
                    Button {
                        agent.stop()
                    } label: {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Color(hex: 0x0C0E11))
                            .frame(width: 44, height: 44)
                            .background(A.orange)
                            .clipShape(Circle())
                    }
                    .buttonStyle(PressableStyle())
                } else {
                    Button {
                        inputFocused = false
                        Task { await agent.send() }
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(agent.input.trimmingCharacters(in: .whitespaces).isEmpty
                                             ? A.stone : Color(hex: 0x0C0E11))
                            .frame(width: 44, height: 44)
                            .background(agent.input.trimmingCharacters(in: .whitespaces).isEmpty
                                        ? A.cardAlt : A.blue)
                            .clipShape(Circle())
                    }
                    .buttonStyle(PressableStyle())
                    .disabled(agent.input.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .padding(.horizontal, S.page)
            .padding(.vertical, S.s)
        }
        .background(A.paper)
    }
}

// ============================================================
//  设置面板
// ============================================================
struct AgentSettingsSheet: View {
    @ObservedObject var agent: AgentModel
    @EnvironmentObject var vm: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: S.l) {
                    apiSection
                    modelSection
                    personaSection
                    temperatureSection
                    toolsSection
                    Spacer().frame(height: 24)
                }
                .padding(S.page)
            }
            .background(A.paper)
            .navigationTitle("AI 设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        agent.saveConfig()
                        dismiss()
                    }
                    .foregroundColor(A.blue)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var apiSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("API 接口")
                .font(.xy(T.label, .semibold))
                .foregroundColor(A.ink)
                .padding(.horizontal, S.card)
                .padding(.top, S.m)
                .padding(.bottom, 8)
            Sep()

            VStack(alignment: .leading, spacing: 6) {
                Text("地址")
                    .font(.xy(T.caption, .semibold))
                    .foregroundColor(A.stone)
                TextField("https://api.deepseek.com", text: $agent.baseURL)
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundColor(A.ink)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                Text("支持这些写法：…/v1、…/v1/chat/completions、裸域名会自动补 /v1")
                    .font(.xy(T.micro))
                    .foregroundColor(A.stone)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, S.card)
            .padding(.vertical, S.m)

            Sep(startInset: 16)

            VStack(alignment: .leading, spacing: 6) {
                Text("API Key")
                    .font(.xy(T.caption, .semibold))
                    .foregroundColor(A.stone)
                SecureField("sk-…", text: $agent.apiKey)
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundColor(A.ink)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Text("存在本机钥匙串，不上传。留空则不带 Authorization 头（本地模型常用）。")
                    .font(.xy(T.micro))
                    .foregroundColor(A.stone)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, S.card)
            .padding(.vertical, S.m)
        }
        .xyCard()
    }

    private var modelSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("模型")
                    .font(.xy(T.label, .semibold))
                    .foregroundColor(A.ink)
                Spacer()
                Button {
                    Task { await agent.fetchModels() }
                } label: {
                    HStack(spacing: 5) {
                        if agent.loadingModels {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: A.green))
                                .scaleEffect(0.6)
                        } else {
                            Image(systemName: "arrow.down.circle")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        Text(agent.loadingModels ? "获取中" : "一键获取")
                            .font(.xy(T.caption, .semibold))
                    }
                    .foregroundColor(A.green)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(A.greenSoft)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(agent.loadingModels)
            }
            .padding(.horizontal, S.card)
            .padding(.top, S.m)
            .padding(.bottom, 8)
            Sep()

            VStack(alignment: .leading, spacing: 6) {
                TextField("模型 ID，如 deepseek-chat", text: $agent.model)
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundColor(A.ink)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                if !agent.models.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(agent.models) { m in
                                Button {
                                    agent.model = m.id
                                } label: {
                                    Text(m.id)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundColor(agent.model == m.id ? A.ink : A.graphite)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 5)
                                        .background(agent.model == m.id ? A.blueSoft : A.cardAlt)
                                        .clipShape(Capsule())
                                        .overlay(
                                            Capsule().stroke(agent.model == m.id
                                                             ? A.green.opacity(0.5) : A.border,
                                                             lineWidth: 1)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .frame(height: 30)
                    Text("共 \(agent.models.count) 个可用模型，点一下即选")
                        .font(.xy(T.micro))
                        .foregroundColor(A.stone)
                }
            }
            .padding(.horizontal, S.card)
            .padding(.vertical, S.m)
        }
        .xyCard()
    }

    private var personaSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("人设")
                .font(.xy(T.label, .semibold))
                .foregroundColor(A.ink)
                .padding(.horizontal, S.card)
                .padding(.top, S.m)
                .padding(.bottom, 8)
            Sep()

            VStack(spacing: S.s) {
                ForEach(Array(AgentPersona.presets.enumerated()), id: \.offset) { i, p in
                    Button {
                        agent.personaIndex = i
                    } label: {
                        HStack {
                            Text(p.name)
                                .font(.xy(T.label, .medium))
                                .foregroundColor(agent.personaIndex == i ? A.ink : A.graphite)
                            Spacer()
                            if agent.personaIndex == i {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(A.green)
                            }
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 40)
                        .background(agent.personaIndex == i ? A.blueSoft : A.cardAlt)
                        .clipShape(RoundedRectangle(cornerRadius: S.radiusSm, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: S.radiusSm, style: .continuous)
                                .stroke(agent.personaIndex == i ? A.green.opacity(0.4) : A.border,
                                        lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    agent.personaIndex = -1
                } label: {
                    HStack {
                        Text("自定义")
                            .font(.xy(T.label, .medium))
                            .foregroundColor(agent.personaIndex == -1 ? A.ink : A.graphite)
                        Spacer()
                        if agent.personaIndex == -1 {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(A.green)
                        }
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .background(agent.personaIndex == -1 ? A.blueSoft : A.cardAlt)
                    .clipShape(RoundedRectangle(cornerRadius: S.radiusSm, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: S.radiusSm, style: .continuous)
                            .stroke(agent.personaIndex == -1 ? A.green.opacity(0.4) : A.border,
                                    lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)

                if agent.personaIndex == -1 {
                    TextEditor(text: $agent.customPersona)
                        .font(.system(size: T.caption))
                        .foregroundColor(A.ink)
                        .scrollContentBackground(.hidden)
                        .frame(height: 120)
                        .padding(8)
                        .background(A.cardAlt)
                        .clipShape(RoundedRectangle(cornerRadius: S.radiusSm, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: S.radiusSm, style: .continuous)
                                .stroke(A.border, lineWidth: 1)
                        )
                }
            }
            .padding(.horizontal, S.card)
            .padding(.vertical, S.m)
        }
        .xyCard()
    }

    private var temperatureSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("随机性")
                    .font(.xy(T.label, .semibold))
                    .foregroundColor(A.ink)
                Spacer()
                Text(String(format: "%.1f", agent.temperature))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(A.graphite)
            }
            .padding(.horizontal, S.card)
            .padding(.top, S.m)
            .padding(.bottom, 6)
            Slider(value: $agent.temperature, in: 0...2, step: 0.1)
                .tint(A.green)
                .padding(.horizontal, S.card)
                .padding(.bottom, S.m)
        }
        .xyCard()
    }

    private var toolsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("本机工具")
                        .font(.xy(T.label, .semibold))
                        .foregroundColor(A.ink)
                    Text("让模型能读签到状态、课程、时段，并开关监控")
                        .font(.xy(T.micro))
                        .foregroundColor(A.stone)
                }
                Spacer()
                Toggle("", isOn: $agent.enableTools)
                    .labelsHidden()
                    .tint(A.green)
            }
            .padding(.horizontal, S.card)
            .padding(.vertical, S.m)
        }
        .xyCard()
    }
}
