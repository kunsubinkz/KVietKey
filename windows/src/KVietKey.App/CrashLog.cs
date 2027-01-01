using System.Text;
using Avalonia.Threading;
using KVietKey.Core;

namespace KVietKey.App;

/// <summary>
/// Bắt lỗi chưa xử lý: ghi vào <c>crash.log</c> trong thư mục dữ liệu. Lỗi ở giao diện thì app chạy tiếp, vì một cửa sổ hỏng không
/// đáng làm mất bộ gõ. File chỉ có loại lỗi và vị trí trong mã, không có nội dung đã gõ.
/// </summary>
internal static class CrashLog
{
    public const string FileName = "crash.log";
    private const long MaxBytes = 256 * 1024;

    private static readonly object Gate = new();
    private static string? _path;

    public static void Install(string directory)
    {
        _path = Path.Combine(directory, FileName);
        AppDomain.CurrentDomain.UnhandledException += (_, e) => Write("fatal", e.ExceptionObject as Exception);
        TaskScheduler.UnobservedTaskException += (_, e) => { Write("task", e.Exception); e.SetObserved(); };
    }

    /// <summary>Gọi trên luồng giao diện, sau khi Avalonia đã khởi động.</summary>
    public static void GuardUiThread() => Dispatcher.UIThread.UnhandledException += (_, e) =>
    {
        Write("ui", e.Exception);
        e.Handled = true;
    };

    public static void Write(string kind, Exception? exception)
    {
        if (_path is null || exception is null) return;
        try
        {
            lock (Gate)
            {
                Directory.CreateDirectory(Path.GetDirectoryName(_path)!);
                if (File.Exists(_path) && new FileInfo(_path).Length > MaxBytes) File.Delete(_path);
                File.AppendAllText(_path, Format(kind, exception));
            }
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { /* không ghi được thì thôi */ }
    }

    /// <summary>Không ghi <c>Message</c> vì thông báo lỗi có thể chứa dữ liệu của người dùng.</summary>
    internal static string Format(string kind, Exception exception)
    {
        var sb = new StringBuilder($"[{DateTimeOffset.Now:O}] {kind} KVietKey {UI.Pages.Version}\n");
        for (Exception? e = exception; e is not null; e = e.InnerException)
            sb.Append(e.GetType().FullName).Append($" (0x{e.HResult:X8})\n").Append(e.StackTrace).Append('\n');
        return sb.Append('\n').ToString();
    }
}
