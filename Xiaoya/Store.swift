import Foundation

/// 全局持久化 —— 对应 Android 的 Prefs（SharedPreferences）。
/// 卡密相关字段全部移除：不再校验 license_token / license_expire / license_dead。
final class Store: @unchecked Sendable {
    static let shared = Store()

    private let d = UserDefaults.standard

    private func s(_ k: String, _ def: String = "") -> String { d.string(forKey: k) ?? def }
    private func b(_ k: String, _ def: Bool) -> Bool {
        d.object(forKey: k) == nil ? def : d.bool(forKey: k)
    }
    private func i(_ k: String, _ def: Int) -> Int {
        d.object(forKey: k) == nil ? def : d.integer(forKey: k)
    }
    private func l(_ k: String, _ def: Int64 = 0) -> Int64 {
        d.object(forKey: k) == nil ? def : Int64(d.double(forKey: k))
    }
    private func setL(_ k: String, _ v: Int64) { d.set(Double(v), forKey: k) }

    // ==================== 登录态 ====================
    var accessToken: String {
        get { s("access_token") }
        set { d.set(newValue, forKey: "access_token") }
    }
    var refreshToken: String {
        get { s("refresh_token") }
        set { d.set(newValue, forKey: "refresh_token") }
    }
    var savedAccount: String {
        get { s("saved_account") }
        set { d.set(newValue.trimmingCharacters(in: .whitespaces), forKey: "saved_account") }
    }
    /// 密码存 Keychain（对应 Android 的 Keystore 加密）
    var savedPassword: String {
        get { Keychain.get("pwd") ?? "" }
        set { Keychain.set("pwd", newValue) }
    }
    var hasSavedCredential: Bool { !savedAccount.isEmpty && !savedPassword.isEmpty }

    var userName: String {
        get { s("user_name") }
        set { d.set(newValue, forKey: "user_name") }
    }
    var userId: String {
        get { s("user_id") }
        set { d.set(newValue, forKey: "user_id") }
    }
    var schoolName: String {
        get { s("school_name", "宁夏理工学院") }
        set { d.set(newValue, forKey: "school_name") }
    }
    var sessionExpired: Bool {
        get { b("session_expired", false) }
        set { d.set(newValue, forKey: "session_expired") }
    }
    var loggedIn: Bool { !accessToken.isEmpty }

    /// 免责声明是否已同意（独立字段，不能挂在登录态上）
    var disclaimerAccepted: Bool {
        get { b("disclaimer_accepted", false) }
        set { d.set(newValue, forKey: "disclaimer_accepted") }
    }

    // ==================== 运行状态 ====================
    var monitorOn: Bool {
        get { b("monitor_on", false) }
        set { d.set(newValue, forKey: "monitor_on") }
    }
    var monitorClosedByUser: Bool {
        get { b("monitor_closed_by_user", false) }
        set { d.set(newValue, forKey: "monitor_closed_by_user") }
    }
    var pollSeconds: Int {
        get { min(max(i("poll_seconds", 5), 3), 120) }
        set { d.set(min(max(newValue, 3), 120), forKey: "poll_seconds") }
    }
    var watchWindows: Set<String> {
        get { Set(d.stringArray(forKey: "watch_windows") ?? []) }
        set { d.set(Array(newValue), forKey: "watch_windows") }
    }
    var watchPlanDate: String {
        get { s("watch_plan_date") }
        set { d.set(newValue, forKey: "watch_plan_date") }
    }
    /// 默认 false = 全天（与 Android `a67dc25 ux-allday-1` 同一决策：宁可耗电不漏签）
    var smartMode: Bool {
        get { b("smart_mode", false) }
        set { d.set(newValue, forKey: "smart_mode") }
    }
    var summerTime: Bool {
        get { b("summer_time", false) }
        set { d.set(newValue, forKey: "summer_time") }
    }
    var allCourses: Bool {
        get {
            if d.object(forKey: "all_courses") == nil {
                return (d.stringArray(forKey: "enabled_groups") ?? []).isEmpty
            }
            return d.bool(forKey: "all_courses")
        }
        set { d.set(newValue, forKey: "all_courses") }
    }
    var selectedGroups: Set<String> { Set(d.stringArray(forKey: "enabled_groups") ?? []) }

    private static let NO_COURSE_SENTINEL = "__none__"
    var enabledGroups: Set<String> {
        get {
            if allCourses { return [] }
            let raw = selectedGroups
            return raw.isEmpty ? [Store.NO_COURSE_SENTINEL] : raw
        }
        set { d.set(Array(newValue), forKey: "enabled_groups") }
    }

