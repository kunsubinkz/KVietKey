using System.Globalization;
using System.Text;

namespace KVietKey.Engine;

/// <summary>Các phép biến đổi văn bản tiếng Việt thường dùng. Giống <c>TextTools.swift</c>.</summary>
public static class TextTools
{
    /// <summary><c>Đường phố</c> → <c>Duong pho</c>. Không đụng tới dấu của chữ viết khác.</summary>
    public static string RemoveDiacritics(string text)
    {
        var sb = new StringBuilder(text.Length);
        foreach (var c in text.Normalize(NormalizationForm.FormD))
        {
            if (c is '\u0300' or '\u0301' or '\u0302' or '\u0303' or '\u0306' or '\u0309' or '\u031B' or '\u0323') continue;
            sb.Append(c switch { 'đ' => 'd', 'Đ' => 'D', _ => c });
        }
        return sb.ToString().Normalize(NormalizationForm.FormC);
    }

    /// <summary><c>Hà Nội, mùa thu!</c> → <c>ha-noi-mua-thu</c>.</summary>
    public static string Slug(string text)
    {
        var sb = new StringBuilder(text.Length);
        foreach (var c in RemoveDiacritics(text).ToLowerInvariant())
        {
            if (char.IsAsciiLetterOrDigit(c)) sb.Append(c);
            else if (sb.Length > 0 && sb[^1] != '-') sb.Append('-');
        }
        return sb.ToString().TrimEnd('-');
    }

    public static string Uppercase(string text) => text.ToUpperInvariant();
    public static string Lowercase(string text) => text.ToLowerInvariant();

    private static bool IsMark(char c) => char.GetUnicodeCategory(c) is UnicodeCategory.NonSpacingMark;

    /// <summary>Viết hoa chữ đầu mỗi từ, phần còn lại viết thường.</summary>
    public static string TitleCase(string text)
    {
        var chars = text.ToLowerInvariant().ToCharArray();
        bool start = true;
        for (int i = 0; i < chars.Length; i++)
        {
            var c = chars[i];
            if (IsMark(c)) continue;
            if (start) chars[i] = char.ToUpperInvariant(c);
            start = !(char.IsLetterOrDigit(c) || c is '\'' or '’');
        }
        return new string(chars);
    }

    /// <summary>Viết hoa chữ đầu câu, phần còn lại viết thường.</summary>
    public static string SentenceCase(string text)
    {
        var chars = text.ToLowerInvariant().ToCharArray();
        bool start = true, afterPunctuation = false;
        for (int i = 0; i < chars.Length; i++)
        {
            var c = chars[i];
            if (IsMark(c)) continue;
            if (char.IsLetterOrDigit(c))
            {
                if (start) chars[i] = char.ToUpperInvariant(c);
                start = afterPunctuation = false;
                continue;
            }
            // Dấu chấm chỉ kết thúc câu khi có khoảng trắng theo sau (không phải 3.5 hay vnexpress.net).
            if (c is '\n' or '\r' || (char.IsWhiteSpace(c) && afterPunctuation)) start = true;
            if (c is '.' or '!' or '?' or '…') afterPunctuation = true;
            else if (c is not ('"' or '”' or '’' or '\'' or ')' or ']')) afterPunctuation = false;
        }
        return new string(chars);
    }
}
