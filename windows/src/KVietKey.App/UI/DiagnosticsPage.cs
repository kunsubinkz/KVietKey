using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Threading;
using KVietKey.Core;

namespace KVietKey.App.UI;

/// <summary>Trang Chẩn đoán: trạng thái, số liệu độ trễ và báo cáo. Tự cập nhật khi đang mở.</summary>
internal static class DiagnosticsPage
{
    public static Control Create(AppServices s, Binder b)
    {
        Control Row(string title, Func<string> value)
        {
            var text = Ui.Label("", 13, FontWeight.SemiBold);
            text.HorizontalAlignment = HorizontalAlignment.Right;
            b.Add(() => text.Text = value());
            var g = new Grid { ColumnDefinitions = new ColumnDefinitions("*,Auto"), ColumnSpacing = 12 };
            g.Children.Add(Ui.Label(title, 13, FontWeight.Normal, KV.Text2));
            Grid.SetColumn(text, 1);
            g.Children.Add(text);
            return g;
        }

        InputStats.Data d = s.Controller.Stats.Snapshot();
        b.Add(() => d = s.Controller.Stats.Snapshot());
        static string Latency(LatencyHistogram h) => h.Total() == 0 ? "–"
            : Loc.Tr($"giữa {h.Percentile(0.5):F2} · 99% dưới {h.Percentile(0.99):F1} · lâu nhất {h.MaxMs:F1} ms",
                $"median {h.Percentile(0.5):F2} · 99% under {h.Percentile(0.99):F1} · longest {h.MaxMs:F1} ms");

        var conflicts = s.System.FindConflictingInputApps();
        string None() => Loc.Tr("không có", "none");

        var status = Ui.Card(10, Ui.CardTitle(Loc.Tr("Trạng thái", "Status")),
            Row(Loc.Tr("Bắt phím", "Key capture"), () => s.IsHookRunning ? Loc.Tr("đang chạy", "running") : Loc.Tr("chưa chạy", "not running")),
            Row(Loc.Tr("Ô mật khẩu", "Password field"), () => s.Controller.SecureInput ? Loc.Tr("có, tạm dừng gõ tiếng Việt", "yes, Vietnamese is paused") : Loc.Tr("không", "no")),
            Row(Loc.Tr("Ứng dụng phía trước chạy quyền admin", "Foreground app runs as admin"),
                () => s.Controller.ForegroundElevated ? Loc.Tr("có, Windows không cho gõ vào", "yes, Windows blocks typing into it") : Loc.Tr("không", "no")),
            Row(Loc.Tr("Bộ gõ khác", "Other input apps"), () => conflicts.Count == 0 ? None() : string.Join(", ", conflicts)));

        var numbers = Ui.Card(10, Ui.CardTitle(Loc.Tr("Số liệu", "Numbers")),
            Row(Loc.Tr("Số phím đã xử lý", "Keys handled"), () => d.Keys.ToString()),
            Row(Loc.Tr("Thời gian xử lý một phím", "Time to handle a key"), () => Latency(d.Handling)),
            Row(Loc.Tr("Thời gian phím phải chờ", "Time a key waits"), () => Latency(d.Waiting)),
            Row(Loc.Tr("Phím xử lý chậm (trên 20 ms)", "Slow keys (over 20 ms)"),
                () => d.SlowByApp.Count == 0 ? "0" : $"{d.SlowByApp.Values.Sum()} ({d.SlowByApp.MaxBy(e => e.Value).Key})"),
            Row(Loc.Tr("Từ bị ngắt giữa chừng", "Words interrupted midway"), () => d.MidWordResets.Values.Sum().ToString()),
            Row(Loc.Tr("Lần Windows gỡ bộ bắt phím", "Times Windows removed the hook"), () => d.HookLosses.ToString()));

        string Report() => s.Controller.Stats.Report(Pages.Version,
        [
            $"hook: {(s.IsHookRunning ? "running" : "stopped")}",
            $"foreground admin: {s.Controller.ForegroundElevated}",
            $"other input apps: {string.Join(", ", conflicts)}",
            $"crash log: {(File.Exists(Path.Combine(s.Prefs.Directory, CrashLog.FileName)) ? "yes" : "no")}",
        ]);

        Button copy = null!;
        copy = Ui.Outline(Loc.Tr("Sao chép báo cáo", "Copy report"), async () =>
        {
            if (TopLevel.GetTopLevel(copy)?.Clipboard is { } clipboard) await ClipboardTools.SetTextAsync(clipboard, Report());
        });
        var clear = Ui.Outline(Loc.Tr("Đặt lại số liệu", "Reset numbers"), () => { s.Controller.Stats.Clear(); b.Refresh(); });

        var page = Pages.Scaffold(Loc.Tr("Chẩn đoán", "Diagnostics"),
            Loc.Tr("Dùng khi gõ bị chậm, lặp chữ, treo hoặc không ra dấu.", "For when typing is slow, duplicated, frozen or unaccented."), null,
            status, numbers, Ui.HStack(10, copy, clear),
            Ui.Hint(Loc.Tr("Báo cáo chỉ có số liệu, tên ứng dụng bị chậm và các mục trạng thái ở trên. Nội dung bạn gõ không bao giờ được lưu.",
                "The report only has numbers, names of slow apps and the status items above. What you type is never stored.")));

        var timer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) };
        timer.Tick += (_, _) => b.Refresh();
        page.AttachedToVisualTree += (_, _) => timer.Start();
        page.DetachedFromVisualTree += (_, _) => timer.Stop();
        return page;
    }
}
