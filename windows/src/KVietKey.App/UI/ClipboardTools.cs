using System.Runtime.InteropServices;
using Avalonia.Controls;
using Avalonia.Input.Platform;
using Avalonia.Threading;
using KVietKey.Core;
using KVietKey.Engine;

namespace KVietKey.App.UI;

/// <summary>Công cụ cho văn bản đã copy: bỏ dấu, slug, đổi hoa/thường, chuyển mã.</summary>
internal static class ClipboardTools
{
    public static IEnumerable<(string Title, Func<string, string> Apply)> Tools() =>
    [
        (Loc.Tr("Bỏ dấu tiếng Việt", "Remove Vietnamese accents"), TextTools.RemoveDiacritics),
        (Loc.Tr("Tạo slug (ha-noi-mua-thu)", "Make slug (ha-noi-mua-thu)"), TextTools.Slug),
        (Loc.Tr("CHỮ HOA", "UPPERCASE"), TextTools.Uppercase),
        (Loc.Tr("chữ thường", "lowercase"), TextTools.Lowercase),
        (Loc.Tr("Hoa Đầu Mỗi Từ", "Title Case"), TextTools.TitleCase),
        (Loc.Tr("Hoa đầu câu", "Sentence case"), TextTools.SentenceCase),
    ];

    // Clipboard của Windows dùng chung cho mọi ứng dụng: khi ứng dụng khác đang mở thì lệnh gọi ném COMException.
    private static async Task<T?> Guard<T>(Func<Task<T>> action)
    {
        for (int attempt = 0; attempt < 3; attempt++)
        {
            try { return await action(); }
            catch (Exception e) when (e is COMException or TimeoutException or InvalidOperationException) { await Task.Delay(40); }
        }
        return default;
    }

    private static Task<string?> GetTextAsync(IClipboard clipboard) => Guard(clipboard.TryGetTextAsync);

    public static Task<bool> SetTextAsync(IClipboard clipboard, string text) =>
        Guard(async () => { await clipboard.SetTextAsync(text); return true; });

    /// <summary>Đọc văn bản trong clipboard, biến đổi rồi ghi lại. Trả về false nếu clipboard không có văn bản hoặc đang bận.</summary>
    public static async Task<bool> RunAsync(TopLevel top, Func<string, string> apply)
    {
        if (top.Clipboard is not { } clipboard) return false;
        var text = await GetTextAsync(clipboard);
        return !string.IsNullOrEmpty(text) && await SetTextAsync(clipboard, apply(text));
    }

    /// <summary>Đọc clipboard từ luồng hook cho gõ tắt: chờ tối đa 150 ms, và cắt bớt nếu quá dài.</summary>
    public static string ReadForMacro(Func<IClipboard?> clipboard)
    {
        try
        {
            var read = Dispatcher.UIThread.InvokeAsync(() => clipboard() is { } c ? GetTextAsync(c) : Task.FromResult<string?>(null));
            if (!read.Wait(150)) return "";
            var text = read.Result ?? "";
            return text.Length <= 5000 ? text : text[..(char.IsHighSurrogate(text[4999]) ? 4999 : 5000)];
        }
        catch (AggregateException)
        {
            return "";
        }
    }
}
