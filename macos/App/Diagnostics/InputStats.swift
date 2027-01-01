import Foundation
import os

/// Phân bố thời gian theo các ngăn cố định (ms). Chỉ giữ số đếm, không giữ từng lần đo.
struct LatencyHistogram: Codable, Equatable, Sendable {
    static let bounds: [Double] = [0.1, 0.25, 0.5, 1, 2, 4, 8, 16, 32, 64, 128, 256]

    /// Ngăn cuối là "lớn hơn mọi giới hạn".
    private(set) var counts = [Int](repeating: 0, count: bounds.count + 1)
    private(set) var maxMs = 0.0

    var total: Int { counts.reduce(0, +) }

    mutating func add(_ ms: Double) {
        counts[Self.bounds.firstIndex { ms <= $0 } ?? Self.bounds.count] += 1
        maxMs = max(maxMs, ms)
    }

    /// Cận trên của ngăn chứa phân vị `p` (0…1); không vượt quá giá trị lớn nhất đã đo.
    func percentile(_ p: Double) -> Double {
        let n = total
        guard n > 0 else { return 0 }
        let rank = max(1, Int((Double(n) * p).rounded(.up)))
        var seen = 0
        for (i, c) in counts.enumerated() {
            seen += c
            if seen >= rank { return i < Self.bounds.count ? min(Self.bounds[i], maxMs) : maxMs }
        }
        return maxMs
    }
}

/// Số liệu chẩn đoán lớp bắt/gửi phím, để tìm nguyên nhân lỗi hiếm gặp.
/// CHỈ có số đếm, thời gian và bundle ID của ứng dụng bị chậm — không bao giờ có phím hay nội dung đã gõ.
/// Lưu trên máy, không gửi đi đâu. Dùng được từ mọi luồng.
final class InputStats {
    /// Lý do bộ đệm bị xóa khi đang gõ dở một từ.
    enum ResetCause: String, Sendable { case appSwitch, settings, tapDisabled }

    struct Data: Codable, Equatable, Sendable {
        var since = Date()
        var keys = 0
        /// Thời gian bộ gõ xử lý một phím.
        var handling = LatencyHistogram()
        /// Thời gian phím nằm chờ trước khi bộ gõ nhận được (luồng chính bận, máy bận).
        var waiting = LatencyHistogram()
        /// Số phím xử lý lâu hơn `slowMs`, theo ứng dụng.
        var slowByApp: [String: Int] = [:]
        var midWordResets: [String: Int] = [:]
        var tapTimeouts = 0
        var tapDisabledByUser = 0
        var tapRepairs = 0
        var permissionLosses = 0
    }

    static let slowMs = 20.0

    private struct State { var data: Data; var dirty = false }
    private let state: OSAllocatedUnfairLock<State>
    private let file: URL?

    var data: Data { state.withLock { $0.data } }

    static var defaultFile: URL {
        Preferences.macroURL.deletingLastPathComponent().appendingPathComponent("stats.json")
    }

    /// `file == nil`: chỉ giữ trong bộ nhớ (các chế độ test).
    init(file: URL?) {
        self.file = file
        let saved = file.flatMap { try? Foundation.Data(contentsOf: $0) }
            .flatMap { try? JSONDecoder().decode(Data.self, from: $0) } ?? Data()
        state = OSAllocatedUnfairLock(initialState: State(data: saved))
    }

    private func update(_ change: @Sendable (inout Data) -> Void) {
        state.withLock {
            change(&$0.data)
            $0.dirty = true
        }
    }

    func key(handlingMs: Double, waitingMs: Double?, app: String?) {
        update {
            $0.keys += 1
            $0.handling.add(handlingMs)
            if let waitingMs { $0.waiting.add(waitingMs) }
            if handlingMs > Self.slowMs { $0.slowByApp[app ?? "?", default: 0] += 1 }
        }
    }

    func midWordReset(_ cause: ResetCause) { update { $0.midWordResets[cause.rawValue, default: 0] += 1 } }
    func tapDisabled(timeout: Bool) { update { if timeout { $0.tapTimeouts += 1 } else { $0.tapDisabledByUser += 1 } } }
    func tapRepaired() { update { $0.tapRepairs += 1 } }
    func permissionLost() { update { $0.permissionLosses += 1 } }

    func clear() {
        update { $0 = Data() }
        save()
    }

    /// Ghi ra đĩa nếu có thay đổi. Việc ghi chạy ở luồng nền (trừ khi `wait`) để không làm chậm phím.
    func save(wait: Bool = false) {
        let pending = state.withLock { s -> Data? in
            defer { s.dirty = false }
            return s.dirty ? s.data : nil
        }
        guard let pending, let file, let json = try? JSONEncoder().encode(pending) else { return }
        let write = {
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? json.write(to: file, options: .atomic)
        }
        if wait { write() } else { DispatchQueue.global(qos: .utility).async(execute: write) }
    }

    /// Báo cáo dạng chữ để gửi kèm khi báo lỗi.
    func report(environment: [String] = []) -> String {
        let data = self.data
        func line(_ h: LatencyHistogram) -> String {
            String(format: "p50 ≤ %.2f ms, p99 ≤ %.2f ms, max %.1f ms (%d)", h.percentile(0.5), h.percentile(0.99), h.maxMs, h.total)
        }
        func list(_ d: [String: Int]) -> String {
            d.isEmpty ? "0" : d.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.map { "\($0.key)=\($0.value)" }.joined(separator: ", ")
        }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        return """
        KVietKey \(version) · macOS \(ProcessInfo.processInfo.operatingSystemVersionString)
        since: \(ISO8601DateFormatter().string(from: data.since))
        keys: \(data.keys)
        handling: \(line(data.handling))
        waiting: \(line(data.waiting))
        slow (> \(Int(Self.slowMs)) ms) by app: \(list(data.slowByApp))
        mid-word resets: \(list(data.midWordResets))
        tap: timeouts=\(data.tapTimeouts) byUser=\(data.tapDisabledByUser) repairs=\(data.tapRepairs) permissionLosses=\(data.permissionLosses)
        """ + environment.map { "\n" + $0 }.joined()
    }

    // MARK: Đồng hồ

    static func now() -> UInt64 { clock_gettime_nsec_np(CLOCK_UPTIME_RAW) }

    /// Thời gian (ms) từ lúc sự kiện phát sinh. nil nếu sự kiện không có dấu thời gian dùng được.
    /// Tùy máy, dấu thời gian là nano giây hoặc tick của `mach_absolute_time`: nhận giá trị nào rơi vào 10 giây gần đây.
    static func age(ofTimestamp timestamp: UInt64, now: UInt64 = now()) -> Double? {
        guard timestamp > 0 else { return nil }
        let ticks = Double(timestamp) * Double(timebase.numer) / Double(timebase.denom)
        for ns in [Double(timestamp), ticks] {
            let ms = (Double(now) - ns) / 1e6
            if ms >= 0, ms < 10_000 { return ms }
        }
        return nil
    }

    private static let timebase: mach_timebase_info_data_t = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return info
    }()
}
