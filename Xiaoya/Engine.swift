import Foundation

// ============================================================
//  课表 → 扫描时段（对应 TimetableWindows.kt）
// ============================================================
enum TimetableWindows {
    /// 提前量：上课前 20 分钟开始扫
    static let LEAD_MIN = 20
    /// 课后缓冲，与 MissGuard.BUFFER_MIN 同一值
    static let TAIL_MIN = 5

    static let STALE_NOTE = "今天没有要守的时段了，明天按课表继续"
    static let IDLE_NOTE = "时段外待命"

    struct Slot: Identifiable, Equatable {
        var id: String { text }
        var startMin: Int
        var endMin: Int
        var courses: [String]
        var text: String {
            String(format: "%02d:%02d-%02d:%02d",
                   (startMin / 60) % 24, startMin % 60, (endMin / 60) % 24, endMin % 60)
        }
    }

    static func today(courses: [JwAPI.Course], weekday: Int, week: Int, summer: Bool) -> [Slot] {
        var raw: [Slot] = []
        for c in courses {
            guard c.weekday == weekday, !c.name.isEmpty else { continue }
            if week > 0 && !MissGuard.matchWeek(c.weekText, week) { continue }
            guard let (s, e) = MissGuard.windowOf(c, summer: summer) else { continue }
            let start = max(s - LEAD_MIN, 0)
            raw.append(Slot(startMin: start, endMin: min(e + TAIL_MIN, 24 * 60), courses: [c.name]))
        }
        return merge(raw)
    }

    static func merge(_ slots: [Slot]) -> [Slot] {
        guard !slots.isEmpty else { return [] }
        let sorted = slots.sorted { ($0.startMin, $0.endMin) < ($1.startMin, $1.endMin) }
        var out: [Slot] = []
        var cur = sorted[0]
        for i in 1..<sorted.count {
            let n = sorted[i]
            if n.startMin <= cur.endMin {
                cur = Slot(startMin: cur.startMin,
                           endMin: max(cur.endMin, n.endMin),
                           courses: Array(Set(cur.courses + n.courses)).sorted())
            } else {
                out.append(cur); cur = n
            }
        }
        out.append(cur)
        return out
    }

    static func toWatchWindows(_ slots: [Slot]) -> Set<String> { Set(slots.map { $0.text }) }

    static func allFinishedToday(_ windows: [(Int, Int)], nowMin: Int) -> Bool {
        guard !windows.isEmpty else { return false }
        for (_, end) in windows {
            if end > 24 * 60 { return false }
            if end > nowMin { return false }
        }
        return true
    }

    /// 今天没课但还挂着旧时段
    static func runsOnStaleWindowsToday(courses: [JwAPI.Course], weekday: Int, week: Int,
                                        summer: Bool, watchWindows: Set<String>,
                                        watchPlanDate: String) -> Bool {
        if courses.isEmpty { return false }
        if watchWindows.isEmpty { return false }
        if watchPlanDate.isEmpty { return false }
        return today(courses: courses, weekday: weekday, week: week, summer: summer).isEmpty
    }
}

// ============================================================
//  值守时段判定（对应 WatchWindow.kt）
// ============================================================
enum WatchWindow {
    struct Window { var startMin: Int; var endMin: Int }

    static func parse(_ raw: Set<String>) -> [Window] {
        raw.compactMap { s -> Window? in
            let parts = s.split(separator: "-").map(String.init)
            guard parts.count == 2,
                  let a = toMin(parts[0]), let b = toMin(parts[1]) else { return nil }
            return a <= b ? Window(startMin: a, endMin: b) : Window(startMin: a, endMin: 24 * 60 + b)
        }.sorted { $0.startMin < $1.startMin }
    }

    static func toMin(_ s: String) -> Int? {
        let p = s.trimmingCharacters(in: .whitespaces).split(separator: ":").map(String.init)
        guard p.count == 2, let h = Int(p[0]), let m = Int(p[1]),
              (0...23).contains(h), (0...59).contains(m) else { return nil }
        return h * 60 + m
    }

