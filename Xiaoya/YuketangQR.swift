import Foundation
import UIKit
import Vision

/// 雨课堂动态二维码 —— 对应 yuketang-box 的 QrTicket + QrCodec
///
/// 二维码里带的是四元组：`?c=<Base64URL ticket>&t=<毫秒时间戳>&s=<签名>&v=2`
/// **官方 10 秒时效**；扣掉 1.5 秒网络余量，8.5 秒后判死。
enum YuketangQR {

    struct Ticket: Equatable {
        var c: String
        var t: String
        var s: String
        var v: String
        var raw: String
        /// 解析时刻（本地时钟）。用它而不是 t 是为了防手机与服务端时差。
        var parsedAt: Date

        /// 时效按 `t` 与服务端对齐；t 可能是毫秒也可能是秒
        var issuedAt: Date? {
            guard let n = Double(t) else { return nil }
            let sec = n > 1_800_000_000_000 ? n / 1000 : n
            return Date(timeIntervalSince1970: sec)
        }

        /// 剩余可提交秒数（官方 10s − 1.5s 余量）
        var remainingSec: Int {
            guard let issued = issuedAt else { return 0 }
            let age = Date().timeIntervalSince(issued)
            return max(0, Int(8.5 - age))
        }

        var expired: Bool { remainingSec <= 0 }

        var summary: String {
            let c8 = c.count > 8 ? String(c.prefix(8)) + "…" : c
            return "c=\(c8)  t=\(t)  s=\(s.count > 6 ? String(s.prefix(6)) + "…" : s)  v=\(v)"
        }
    }

    /// 解析二维码内容 / 粘贴的链接 / query 串 / JSON
    static func parse(_ raw: String, now: Date = Date()) -> Ticket? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        var bag: [String: String] = [:]

        // 1) JSON 形式 {"c":"..","t":"..","s":"..","v":"2"}
        if text.hasPrefix("{"), let d = text.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
            for (k, v) in obj {
                bag[k] = (v as? String) ?? "\(v)"
            }
        }

        // 2) URL / query 串形式
        if bag.isEmpty {
            let query: String = {
                if let q = URLComponents(string: text)?.query { return q }
                if let r = text.range(of: "?") { return String(text[r.upperBound...]) }
                return text
            }()
            for pair in query.split(separator: "&") {
                let kv = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                guard kv.count == 2 else { continue }
                let k = String(kv[0])
                let v = String(kv[1]).removingPercentEncoding ?? String(kv[1])
                bag[k] = v
            }
        }

        guard let c = bag["c"], !c.isEmpty else { return nil }
        guard let t = bag["t"] ?? bag["timestamp"], !t.isEmpty else { return nil }
        guard let s = bag["s"] ?? bag["sign"], !s.isEmpty else { return nil }

        return Ticket(c: c,
                      t: t,
                      s: s,
                      v: bag["v"] ?? "2",
                      raw: text,
                      parsedAt: now)
    }

    /// 从图片识别二维码（相册选图 / 拍照）。
    /// 先做一次自动增强再识别，低对比度的投屏照片也能读。
    static func decode(image: UIImage) -> String? {
        guard let cg = image.cgImage else { return nil }

        if let s = detect(cg) { return s }

        // 二次尝试：放大到 1600px 再识别（小图/远距离拍照）
        let target: CGFloat = 1600
        let w = CGFloat(cg.width), h = CGFloat(cg.height)
        let scale = max(target / max(w, h), 1)
        if scale > 1.01 {
            let nw = Int(w * scale), nh = Int(h * scale)
            if let ctx = CGContext(data: nil, width: nw, height: nh,
                                   bitsPerComponent: 8, bytesPerRow: 0,
                                   space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
                ctx.interpolationQuality = .high
                ctx.draw(cg, in: CGRect(x: 0, y: 0, width: nw, height: nh))
                if let scaled = ctx.makeImage(), let s = detect(scaled) { return s }
            }
        }
        return nil
    }

    private static func detect(_ cg: CGImage) -> String? {
        let req = VNDetectBarcodesRequest()
        req.symbologies = [.qr]
        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        do {
            try handler.perform([req])
        } catch {
            return nil
        }
        guard let results = req.results else { return nil }
        for r in results {
            if let payload = r.payloadStringValue, !payload.isEmpty {
                return payload
            }
        }
        return nil
    }
}