import Foundation
import SwiftUI

/// AI Agent 状态机 —— 仿 dsh-agent-loop 的「请求 → 工具 → 再请求」循环。
///
/// 对照的框架实现（本机实读）：
///   node_modules/@deepseek-ai/dsh-agent-loop/README.zh.md
///   每个步骤：发送派生历史 + 可见工具 schema → 模型 → 工具调用经过
///   受守卫的工具流水线 → 每个被接纳的事实追加到会话日志 → 下一步据此派生。
///
/// 本实现的循环：最多 MAX_TOOL_ROUNDS 轮，每轮把 tool_calls 执行完
/// 以 role:"tool" 回灌，再请求，直到模型不再调用工具。
@MainActor
final class AgentModel: ObservableObject {

    @Published var messages: [AgentAPI.Message] = []
    @Published var input = ""
    @Published var streaming = false
    @Published var errorText = ""
    @Published var currentToolName = ""

    // 配置
    @Published var baseURL: String = ""
    @Published var apiKey: String = ""
    @Published var model: String = ""
    @Published var models: [AgentAPI.Model] = []
    @Published var loadingModels = false
    @Published var personaIndex: Int = 0
    @Published var customPersona = ""
    @Published var enableTools = true
    @Published var temperature: Double = 0.7
    @Published var showSettings = false

    /// 最大工具循环轮数（防止无限调用）
    private let maxToolRounds = 5
    private var task: Task<Void, Never>?

    init() { loadConfig() }

    // ==================== 持久化 ====================

    func loadConfig() {
        let d = UserDefaults.standard
        baseURL = d.string(forKey: "agent_base") ?? ""
        model = d.string(forKey: "agent_model") ?? ""
        personaIndex = d.object(forKey: "agent_persona") == nil ? 0 : d.integer(forKey: "agent_persona")
        customPersona = d.string(forKey: "agent_custom_persona") ?? ""
        enableTools = d.object(forKey: "agent_tools") == nil ? true : d.bool(forKey: "agent_tools")
        let t = d.double(forKey: "agent_temp")
        temperature = t == 0 ? 0.7 : t
        apiKey = Keychain.get("agent_key") ?? ""
    }

    func saveConfig() {
        let d = UserDefaults.standard
        d.set(baseURL, forKey: "agent_base")
        d.set(model, forKey: "agent_model")
        d.set(personaIndex, forKey: "agent_persona")
        d.set(customPersona, forKey: "agent_custom_persona")
        d.set(enableTools, forKey: "agent_tools")
        d.set(temperature, forKey: "agent_temp")
        Keychain.set("agent_key", apiKey)
    }

    var configured: Bool {
        !baseURL.trimmingCharacters(in: .whitespaces).isEmpty && !model.isEmpty
    }

    var personaPrompt: String {
        if personaIndex == -1 { return customPersona }
        let i = min(max(personaIndex, 0), AgentPersona.presets.count - 1)
        return AgentPersona.presets[i].prompt
    }

    var personaName: String {
        if personaIndex == -1 { return "自定义" }
        let i = min(max(personaIndex, 0), AgentPersona.presets.count - 1)
        return AgentPersona.presets[i].name
    }

    // ==================== 一键获取模型 ====================

    func fetchModels() async {
        guard !baseURL.trimmingCharacters(in: .whitespaces).isEmpty else {
            errorText = "先填 API 地址"
            return
        }
        loadingModels = true
        errorText = ""
        do {
            let list = try await AgentAPI.listModels(baseURL: baseURL, apiKey: apiKey)
            models = list
            if model.isEmpty || !list.contains(where: { $0.id == model }) {
                model = list.first?.id ?? ""
            }
            saveConfig()
        } catch {
            errorText = "获取模型失败：\(error.localizedDescription)"
        }
        loadingModels = false
    }

    // ==================== 发送（agent 循环）====================

    func send() async {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !streaming else { return }
        guard configured else {
            errorText = "还没配置 API 地址或模型，点右上角设置"
            showSettings = true
            return
        }
        errorText = ""
        input = ""

        messages.append(AgentAPI.Message(role: .user, text: text))
        streaming = true
        defer {
            streaming = false
            currentToolName = ""
            trimHistory()
        }

        let sys = AgentPersona.build(persona: personaPrompt, enableTools: enableTools)
        let tools = enableTools ? AgentTool.all : []

        // ---- agent 循环：最多 maxToolRounds 轮 ----
        for round in 0..<maxToolRounds {
            if Task.isCancelled { break }

            // 派生历史：system + 全部对话
            var payload: [AgentAPI.Message] = [AgentAPI.Message(role: .system, text: sys)]
            payload += messages

            // 先插入一个空的 assistant 占位，流式往里写
            messages.append(AgentAPI.Message(role: .assistant, text: "", streaming: true))
            let idx = messages.count - 1

            let result: AgentAPI.ChatResult
            do {
                result = try await AgentAPI.chat(
                    baseURL: baseURL, apiKey: apiKey, model: model,
                    messages: payload, tools: tools, temperature: temperature
                ) { [weak self] delta in
                    guard let self, idx < self.messages.count else { return }
                    self.messages[idx].text += delta
                }
            } catch {
                if idx < messages.count {
                    messages[idx].text = "（失败）\(error.localizedDescription)"
                    messages[idx].streaming = false
                    messages[idx].failed = true
                }
                errorText = error.localizedDescription
                return
            }

            messages[idx].streaming = false
            messages[idx].text = result.text
            messages[idx].toolCalls = result.toolCalls

            // 没有工具调用 → 循环结束
            if result.toolCalls.isEmpty { return }

            // 执行工具，把结果以 role:"tool" 回灌
            for call in result.toolCalls {
                currentToolName = call.name
                let out = AgentToolRunner.run(call, vm: AppModelHolder.shared)
                messages.append(AgentAPI.Message(
                    role: .tool,
                    text: out.text,
                    toolCallId: call.id
                ))
                if out.changedState { AppModelHolder.shared.tick &+= 1 }
            }
            currentToolName = ""
        }

        // 轮数用尽
        messages.append(AgentAPI.Message(
            role: .assistant,
            text: "（工具调用已达 \(maxToolRounds) 轮上限，先停在这里。继续的话再发一条消息。）"
        ))
    }

    func stop() {
        task?.cancel()
        streaming = false
        currentToolName = ""
        for i in messages.indices where messages[i].streaming {
            messages[i].streaming = false
        }
    }

    func clear() {
        messages.removeAll()
        errorText = ""
    }

    private func trimHistory() {
        if messages.count > 60 {
            messages = Array(messages.suffix(60))
        }
    }
}

/// 让 Agent 工具能访问到 App 主模型（App 里注入一次）
@MainActor
enum AppModelHolder {
    static var shared: AppModel!
}