    /// 提前量默认 0（时段本身已按"上课前 20 分钟"生成，不再叠加）
    static func inWindow(_ windows: [Window], leadMinutes: Int = 0, now: Date = Date()) -> Bool {
        let cal = Calendar.current.dateComponents([.hour, .minute], from: now)
        let cur = (cal.hour ?? 0) * 60 + (cal.minute ?? 0)
        let curNextDay = cur + 24 * 60
        return windows.contains { w in
            let start = w.startMin - leadMinutes
            if cur >= start && cur <= w.endMin { return true }
            if w.endMin > 24 * 60 && curNextDay <= w.endMin { return true }
            return false
        }
    }

    static func nextWindowIn(_ windows: [Window], now: Date = Date()) -> Int {
        guard !windows.isEmpty else { return -1 }
        let cal = Calendar.current.dateComponents([.hour, .minute], from: now)
        let cur = (cal.hour ?? 0) * 60 + (cal.minute ?? 0)
        var best = Int.max
        for w in windows {
            var d = w.startMin - cur
            if d < 0 { d += 24 * 60 }
            if d < best { best = d }
        }
        return best == Int.max ? -1 : best
    }

    static func nextWindowText(_ windows: [Window], now: Date = Date()) -> String {
        guard !windows.isEmpty else { return "无值守时段" }
        let cal = Calendar.current.dateComponents([.hour, .minute], from: now)
        let cur = (cal.hour ?? 0) * 60 + (cal.minute ?? 0)
        var best: Window?
        var bestD = Int.max
        for w in windows {
            var d = w.startMin - cur
            if d < 0 { d += 24 * 60 }
            if d < bestD { bestD = d; best = w }
        }
        guard let w = best else { return "无值守时段" }
        let label = String(format: "%02d:%02d-%02d:%02d",
                           w.startMin / 60, w.startMin % 60, (w.endMin / 60) % 24, w.endMin % 60)
        let whenTxt: String
        if bestD == 0 { whenTxt = "现在" }
        else if bestD < 60 { whenTxt = "\(bestD) 分钟后" }
        else { whenTxt = "\(bestD / 60)小时\(bestD % 60 > 0 ? "\(bestD % 60)分" : "")后" }
        return "\(label)（\(whenTxt) 开始）"
    }
}

// ============================================================
//  漏签判定（对应 MissGuard.kt）
// ============================================================
enum MissGuard {
    static let BUFFER_MIN = 5

    struct Miss: Identifiable, Equatable {
        var id: String { key }
        var course: String
        var weekday: Int
        var startSection: Int
        var startMin: Int
        var endMin: Int
        var remindAfterMin: Int
        var key: String
        var windowText: String { "\(hm(startMin))-\(hm(endMin))" }
    }

    static func misses(courses: [JwAPI.Course], weekday: Int, dateTag: String, nowMin: Int,
                       summer: Bool, signedOk: [String: Int], already: Set<String>,
                       exempt: Set<String> = [], week: Int = 0) -> [Miss] {
        guard !courses.isEmpty else { return [] }
        // 不知道第几周时不判漏签
        if week <= 0 { return [] }
        let exemptNames = Set(exempt.map { $0.trimmingCharacters(in: .whitespaces) })
        let today = courses.filter { c in
            c.weekday == weekday && !c.name.isEmpty
                && !exemptNames.contains(c.name.trimmingCharacters(in: .whitespaces))
                && matchWeek(c.weekText, week)
        }
        let signedKeys = signedSectionKeys(courses: today, signedOk: signedOk)
        var out: [Miss] = []
        for c in today.sorted(by: {
            (JwAPI.majorSection($0.startSection), $0.startSection, $0.name)
                < (JwAPI.majorSection($1.startSection), $1.startSection, $1.name)
        }) {
            if signedKeys.contains("\(c.name.trimmingCharacters(in: .whitespaces))|\(c.startSection)") { continue }
            guard let (s, e) = windowOf(c, summer: summer) else { continue }
            let remindAfter = e + BUFFER_MIN
            if nowMin < remindAfter { continue }
            let key = "\(dateTag)|\(c.name)|\(c.startSection)|\(s)-\(e)"
            let sectionKey = "\(dateTag)|\(c.name)|\(c.startSection)"
            if already.contains(where: { $0 == key || $0.hasPrefix(sectionKey + "|") }) { continue }
            out.append(Miss(course: c.name, weekday: c.weekday, startSection: c.startSection,
                            startMin: s, endMin: e, remindAfterMin: remindAfter, key: key))
        }
        return out.sorted {
            ($0.remindAfterMin, $0.startMin, $0.course) < ($1.remindAfterMin, $1.startMin, $1.course)
        }
    }

