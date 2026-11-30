import Foundation

/// AI Agent 客户端 —— OpenAI 兼容协议（/v1/chat/completions、/v1/models）。
///
/// 工具调用协议严格照 pi-ai 的规范化模型实现：
///   - 请求带 tools: [ {type:"function", function:{name,description,parameters}} ]
///   - 流式响应里 tool_calls 按 index 分片累积，最后拼成完整 arguments
///   - 结果以 role:"tool" + tool_call_id 回灌
/// 这是 dsh-agent-loop「请求→工具→再请求」循环的客户端侧等价物。
enum AgentAPI {

    // ==================== 数据结构 ====================

    struct Model: Identifiable, Hashable {
        var id: String
        var ownedBy: String = ""
    }

    struct Message: Identifiable, Equatable {
        enum Role: String { case system, user, assistant, tool }
        var id = UUID()
        var role: Role
        var text: String
        /// assistant 消息携带的工具调用（回灌时必须原样带回）
        var toolCalls: [AgentTool.Call] = []
        var toolCallId: String = ""
        var streaming: Bool = false
        var failed: Bool = false
    }

    enum APIError: LocalizedError {
        case badURL
        case http(Int, String)
        case empty
        case cancelled

        var errorDescription: String? {
            switch self {
            case .badURL: return "API 地址格式不对"
            case .http(let c, let m): return "服务返回 \(c)：\(m)"
            case .empty: return "服务没有返回内容"
            case .cancelled: return "已取消"
            }
        }
    }

    // ==================== 地址归一 ====================

    static func chatEndpoint(_ raw: String) -> URL? { endpoint(raw, tail: "chat/completions") }
    static func modelsEndpoint(_ raw: String) -> URL? { endpoint(raw, tail: "models") }

