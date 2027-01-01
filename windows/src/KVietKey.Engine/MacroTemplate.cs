using System.Globalization;
using System.Text;

namespace KVietKey.Engine;

/// <summary>Nội dung gõ tắt có biến (<c>{ngày}</c>, <c>{giờ}</c>, <c>{clipboard}</c>…), nhiều dòng hoặc vị trí con trỏ. Giống <c>MacroTemplate.swift</c>.</summary>
public static class MacroTemplate
{
    private enum Token { Date, Time, Weekday, Clipboard, Cursor, Newline }

    private static readonly Dictionary<string, Token> Names = new(StringComparer.Ordinal)
    {
        ["ngày"] = Token.Date, ["date"] = Token.Date, ["giờ"] = Token.Time, ["time"] = Token.Time,
        ["thứ"] = Token.Weekday, ["weekday"] = Token.Weekday, ["clipboard"] = Token.Clipboard,
        ["con trỏ"] = Token.Cursor, ["cursor"] = Token.Cursor, ["xuống dòng"] = Token.Newline, ["enter"] = Token.Newline,
    };

    private static readonly string[] Weekdays = ["Chủ Nhật", "Thứ Hai", "Thứ Ba", "Thứ Tư", "Thứ Năm", "Thứ Sáu", "Thứ Bảy"];

    /// <summary>Cách viết ký tự xuống dòng trong file .txt (mỗi mục một dòng).</summary>
    public const string NewlineToken = "{xuống dòng}";

    /// <summary>Văn bản Unicode, xuống dòng bằng <c>\n</c>; <c>AfterCursor</c> null nếu không đặt vị trí con trỏ.</summary>
    public readonly record struct Output(string Text, string? AfterCursor);

    private static bool TryToken(string text, int start, out Token token, out int end)
    {
        token = default;
        end = text.IndexOf('}', start);
        return end > start && Names.TryGetValue(text[(start + 1)..end].Normalize(NormalizationForm.FormC).ToLowerInvariant(), out token);
    }

    /// <summary>Cần xử lý riêng thay vì gõ thẳng ra.</summary>
    public static bool IsTemplate(string text)
    {
        if (text.AsSpan().IndexOfAny('\n', '\r') >= 0) return true;
        for (int i = text.IndexOf('{'); i >= 0; i = text.IndexOf('{', i + 1))
            if (TryToken(text, i, out _, out _)) return true;
        return false;
    }

    /// <summary><paramref name="clipboard"/> chỉ được gọi khi nội dung có dùng tới. Biến không nhận ra được giữ nguyên.</summary>
    public static Output Resolve(string template, DateTime now, Func<string> clipboard)
    {
        var text = new StringBuilder();
        int? cursor = null;
        for (int i = 0; i < template.Length; i++)
        {
            if (template[i] != '{' || !TryToken(template, i, out var token, out int end))
            {
                text.Append(template[i]);
                continue;
            }
            switch (token)
            {
                case Token.Date: text.Append(now.ToString("dd'/'MM'/'yyyy", CultureInfo.InvariantCulture)); break;
                case Token.Time: text.Append(now.ToString("HH':'mm", CultureInfo.InvariantCulture)); break;
                case Token.Weekday: text.Append(Weekdays[(int)now.DayOfWeek]); break;
                case Token.Clipboard: text.Append(clipboard()); break;
                case Token.Newline: text.Append('\n'); break;
                case Token.Cursor: cursor = text.Length; break;
            }
            i = end;
        }
        static string Clean(string s) => s.Replace("\r\n", "\n").Replace('\r', '\n');
        var all = text.ToString();
        return new Output(Clean(all), cursor is { } c ? Clean(all[c..]) : null);
    }
}