    static func signedSectionKeys(courses: [JwAPI.Course], signedOk: [String: Int]) -> Set<String> {
        guard !courses.isEmpty, !signedOk.isEmpty else { return [] }
        var out: Set<String> = []
        let groups = Dictionary(grouping: courses) { $0.name.trimmingCharacters(in: .whitespaces) }
        for (name, group) in groups where !name.isEmpty {
            var left = signedOk[name] ?? 0
            if left <= 0 { continue }
            let sorted = group.sorted {
                (JwAPI.majorSection($0.startSection), $0.startSection)
                    < (JwAPI.majorSection($1.startSection), $1.startSection)
            }
            for c in sorted {
                if left <= 0 { break }
                out.insert("\(name)|\(c.startSection)")
                left -= 1
            }
        }
        return out
    }

    static func windowOf(_ c: JwAPI.Course, summer: Bool) -> (Int, Int)? {
        let startTxt = JwAPI.majorStartTime(JwAPI.majorSection(c.startSection), summer: summer)
        let span = JwAPI.sectionTime(c.endSection, summer: summer)
        guard let s = WatchWindow.toMin(startTxt),
              let e = WatchWindow.toMin(span.components(separatedBy: "-").last ?? ""),
              e > s else { return nil }
        return (s, e)
    }

    static func hm(_ min: Int) -> String { String(format: "%02d:%02d", (min / 60) % 24, min % 60) }

    static func weekday(_ d: Date = Date()) -> Int {
        let w = Calendar.current.component(.weekday, from: d)  // 1=周日
        return w == 1 ? 7 : w - 1
    }

    static func minuteOfDay(_ d: Date = Date()) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    static func dateTag(_ d: Date = Date()) -> String { Store.dateTag(ms: Int64(d.timeIntervalSince1970 * 1000)) }

