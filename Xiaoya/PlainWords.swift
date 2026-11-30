import Foundation

/// 错误码 / 引擎原始文案 → 用户看得懂的一句话。
/// 逐行对照 Android `PlainWords.kt`，算法必须同构 —— 这里每个函数都标注了对应的 Android 行号语义。
enum PlainWords {

    /// 结论段：去掉「已签到 / 签到成功」这类成功标记，只留第一个分隔符之前那一段。
    ///
    /// 对应 Android `verdictHead`（PlainWords.kt:39-43）。
    /// 后台结果串可能是 `已签到 ✓ · 401 登录过期`：整串找关键词会把「已经签成了」
    /// 误判成「登录过期」，横幅于是报「本轮没查成」。只认句首就不会。
    static func verdictHead(_ raw: String) -> String {
        var s = raw
        for n in ["已签到", "签到成功", TimetableWindows.IDLE_NOTE, "✓"] {
            s = s.replacingOccurrences(of: n, with: "")
        }
        let seps = CharacterSet(charactersIn: "·；;")
        let first = s.components(separatedBy: seps).first ?? ""
        return first.trimmingCharacters(in: .whitespaces)
    }

    /// 根本没查成（网络/登录/授权），要和「查了但没签到」严格分开。
    ///
    /// 对应 Android `isScanError`（PlainWords.kt:46-54）：
    /// 先取 verdictHead，再用**包含**判关键词列表。
    /// ★ 不能改成 hasPrefix，也不能整串 contains —— 前者漏掉「拉取课程失败」，
    ///   后者会把「已签到 ✓ · 401」误判成失败。两个坑 Android 都踩过并修好了。
    static func isScanError(_ raw: String) -> Bool {
        let head = verdictHead(raw)
        if head.isEmpty { return false }
        let keys = [
            "网络", "超时", "timeout", "失败", "异常", "未登录", "过期", "失效",
            "无法", "拒绝", "取不到", "没拿到",
        ]
        return keys.contains { head.contains($0) }
    }

    /// 一行结论用（对应 Android `headline`，PlainWords.kt:14-31）
    static func headline(_ raw: String) -> String {
        let t = raw.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { return "扫描中" }
        if t.contains("定位签到") { return "这节要你本人在教室点，App 替不了" }
        if t.contains("已签到") || t.contains("签到成功") { return "签到成功" }
        if t.contains("已关闭") { return "这节课没开签到（或已经结束）" }
        if t.contains("过期") || t.contains("失效") || t.contains("401") {
            return "登录过期了，点这里重登（不用重输密码）"
        }
        if t.contains("超时") || t.contains("网络") || t.contains("timeout") {
            return "网络不通，等下会自动重试"
        }
        if t.contains("暂无") { return "现在没有要签的课" }
        return t
    }

    /// 失败原因说人话（对应 Android `explain`，PlainWords.kt:57-87）
    /// 找不到映射就原样返回，绝不吞掉信息。
    static func explain(_ raw: String) -> String {
        var t = verdictHead(raw)
        if t.isEmpty { t = raw.trimmingCharacters(in: .whitespaces) }
        if t.isEmpty { return "" }
        let map: [(String, String)] = [
            ("定位签到需本人在教室", "这节课学校要求本人在教室定位签到，本机无法代签。请打开平台本人在教室完成。"),
            ("定位签到", "这节课要你本人在教室点，App 替不了。现在去教室打开平台签一下。"),
            ("手动签到", "这节课要你本人手动确认，请打开平台自己点一下。"),
            ("无值守时段", "现在不在监控时段"),
            ("未登录", "还没登录学校账号。登录后监控会自动接上。"),
            ("拉取课程失败", "课表没拉到。网络或登录可能有问题，点重试。"),
            ("全部", "所有课都没查成，网络或登录有问题，点这里重试。"),
            ("取不到签到码", "平台没给签到码，可能是签到刚开或刚关。等下一轮会自动再试。"),
            ("不允许", "平台拒绝了这次提交（可能不在签到时段）。下一轮会再试。"),
            ("sign_in_type", "遇到了没见过的签到类型，本机不认识，不会瞎点。请手动去平台签。"),
            ("一键签到失败", "一键签到被平台拒绝了，可能不在时段。下一轮会再试。"),
            ("签到已关闭", "这节课的签到窗口已经关了，不用再点。"),
            ("已签到过", "这节课已经签过了，重复签到不会失败。"),
            ("already register", "这节课已经签过了，重复签到不会失败。"),
            ("already signed", "这节课已经签过了，重复签到不会失败。"),
            ("登录已过期", "登录状态到期了。点下面的「重新登录」，密码还在，不用重输。"),
            ("登录过期", "登录状态到期了。点下面的「重新登录」，密码还在，不用重输。"),
            ("超过15分钟未更新", "后台可能被系统清理了。点「恢复监控」把监控拉起来。"),
            ("网络", "网连不上。连着 WiFi 或流量时会自动重试，不用管。"),
            ("超时", "服务器半天没回。稍等一会会自动重试。"),
        ]
        let low = t.lowercased()
        for (k, v) in map where t.contains(k) || low.contains(k.lowercased()) { return v }
        return t
    }

    /// 这条失败要不要用红色（挡路）而不是橙色（能自愈）
    static func isSerious(_ raw: String) -> Bool {
        let head = verdictHead(raw)
        return needsSelf(raw) || head.contains("失效") || head.contains("过期") || head.contains("授权")
    }

    /// 需本人签到：定位 / 手动。这类结果 ok=false，永远不能算成功。
    static func needsSelf(_ raw: String) -> Bool {
        let t = raw.trimmingCharacters(in: .whitespaces)
        return t.contains("定位") || t.contains("需本人") || t.contains("手动签到")
    }

    /// 三格里「提交」那格的一句话（混合结果不能被 any{ok} 吞成"已签到"）
    static func submitLine(_ results: [ScanOutcome]) -> String {
        if results.isEmpty { return "本轮没有检测到进行中的签到" }
        let ok = results.filter { $0.ok }.count
        let bad = results.count - ok
        if bad == 0 { return "全部 \(ok) 个课已签" }
        if ok == 0 {
            return results.contains(where: { needsSelf($0.detail) })
                ? "需要你本人去签" : "\(bad) 个需处理"
        }
        return "\(ok) 条成功，\(bad) 条需要处理"
    }

    static func selfTitle(_ course: String) -> String { "需要你本人去签 · \(course)" }

    static func selfBody() -> String { explain("定位签到") }
}
