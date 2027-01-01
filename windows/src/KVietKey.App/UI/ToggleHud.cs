using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Threading;

namespace KVietKey.App.UI;

/// <summary>Bảng nhỏ hiện gần con trỏ khi chuyển Việt/Anh bằng phím tắt, rồi tự ẩn. Không lấy focus của ứng dụng đang gõ.</summary>
internal sealed class ToggleHud : Window
{
    private readonly TextBlock _letter = Ui.Label("", 14, FontWeight.Bold, KV.White);
    private readonly TextBlock _text = Ui.Label("", 14, FontWeight.SemiBold, KV.White);
    private readonly Border _box;
    private readonly DispatcherTimer _timer = new() { Interval = TimeSpan.FromMilliseconds(900) };

    public ToggleHud()
    {
        SystemDecorations = SystemDecorations.None;
        Background = Brushes.Transparent;
        TransparencyLevelHint = [WindowTransparencyLevel.Transparent];
        ShowInTaskbar = false;
        ShowActivated = false;
        Focusable = false;
        IsHitTestVisible = false;
        Topmost = true;
        CanResize = false;
        SizeToContent = SizeToContent.WidthAndHeight;
        var row = Ui.HStack(8, _letter, _text);
        row.HorizontalAlignment = HorizontalAlignment.Center;
        Content = _box = new Border { Child = row, Padding = new Thickness(12, 7), CornerRadius = new CornerRadius(9) };
        _timer.Tick += (_, _) => { _timer.Stop(); Hide(); };
    }

    public void ShowFor(bool vietnamese, (int X, int Y)? anchor)
    {
        _letter.Text = vietnamese ? "V" : "E";
        _text.Text = vietnamese ? "Tiếng Việt" : "English";
        _box.Background = vietnamese ? KV.Blue : KV.Navy;
        if (anchor is { } a) Position = new PixelPoint(a.X + 14, a.Y + 18);
        if (!IsVisible) Show();
        _timer.Stop();
        _timer.Start();
    }
}
