import AppKit
import SwiftUI
import VietEngine

/// Trang Chẩn đoán: số liệu độ trễ, những thứ có thể gây xung đột, ô gõ thử và báo cáo. Tự cập nhật khi đang mở.
struct DiagnosticsPage: View {
    @ObservedObject var controller: InputController
    @State private var sample = ""

    var body: some View {
        PageScaffold(title: tr("Chẩn đoán", "Diagnostics"),
                     subtitle: tr("Dùng khi gõ bị chậm, lặp chữ hoặc không ra dấu.", "For when typing is slow, duplicated or unaccented.")) {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                VStack(alignment: .leading, spacing: 16) {
                    status
                    numbers(controller.stats.data)
                }
            }
            typingTest
            HStack(spacing: 10) {
                Button(tr("Sao chép báo cáo", "Copy report")) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(controller.stats.report(environment: environment), forType: .string)
                }
                Button(tr("Đặt lại số liệu", "Reset numbers")) { controller.stats.clear() }
            }
            .buttonStyle(KOutlineButton())
            Hint(tr("Báo cáo chỉ có số liệu, tên ứng dụng bị chậm và các mục trạng thái ở trên. Nội dung bạn gõ không bao giờ được lưu.",
                    "The report only has numbers, names of slow apps and the status items above. What you type is never stored."))
        }
    }

    // MARK: Trạng thái

    private var status: some View {
        let conflicts = AdvancedPage.runningConflicts()
        let source = InputSources.currentName ?? "?"
        return KCard(spacing: 10) {
            CardTitle(tr("Trạng thái", "Status"))
            check(tr("Bắt phím", "Key capture"),
                  controller.permissionLost ? tr("mất quyền Trợ năng", "Accessibility permission lost")
                      : controller.tap.isRunning ? tr("đang chạy", "running") : tr("chưa chạy", "not running"),
                  ok: controller.tap.isRunning && !controller.permissionLost)
            check(tr("Ô nhập bảo mật", "Secure input"),
                  controller.secureInput ? tr("đang bật, tạm dừng gõ tiếng Việt", "on, Vietnamese is paused")
                      + (controller.secureInputHolder.map { tr(" (có thể do \($0))", " (possibly \($0))") } ?? "") : tr("không", "off"),
                  ok: !controller.secureInput)
            check(tr("Bàn phím macOS", "macOS input source"),
                  InputSources.currentIsVietnamese ? tr("\(source): sẽ gõ trùng, hãy chuyển sang ABC", "\(source): conflicts, switch to ABC") : source,
                  ok: !InputSources.currentIsVietnamese)
            check(tr("Bộ gõ khác", "Other input apps"),
                  conflicts.isEmpty ? tr("không có", "none") : conflicts.joined(separator: ", "), ok: conflicts.isEmpty)
        }
    }

    private func check(_ title: String, _ value: String, ok: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 13)).foregroundStyle(ok ? Color.green : Color.orange)
            row(title, value)
        }
    }

    private var environment: [String] {
        [
            "capture: \(controller.tap.isRunning ? "running" : "stopped")\(controller.permissionLost ? " (permission lost)" : "")",
            "secure input: \(controller.secureInput ? "on (\(controller.secureInputHolder ?? "?"))" : "off")",
            "input source: \(InputSources.currentName ?? "?")",
            "other input apps: \(AdvancedPage.runningConflicts().joined(separator: ", "))",
        ]
    }

    // MARK: Số liệu

    private func numbers(_ d: InputStats.Data) -> some View {
        KCard(spacing: 10) {
            CardTitle(tr("Số liệu từ \(d.since.formatted(date: .abbreviated, time: .shortened))", "Since \(d.since.formatted(date: .abbreviated, time: .shortened))"))
            row(tr("Số phím đã xử lý", "Keys handled"), "\(d.keys)")
            row(tr("Thời gian xử lý một phím", "Time to handle a key"), latency(d.handling))
            row(tr("Thời gian phím phải chờ", "Time a key waits"), latency(d.waiting))
            row(tr("Phím xử lý chậm (trên 20 ms)", "Slow keys (over 20 ms)"), slowKeys(d))
            row(tr("Từ bị ngắt giữa chừng", "Words interrupted midway"), "\(d.midWordResets.values.reduce(0, +))")
            row(tr("Lần bắt phím bị gián đoạn", "Capture interruptions"),
                "\(d.tapTimeouts + d.tapDisabledByUser + d.tapRepairs + d.permissionLosses)")
        }
    }

    private func slowKeys(_ d: InputStats.Data) -> String {
        guard let worst = d.slowByApp.max(by: { $0.value < $1.value }) else { return "0" }
        let total = d.slowByApp.values.reduce(0, +)
        return tr("\(total), nhiều nhất ở \(AppInfo.name(for: worst.key))", "\(total), mostly in \(AppInfo.name(for: worst.key))")
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).font(.kv(13)).foregroundStyle(KV.text2)
            Spacer()
            Text(value).font(.kv(13, .semibold)).foregroundStyle(KV.ink).monospacedDigit().multilineTextAlignment(.trailing)
        }
    }

    private func latency(_ h: LatencyHistogram) -> String {
        guard h.total > 0 else { return "–" }
        return String(format: tr("giữa %.2f · 99%% dưới %.1f · lâu nhất %.1f ms", "median %.2f · 99%% under %.1f · longest %.1f ms"),
                      h.percentile(0.5), h.percentile(0.99), h.maxMs)
    }

    // MARK: Gõ thử

    /// Phím cần gõ và kết quả đúng theo kiểu gõ đang chọn.
    static func sampleKeys(for method: InputMethod) -> String {
        switch method {
        case .telex, .combined: return "tieengs Vieetj"
        case .vni: return "tie6ng1 Vie6t5"
        case .viqr: return "tie^'ng Vie^.t"
        }
    }

    private var typingTest: some View {
        let charset = controller.prefs.settings.charset
        let done = sample.trimmingCharacters(in: .whitespaces) == charset.encode("tiếng Việt")
        return KCard(spacing: 10) {
            CardTitle(tr("Gõ thử", "Typing test"))
            HStack(spacing: 10) {
                TextField(tr("Gõ: \(Self.sampleKeys(for: controller.prefs.settings.method))", "Type: \(Self.sampleKeys(for: controller.prefs.settings.method))"), text: $sample)
                    .textFieldStyle(.plain).font(.kv(14)).foregroundStyle(KV.ink)
                    .padding(.horizontal, 14).frame(height: 44)
                    .background(RoundedRectangle(cornerRadius: 12).fill(KV.bg))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(KV.border2, lineWidth: 1))
                if done { Image(systemName: "checkmark.circle.fill").font(.system(size: 20)).foregroundStyle(Color.green) }
            }
            Hint(controller.vietnamese ? tr("Phải ra “tiếng Việt”.", "Should give “tiếng Việt”.")
                                       : tr("Đang ở chế độ tiếng Anh, hãy chuyển sang tiếng Việt trước.", "Currently in English mode, switch to Vietnamese first."))
        }
    }
}
