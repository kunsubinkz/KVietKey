using System.Runtime.InteropServices;
using static KVietKey.Platform.Windows.NativeMethods;

namespace KVietKey.Platform.Windows;

/// <summary>Vị trí con trỏ chuột (pixel màn hình) — dùng để đặt panel gần biểu tượng khay.</summary>
public static partial class WindowsCursor
{
    [LibraryImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool GetCursorPos(out POINT point);

    public static (int X, int Y)? TryGet() => GetCursorPos(out var p) ? (p.x, p.y) : null;
}

/// <summary>Vị trí con trỏ nhập liệu (pixel màn hình).</summary>
public static class WindowsCaret
{
    /// <summary>null nếu ứng dụng đang dùng không cho biết (nhiều ứng dụng tự vẽ con trỏ).</summary>
    public static (int X, int Y)? TryGet()
    {
        var info = new GUITHREADINFO { cbSize = (uint)Marshal.SizeOf<GUITHREADINFO>() };
        if (!GetGUIThreadInfo(0, ref info) || info.hwndCaret == 0 || info.rcCaret.bottom <= info.rcCaret.top) return null;
        var p = new POINT { x = info.rcCaret.left, y = info.rcCaret.bottom };
        return ClientToScreen(info.hwndCaret, ref p) ? (p.x - 14, p.y - 12) : null;
    }
}
