import Foundation

/// 演示模式：只用于 CI 模拟器截图回归，验证 UI 排版与各页状态。
/// 通过启动参数 `-demo -tab N` 触发，正常使用时完全不生效。
enum Demo {
    static var enabled: Bool {
        CommandLine.arguments.contains("-demo")
    }

    /// 截图用的小雅作业样例
    static var nxTaskSamples: [NxAPI.NxTask] {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        return [
            NxAPI.NxTask(id: "7101671258105865459", groupId: "7054335054524212568",
                         courseName: "文献检索与科技论文写作", title: "结课小论文定稿提交",
                         startMs: now - 30 * 86_400_000, endMs: now + 35 * 60_000, type: 7),
            NxAPI.NxTask(id: "7122102865383916807", groupId: "7054335055858001392",
                         courseName: "机器学习", title: "期末大作业",
                         startMs: now - 4 * 86_400_000, endMs: now + 10 * 86_400_000, type: 7),
            NxAPI.NxTask(id: "7116931140484612011", groupId: "7054335054524212568",
                         courseName: "文献检索与科技论文写作", title: "作业4：完成毕业论文大纲撰写",
                         startMs: now - 11 * 86_400_000, endMs: now + 30 * 86_400_000, type: 7),
        ]
    }

    /// 截图用的作业样例（只统计「作业 + 仅计分」）
    static var homeworkSamples: [YuketangAPI.Homework] {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        return [
            YuketangAPI.Homework(leafId: "94498814", classroomId: "32894162",
                                 courseName: "软件工程综合实训", title: "大作业",
                                 deadlineMs: now + 15 * 86_400_000 + 3 * 3_600_000,
                                 publishedMs: now - 4 * 86_400_000, link: ""),
            YuketangAPI.Homework(leafId: "92872629", classroomId: "32947750",
                                 courseName: "软件工程", title: "期末 小论文",
                                 deadlineMs: now + 62 * 86_400_000,
                                 publishedMs: now - 32 * 86_400_000, link: ""),
            YuketangAPI.Homework(leafId: "92862771", classroomId: "32947750",
                                 courseName: "软件工程", title: "期末测试",
                                 deadlineMs: now + 62 * 86_400_000 + 3_600_000,
                                 publishedMs: now - 32 * 86_400_000, link: ""),
        ]
    }

    /// CI 截图模式：连系统通知授权框也不弹，保证截图干净。
    /// 只影响 CI 运行，真机正常使用时恒为 false。
    static var ciMode: Bool {
        CommandLine.arguments.contains("-ci")
    }

    static var tab: Int {
        guard let i = CommandLine.arguments.firstIndex(of: "-tab"),
              i + 1 < CommandLine.arguments.count,
              let v = Int(CommandLine.arguments[i + 1]) else { return 0 }
        return v
    }

    /// 往 Store 里灌一套可信的演示数据（不联网）
    static func seed() {
        let s = Store.shared
        s.accessToken = "demo-token"
        s.savedAccount = "2025000001"
        s.savedPassword = "demo"
        s.userName = "演示用户"
        s.monitorOn = true
        s.smartMode = false
        s.sessionExpired = false
        s.lastHeartbeatAt = Int64(Date().timeIntervalSince1970 * 1000) - 8_000
        s.lastScanAt = Int64(Date().timeIntervalSince1970 * 1000) - 45_000
        s.lastScanResult = "已签到 2 条"
        s.lastScanOutcomes = [
            "高等数学|二维码签到|1|签到成功（码 8421）",
            "大学物理|一键签到|1|签到成功（check_type=7）",
        ].joined(separator: "\n")

        // 时段
        s.watchWindows = ["08:00-10:05", "10:20-12:05"]
        s.watchPlanDate = Store.todayTag()

        // 课表缓存
        // 按"今天星期几"生成，保证今日卡/三格 有内容
        let today = MissGuard.weekday()
        func wd(_ offset: Int) -> Int { ((today - 1 + offset) % 7) + 1 }
        let courses: [[String: Any]] = [
            ["name": "高等数学", "weekday": today, "start": 1, "end": 2,
             "week": "1-16周", "teacher": "王建国", "room": "明理楼 A203"],
            ["name": "大学物理", "weekday": today, "start": 3, "end": 4,
             "week": "1-16周", "teacher": "李慧", "room": "明理楼 B105"],
            ["name": "软件工程综合实训", "weekday": today, "start": 5, "end": 8,
             "week": "1-16周", "teacher": "张涛", "room": "实训楼 C401"],
            ["name": "线性代数", "weekday": wd(1), "start": 1, "end": 2,
             "week": "1-16周", "teacher": "陈颖", "room": "明理楼 A108"],
            ["name": "数据结构", "weekday": wd(2), "start": 3, "end": 4,
             "week": "1-16周", "teacher": "刘洋", "room": "信工楼 D302"],
            ["name": "大学英语", "weekday": wd(3), "start": 5, "end": 6,
             "week": "1-16周", "teacher": "Sarah", "room": "外语楼 E201"],
            ["name": "体育", "weekday": wd(4), "start": 7, "end": 8,
             "week": "1-16周", "teacher": "赵强", "room": "体育馆"],
        ]
        if let d = try? JSONSerialization.data(withJSONObject: courses),
           let str = String(data: d, encoding: .utf8) {
            s.jwCache = str
            s.jwCacheAt = Int64(Date().timeIntervalSince1970 * 1000) - 3_600_000
        }
        s.jwUser = "2025000001"
        s.termStartMs = Int64(Date().timeIntervalSince1970 * 1000) - 35 * 86_400_000

        // 日志
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        s.clearLogs()
        s.addLog(LogItem(ts: now - 45_000, course: "高等数学", action: "二维码签到",
                         ok: true, detail: "签到成功（码 8421）"))
        s.addLog(LogItem(ts: now - 46_000, course: "大学物理", action: "一键签到",
                         ok: true, detail: "签到成功（check_type=7）"))
        s.addLog(LogItem(ts: now - 3_600_000, course: "线性代数", action: "二维码签到",
                         ok: false, detail: "签到已关闭"))

        // 漏签留痕
        s.addMissTrace(MissTrace(
            key: "\(Store.todayTag())|线性代数|1|08:20-10:00",
            course: "线性代数",
            window: "08:00-10:05",
            ts: now - 600_000,
            seen: false
        ))
    }
}