    static func coursesFromCache(_ raw: String) -> [JwAPI.Course] {
        guard !raw.isEmpty, let data = raw.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return arr.compactMap { o in
            let name = (o["name"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { return nil }
            return JwAPI.Course(name: name,
                                weekday: o["weekday"] as? Int ?? 0,
                                startSection: o["start"] as? Int ?? 0,
                                endSection: o["end"] as? Int ?? 0,
                                weekText: o["week"] as? String ?? "",
                                teacher: o["teacher"] as? String ?? "",
                                room: o["room"] as? String ?? "")
        }
    }

    // ---- 文案 ----
    static func notiTitle(_ m: Miss) -> String { "可能漏签 · \(m.course)" }
    static func notiBody(_ m: Miss) -> String {
        "\(m.course) 今天这节课的开签时间已经过了（\(m.windowText)），没查到你的签到记录。"
            + "如果今天确实开了签到，尽快去平台补签，或问一下老师。"
    }
    static func traceTitle(course: String, window: String) -> String {
        window.isEmpty ? "\(course) 可能漏签" : "\(course) 可能漏签（\(window)）"
    }
    static let TRACE_BODY = "开签时间已过，没查到签到记录。"
    static let TRACE_SUB = "去平台看看能不能补签，或联系老师。"
    static func traceSummary(_ n: Int) -> String { "今天有 \(n) 节课可能漏签" }

    // ---- 周次匹配 ----
    static func matchWeek(_ weekText: String, _ current: Int) -> Bool {
        if weekText.isEmpty { return true }
        if current <= 0 { return true }
        let text = weekText.trimmingCharacters(in: .whitespaces)

        if let weird = parseConcatWeeks(text) { return weird.contains(current) }

        // "周 单" → "周(单)"
        var normalized = text
        if let re = try? NSRegularExpression(pattern: "([周wW])\\s*([单双])") {
            let ns = text as NSString
            normalized = re.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: ns.length),
                                                     withTemplate: "$1($2)")
        }

        var matched = false
        var anyWeek = false
        var anyUnknown = false
        let seps = CharacterSet(charactersIn: ",，;； \u{3000}\t")
        let segs = normalized.components(separatedBy: seps).filter { !$0.isEmpty }

        let pattern = "^\\s*(\\d{1,2})\\s*(?:-\\s*(\\d{1,2}))?\\s*[周wW]?\\s*[（(]?\\s*([单双]?)\\s*[)）]?\\s*$"
        guard let re = try? NSRegularExpression(pattern: pattern) else { return true }

        for seg in segs {
            let ns = seg as NSString
            guard let m = re.firstMatch(in: seg, range: NSRange(location: 0, length: ns.length)) else {
                anyUnknown = true; continue
            }
            func g(_ i: Int) -> String {
                let r = m.range(at: i)
                return r.location == NSNotFound ? "" : ns.substring(with: r)
            }
            guard let a = Int(g(1)) else { continue }
            let b = Int(g(2)) ?? a
            if !(1...60).contains(a) || !(1...60).contains(b) { anyUnknown = true; continue }
            anyWeek = true
            if !(a...b).contains(current) { continue }
            let mark = g(3)
            if mark == "单" && current % 2 == 0 { continue }
            if mark == "双" && current % 2 != 0 { continue }
            matched = true
            break
        }
        if !anyWeek || anyUnknown { return true }
        return matched
    }

    private static func parseConcatWeeks(_ raw: String) -> Set<Int>? {
        let banned = Set(",，;；-—~周()（）单双第")
        if raw.contains(where: { $0.isWhitespace || banned.contains($0) }) { return nil }
        if raw.isEmpty || !raw.allSatisfy({ $0.isNumber }) { return nil }
        if raw.count < 4 || raw.count % 2 != 0 { return nil }
        var weeks: [Int] = []
        var idx = raw.startIndex
        while idx < raw.endIndex {
            let next = raw.index(idx, offsetBy: 2)
            guard let v = Int(raw[idx..<next]), (1...60).contains(v) else { return nil }
            weeks.append(v); idx = next
        }
        let rebuilt = weeks.map { String(format: "%02d", $0) }.joined()
        if rebuilt != raw { return nil }
        return Set(weeks)
    }

    static func currentWeek(_ date: Date = Date(), termStartMs: Int64, manualWeek: Int) -> Int {
        if termStartMs <= 0 { return manualWeek }
        var cal = Calendar.current
        cal.firstWeekday = 2   // 周一
        let start = Date(timeIntervalSince1970: Double(termStartMs) / 1000)
        let startOfDay = cal.startOfDay(for: start)
        // 对齐到那一周的周一
        let wd = cal.component(.weekday, from: startOfDay)   // 1=周日
        let back = (wd + 5) % 7
        guard let monday = cal.date(byAdding: .day, value: -back, to: startOfDay) else { return manualWeek }
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: monday),
                                      to: cal.startOfDay(for: date)).day ?? 0
        if days < 0 { return manualWeek }
        return min(max(days / 7 + 1, 1), 30)
    }

    static func checkNow(coursesCache: String, summer: Bool, signedOk: [String: Int],
                         already: Set<String>, exempt: Set<String> = [], week: Int = 0,
                         now: Date = Date()) -> [Miss] {
        misses(courses: coursesFromCache(coursesCache),
               weekday: weekday(now), dateTag: dateTag(now),
               nowMin: minuteOfDay(now), summer: summer,
               signedOk: signedOk, already: already, exempt: exempt, week: week)
    }
}
