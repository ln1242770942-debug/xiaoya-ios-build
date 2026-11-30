import Foundation

/// 工具执行器：把模型返回的 toolCall 变成真实动作，再把结果回灌。
///
/// 对应 dsh-agent-loop 里「工具调用经过受守卫的工具流水线」这一步。
/// 名称必须与 AgentTool.all 里的 Definition.name 严格一致。
@MainActor
enum AgentToolRunner {

    struct Output {
        var text: String
        /// 是否改变了 App 状态（用来触发 UI 刷新）
        var changedState: Bool = false
    }

    static func run(_ call: AgentTool.Call, vm: AppModel?) -> Output {
        guard let vm else { return Output(text: "（App 状态未就绪）") }

        switch call.name {

        case "get_time":
            let f = DateFormatter()
            f.locale = Locale(identifier: "zh_CN")
            f.dateFormat = "yyyy年M月d日 EEEE HH:mm:ss"
            return Output(text: f.string(from: Date()))

        case "get_signin_status":
            return Output(text: statusText(vm))

        case "get_courses":
            return Output(text: coursesText(vm))

        case "get_watch_windows":
            let w = vm.watchWindows.sorted()
            if w.isEmpty {
                return Output(text: "当前没有设置值守时段（空时段时按全天待命扫描）")
            }
            let parsed = WatchWindow.parse(vm.watchWindows)
            let inside = WatchWindow.inWindow(parsed)
            return Output(text: "值守时段（\(w.count) 个）：\n" + w.joined(separator: "\n")
                          + "\n现在\(inside ? "在" : "不在")时段内。")

        case "set_monitor":
            let raw = (call.arguments["state"] as? String ?? "").lowercased()
            let on = (raw == "on" || raw == "true" || raw == "1")
            if on {
                vm.startMonitor()
                return Output(text: "已开启监控。", changedState: true)
            } else {
                vm.stopMonitor()
                return Output(text: "已关闭监控。", changedState: true)
            }

        default:
            return Output(text: "未知工具：\(call.name)")
        }
    }

    // ---------------- 各工具的实现 ----------------

    private static func statusText(_ vm: AppModel) -> String {
        let live = vm.live
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        var p: [String] = []
        p.append("监控开关：\(vm.monitorOn ? "开着" : "关着")")

        if live.blocked {
            p.append("运行状态：已停（登录过期或被拦）")
        } else if live.runningNow {
            p.append("运行状态：正在运行")
        } else if live.stale {
            p.append("运行状态：已停止（上次活动 \(TimeText.ago(now - live.beat))）")
        } else if live.neverScanned {
            p.append("运行状态：还没跑过第一轮")
        } else {
            p.append("运行状态：待命")
        }

        p.append("扫描模式：\(vm.smartMode ? "按时段" : "全天")")
        p.append("上一轮结论：\(vm.lastResult.isEmpty ? "无" : vm.lastResult)")

        if !vm.lastResults.isEmpty {
            let ok = vm.lastResults.filter { $0.ok }.count
            p.append("本轮逐课结果（\(ok)/\(vm.lastResults.count) 成功）：")
            for r in vm.lastResults {
                p.append("  - \(r.course)｜\(r.action)｜\(r.ok ? "成功" : "失败")｜\(r.detail)")
            }
        }

        let w = vm.watchWindows.sorted()
        p.append("值守时段：\(w.isEmpty ? "未设置" : w.joined(separator: "、"))")
        if !vm.logs.isEmpty {
            p.append("最近 \(min(5, vm.logs.count)) 条日志：")
            for l in vm.logs.prefix(5) {
                p.append("  - \(TimeText.hm(l.ts)) \(l.course) \(l.action) \(l.ok ? "成功" : "失败") \(l.detail)")
            }
        }
        return p.joined(separator: "\n")
    }

    private static func coursesText(_ vm: AppModel) -> String {
        if !vm.courses.isEmpty {
            let enabled = Store.shared.enabledGroups
            let lines = vm.courses.map { c -> String in
                let on = enabled.isEmpty || enabled.contains(c.groupId)
                return "- \(c.name)\(c.teacher.isEmpty ? "" : "（\(c.teacher)）") \(on ? "监控中" : "已关闭")"
            }
            return "星火慕课课程（\(vm.courses.count) 门）：\n" + lines.joined(separator: "\n")
        }
        let jw = MissGuard.coursesFromCache(Store.shared.jwCache)
        if jw.isEmpty {
            return "还没有课程数据（未登录星火慕课，或未同步教务课表）"
        }
        let lines = jw.prefix(40).map { c -> String in
            "\(JwAPI.weekdayName(c.weekday)) 第\(c.startSection)-\(c.endSection)节 \(c.name)"
                + (c.room.isEmpty ? "" : " @\(c.room)") + " \(c.weekText)"
        }
        return "教务课表（\(jw.count) 条）：\n" + lines.joined(separator: "\n")
    }
}