    var alertOnSuccess: Bool {
        get { b("alert_success", true) }
        set { d.set(newValue, forKey: "alert_success") }
    }

    // ==================== 免打扰 ====================
    var quietEnabled: Bool {
        get { b("quiet_enabled", false) }
        set { d.set(newValue, forKey: "quiet_enabled") }
    }
    var quietStart: String {
        get { s("quiet_start", "23:00") }
        set { d.set(newValue, forKey: "quiet_start") }
    }
    var quietEnd: String {
        get { s("quiet_end", "07:00") }
        set { d.set(newValue, forKey: "quiet_end") }
    }

    func inQuietHour(_ now: Date = Date()) -> Bool {
        guard quietEnabled else { return false }
        guard let st = Store.parseHm(quietStart), let en = Store.parseHm(quietEnd) else { return false }
        if st == en { return false }
        let c = Calendar.current.dateComponents([.hour, .minute], from: now)
        let nowMin = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        return st < en ? (nowMin >= st && nowMin < en) : (nowMin >= st || nowMin < en)
    }

    static func parseHm(_ txt: String) -> Int? {
        let p = txt.trimmingCharacters(in: .whitespaces).split(separator: ":")
        guard p.count == 2, let h = Int(p[0]), let m = Int(p[1]),
              (0...23).contains(h), (0...59).contains(m) else { return nil }
        return h * 60 + m
    }

    // ==================== 教务 ====================
    var jwUser: String {
        get { s("jw_user") }
        set { d.set(newValue.trimmingCharacters(in: .whitespaces), forKey: "jw_user") }
    }
    var jwPassword: String {
        get { Keychain.get("jw_pwd") ?? "" }
        set { Keychain.set("jw_pwd", newValue) }
    }
    var termStartMs: Int64 {
        get { l("term_start") }
        set { setL("term_start", newValue) }
    }
    var timetableWeek: Int {
        get { i("tt_week", 0) }
        set { d.set(newValue, forKey: "tt_week") }
    }
    var jwCache: String {
        get { s("jw_cache") }
        set { d.set(newValue, forKey: "jw_cache") }
    }
    var jwCacheAt: Int64 {
        get { l("jw_cache_at") }
        set { setL("jw_cache_at", newValue) }
    }

    // ==================== 推送 ====================
    var pushKey: String {
        get { s("push_key") }
        set { d.set(newValue.trimmingCharacters(in: .whitespaces), forKey: "push_key") }
    }
    var pushEnabled: Bool {
        get { b("push_enabled", false) && !pushKey.isEmpty }
        set { d.set(newValue, forKey: "push_enabled") }
    }

    /// 已读过的站内公告 id（按 id 去重，避免每次启动重复弹）
    var lastNoticeId: String {
        get { s("last_notice_id") }
        set { d.set(newValue, forKey: "last_notice_id") }
    }

    // ==================== 台账 ====================
    func signedIds() -> Set<String> {
        Set(s("signed_ids").split(separator: "\n").map(String.init).filter { !$0.isEmpty })
    }
    func markSigned(_ rid: String) {
        var set = signedIds()
        set.insert(rid)
        var arr = Array(set)
        if arr.count > 300 { arr = Array(arr.suffix(300)) }
        d.set(arr.joined(separator: "\n"), forKey: "signed_ids")
    }
    func clearSigned() { d.set("", forKey: "signed_ids") }

    func recentCourseId(_ groupId: String) -> String { s("cid_\(groupId)") }
    func putRecentCourseId(_ groupId: String, _ courseId: String) {
        if !courseId.isEmpty { d.set(courseId, forKey: "cid_\(groupId)") }
    }

    // ==================== 日志 ====================
    func logs() -> [LogItem] {
        guard let raw = d.string(forKey: "logs"), let data = raw.data(using: .utf8),
              let arr = try? JSONDecoder().decode([LogItem].self, from: data) else { return [] }
        return arr.reversed()
    }
    func addLog(_ item: LogItem) {
        var arr = logs().reversed().map { $0 }
        arr.append(item)
        if arr.count > 300 { arr = Array(arr.suffix(300)) }
        if let data = try? JSONEncoder().encode(arr), let str = String(data: data, encoding: .utf8) {
            d.set(str, forKey: "logs")
        }
    }
    func clearLogs() {
        if let data = try? JSONEncoder().encode([LogItem]()), let str = String(data: data, encoding: .utf8) {
            d.set(str, forKey: "logs")
        }
    }

