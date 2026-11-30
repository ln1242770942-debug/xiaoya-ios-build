import Foundation

/// 工具定义与调用协议 —— 严格仿照 pi-ai（@earendil-works/pi-ai）的规范化模型。
///
/// 依据（本机实读源码）：
///   node_modules/@earendil-works/pi-ai/dist/api/openai-completions.js
///   工具块结构：{ type: "toolCall", id, name, arguments }
///   OpenAI 线上格式：choices[].delta.tool_calls[] / message.tool_calls[]
///                    每个元素 { index, id, type:"function", function:{ name, arguments } }
///   结果回灌：role = "tool"，带 tool_call_id，content 为结果文本
///   请求时工具用 JSON Schema 声明：tools:[{type:"function", function:{name,description,parameters}}]
///
/// 这与 dsh-agent-loop 的循环一致：请求 → 模型返回 toolCalls → 执行 → 以 tool 消息回灌 → 再请求。
enum AgentTool {

    /// 一个工具声明（对应 pi-ai 的 ToolDefinition）
    struct Definition {
        var name: String
        var description: String
        /// JSON Schema（parameters）
        var parameters: [String: Any]
    }

    /// 模型返回的一次调用（对应 pi-ai 的 toolCall 块）
    struct Call: Identifiable, Equatable {
        /// arguments 含 Any，无法自动合成，这里按 id+name 比较（对 UI 去重足够）
        static func == (a: Call, b: Call) -> Bool {
            a.id == b.id && a.name == b.name
        }

        var id: String
        var name: String
        /// 已解析的参数
        var arguments: [String: Any]

        var argString: String? {
            for k in ["value", "arg", "state", "text", "input"] {
                if let v = arguments[k] as? String, !v.isEmpty { return v }
            }
            return nil
        }
    }

    /// 提供给模型的工具清单
    static let all: [Definition] = [
        Definition(
            name: "get_time",
            description: "获取当前本地时间和日期。需要知道现在几点时调用。",
            parameters: ["type": "object", "properties": [:], "required": []]
        ),
        Definition(
            name: "get_signin_status",
            description: "读取本机签到监控的当前状态：开关、是否在运行、上一轮扫描结果、逐课结果、值守时段。",
            parameters: ["type": "object", "properties": [:], "required": []]
        ),
        Definition(
            name: "get_courses",
            description: "列出已同步的课程（星火慕课课程或教务课表），含是否在监控中。",
            parameters: ["type": "object", "properties": [:], "required": []]
        ),
        Definition(
            name: "get_watch_windows",
            description: "读取本机设置的值守时段，并告知当前是否落在时段内。",
            parameters: ["type": "object", "properties": [:], "required": []]
        ),
        Definition(
            name: "set_monitor",
            description: "开启或关闭签到监控。只在用户明确要求时调用。",
            parameters: [
                "type": "object",
                "properties": [
                    "state": [
                        "type": "string",
                        "enum": ["on", "off"],
                        "description": "on=开启监控，off=关闭监控",
                    ],
                ],
                "required": ["state"],
            ]
        ),
    ]

    /// 转成 OpenAI tools 数组
    static func openAISchema() -> [[String: Any]] {
        all.map { d in
            [
                "type": "function",
                "function": [
                    "name": d.name,
                    "description": d.description,
                    "parameters": d.parameters,
                ],
            ]
        }
    }

    /// 从 OpenAI 的 tool_calls 数组解析
    static func parse(_ raw: [[String: Any]]) -> [Call] {
        raw.compactMap { o in
            guard let fn = o["function"] as? [String: Any],
                  let name = fn["name"] as? String, !name.isEmpty else { return nil }

            var args: [String: Any] = [:]
            if let s = fn["arguments"] as? String, !s.isEmpty,
               let d = s.data(using: .utf8),
               let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
                args = j
            } else if let j = fn["arguments"] as? [String: Any] {
                args = j
            }
            let id = (o["id"] as? String) ?? UUID().uuidString
            return Call(id: id, name: name, arguments: args)
        }
    }
}