    private static func endpoint(_ raw: String, tail: String) -> URL? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return nil }
        if !s.lowercased().hasPrefix("http") { s = "https://" + s }
        while s.hasSuffix("/") { s.removeLast() }

        if s.hasSuffix("/" + tail) { return URL(string: s) }
        if s.hasSuffix("/chat/completions") || s.hasSuffix("/models") {
            if let r = s.range(of: "/", options: .backwards) {
                s = String(s[..<r.lowerBound])
            }
        }
        if s.hasSuffix("/v1") || s.hasSuffix("/v1beta") || s.hasSuffix("/openai") {
            return URL(string: s + "/" + tail)
        }
        return URL(string: s + "/v1/" + tail)
    }

    // ==================== 模型列表 ====================

    static func listModels(baseURL: String, apiKey: String) async throws -> [Model] {
        guard let url = modelsEndpoint(baseURL) else { throw APIError.badURL }
        var r = URLRequest(url: url, timeoutInterval: 20)
        r.httpMethod = "GET"
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        if !apiKey.isEmpty {
            r.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        let (data, resp) = try await URLSession.shared.data(for: r)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(code) else {
            throw APIError.http(code, String(data: data, encoding: .utf8)?.prefix(300).description ?? "")
        }
        guard let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw APIError.empty
        }
        var out: [Model] = []
        if let arr = j["data"] as? [[String: Any]] {
            for o in arr {
                if let id = o["id"] as? String, !id.isEmpty {
                    out.append(Model(id: id, ownedBy: o["owned_by"] as? String ?? ""))
                }
            }
        }
        if out.isEmpty, let arr = j["models"] as? [[String: Any]] {
            for o in arr {
                let id = (o["id"] as? String) ?? (o["name"] as? String) ?? ""
                if !id.isEmpty { out.append(Model(id: id)) }
            }
        }
        if out.isEmpty { throw APIError.empty }
        return out.sorted { $0.id < $1.id }
    }

    // ==================== 对话（流式 + 工具调用）====================

    struct ChatResult {
        var text: String
        var toolCalls: [AgentTool.Call]
    }

    static func chat(
        baseURL: String,
        apiKey: String,
        model: String,
        messages: [Message],
        tools: [AgentTool.Definition],
        temperature: Double = 0.7,
        onDelta: @escaping @MainActor (String) -> Void
    ) async throws -> ChatResult {
        guard let url = chatEndpoint(baseURL) else { throw APIError.badURL }

        var msgArr: [[String: Any]] = []
        for m in messages {
            switch m.role {
            case .assistant where !m.toolCalls.isEmpty:
                // assistant 带工具调用：content 可为空，必须回传 tool_calls
                var o: [String: Any] = ["role": "assistant", "content": m.text]
                o["tool_calls"] = m.toolCalls.map { c in
                    [
                        "id": c.id,
                        "type": "function",
                        "function": [
                            "name": c.name,
                            "arguments": jsonString(c.arguments),
                        ],
                    ]
                }
                msgArr.append(o)
            case .tool:
                msgArr.append([
                    "role": "tool",
                    "tool_call_id": m.toolCallId,
                    "content": m.text,
                ])
            default:
                msgArr.append(["role": m.role.rawValue, "content": m.text])
            }
        }

        var body: [String: Any] = [
            "model": model,
            "stream": true,
            "temperature": temperature,
            "messages": msgArr,
        ]
        if !tools.isEmpty {
            body["tools"] = tools.map { d in
                [
                    "type": "function",
                    "function": [
                        "name": d.name,
                        "description": d.description,
                        "parameters": d.parameters,
                    ],
                ]
            }
            body["tool_choice"] = "auto"
        }

        var r = URLRequest(url: url, timeoutInterval: 120)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        if !apiKey.isEmpty {
            r.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        r.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, resp) = try await URLSession.shared.bytes(for: r)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(code) else {
            var errText = ""
            for try await line in bytes.lines { errText += line }
            throw APIError.http(code, String(errText.prefix(300)))
        }

        var full = ""
        // 按 index 累积工具调用（pi-ai 同款：同一 index 的 arguments 分片拼接）
        var partial: [Int: (id: String, name: String, args: String)] = [:]

        for try await line in bytes.lines {
            if Task.isCancelled { throw APIError.cancelled }
            guard line.hasPrefix("data:") else { continue }
            let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
            if payload == "[DONE]" { break }
            guard let d = payload.data(using: .utf8),
                  let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                  let choices = j["choices"] as? [[String: Any]],
                  let delta = choices.first?["delta"] as? [String: Any] else { continue }

            if let c = delta["content"] as? String, !c.isEmpty {
                full += c
                await onDelta(c)
            }
            if let tcs = delta["tool_calls"] as? [[String: Any]] {
                for tc in tcs {
                    let idx = (tc["index"] as? Int) ?? 0
                    let fn = tc["function"] as? [String: Any] ?? [:]
                    var cur = partial[idx] ?? (id: "", name: "", args: "")
                    if let id = tc["id"] as? String, !id.isEmpty { cur.id = id }
                    if let n = fn["name"] as? String, !n.isEmpty { cur.name = n }
                    if let a = fn["arguments"] as? String { cur.args += a }
                    partial[idx] = cur
                }
            }
        }

        // 解析累积的工具调用
        var calls: [AgentTool.Call] = []
        for (_, v) in partial.sorted(by: { $0.key < $1.key }) where !v.name.isEmpty {
            var args: [String: Any] = [:]
            if let d = v.args.data(using: .utf8),
               let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
                args = j
            }
            calls.append(AgentTool.Call(
                id: v.id.isEmpty ? UUID().uuidString : v.id,
                name: v.name,
                arguments: args
            ))
        }

        if full.isEmpty && calls.isEmpty { throw APIError.empty }
        return ChatResult(text: full, toolCalls: calls)
    }

    private static func jsonString(_ o: [String: Any]) -> String {
        guard let d = try? JSONSerialization.data(withJSONObject: o),
              let s = String(data: d, encoding: .utf8) else { return "{}" }
        return s
    }
}