    func signedOkCoursesToday() -> [String: Int] {
        let today = Store.todayTag()
        var out: [String: Int] = [:]
        for it in logs() where it.ok {
            if Store.dateTag(ms: it.ts) == today {
                let k = it.course.trimmingCharacters(in: .whitespaces)
                out[k, default: 0] += 1
            }
        }
        return out
    }

    // ==================== 漏签留痕 ====================
    func missTraces() -> [MissTrace] {
        guard let raw = d.string(forKey: "miss_traces"), let data = raw.data(using: .utf8),
              let arr = try? JSONDecoder().decode([MissTrace].self, from: data) else { return [] }
        return arr
    }
    func addMissTrace(_ t: MissTrace) {
        var arr = missTraces()
        guard !arr.contains(where: { $0.key == t.key }) else { return }
        arr.append(t)
        if arr.count > 10 { arr = Array(arr.suffix(10)) }
        saveTraces(arr)
    }
    func markMissTraceSeen(_ key: String) {
        var arr = missTraces()
        for i in arr.indices where arr[i].key == key { arr[i].seen = true }
        saveTraces(arr)
    }
    private func saveTraces(_ arr: [MissTrace]) {
        if let data = try? JSONEncoder().encode(arr), let str = String(data: data, encoding: .utf8) {
            d.set(str, forKey: "miss_traces")
        }
    }
    func pruneMissTraces(_ todayTag: String) {
        saveTraces(missTraces().filter { $0.key.hasPrefix(todayTag + "|") })
    }

    func missNotifiedKeys() -> Set<String> {
        Set(s("miss_notified").split(separator: "\n").map(String.init).filter { !$0.isEmpty })
    }
    func addMissNotifiedKey(_ key: String) {
        var set = missNotifiedKeys()
        set.insert(key)
        var arr = Array(set).sorted()
        if arr.count > 200 { arr = Array(arr.suffix(200)) }
        d.set(arr.joined(separator: "\n"), forKey: "miss_notified")
    }
    func pruneMissNotifiedKeys(_ todayTag: String) {
        let kept = missNotifiedKeys().filter { $0.hasPrefix(todayTag + "|") }.sorted()
        d.set(kept.joined(separator: "\n"), forKey: "miss_notified")
    }

    // ==================== 心跳与上一轮结论 ====================
    var lastHeartbeatAt: Int64 {
        get { l("last_heartbeat_at") }
        set { setL("last_heartbeat_at", newValue) }
    }
    var lastScanResult: String {
        get { s("last_scan_result") }
        set { d.set(newValue, forKey: "last_scan_result") }
    }
    var lastScanOutcomes: String {
        get { s("last_scan_outcomes") }
        set { d.set(newValue, forKey: "last_scan_outcomes") }
    }
    var lastScanAt: Int64 {
        get { l("last_scan_at") }
        set { setL("last_scan_at", newValue) }
    }

    // ==================== 工具 ====================
    static func todayTag() -> String { dateTag(ms: Int64(Date().timeIntervalSince1970 * 1000)) }

    static func dateTag(ms: Int64) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
    }

    func logout() {
        accessToken = ""
        refreshToken = ""
        userName = ""
        userId = ""
        savedAccount = ""
        savedPassword = ""
        sessionExpired = false
        monitorOn = false
    }
}

// ==================== 数据模型 ====================

struct LogItem: Codable, Identifiable, Equatable {
    var id = UUID()
    var ts: Int64
    var course: String
    var action: String
    var ok: Bool
    var detail: String

    enum CodingKeys: String, CodingKey { case ts, course, action, ok, detail }

    init(ts: Int64, course: String, action: String, ok: Bool, detail: String) {
        self.ts = ts; self.course = course; self.action = action
        self.ok = ok; self.detail = detail
    }
}

struct MissTrace: Codable, Identifiable, Equatable {
    var id: String { key }
    var key: String
    var course: String
    var window: String
    var ts: Int64
    var seen: Bool
}

/// 引擎一轮的逐课结果
struct ScanOutcome: Identifiable, Equatable {
    var id = UUID()
    var course: String
    var action: String
    var ok: Bool
    var detail: String
}

// ==================== Keychain ====================

enum Keychain {
    private static let service = "com.signin.box.creds"

    static func set(_ key: String, _ value: String) {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
        ]
        SecItemDelete(q as CFDictionary)
        guard !value.isEmpty else { return }
        var add = q
        add[kSecValueData as String] = Data(value.utf8)
        SecItemAdd(add as CFDictionary, nil)
    }

    static func get(_ key: String) -> String? {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
