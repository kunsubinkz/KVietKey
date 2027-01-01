using System.Diagnostics;
using System.Runtime.InteropServices;
using static KVietKey.Platform.Windows.NativeMethods;

namespace KVietKey.Platform.Windows;

/// <summary>
/// Cho biết ô đang focus là ô mật khẩu hay thanh địa chỉ trình duyệt. Việc hỏi ứng dụng khác (UI Automation) chạy trên một luồng
/// riêng; nơi khác chỉ đọc kết quả gần nhất nên không bao giờ phải chờ, kể cả khi ứng dụng đích bị treo.
/// </summary>
public sealed class FocusInspector : IDisposable
{
    private const int UIA_AutomationIdPropertyId = 30011;
    private const int UIA_ClassNamePropertyId = 30012;
    private const int UIA_IsPasswordPropertyId = 30019;

    /// <summary>Gộp các sự kiện focus dồn dập: đợi yên một chút rồi chỉ dò một lần.</summary>
    private const int SettleMs = 40;
    /// <summary>Chưa có câu trả lời sau chừng này thì coi như ô thường, để một ứng dụng treo không làm mất tiếng Việt.</summary>
    private const int StaleMs = 500;

    private readonly AutoResetEvent _wake = new(false);
    private readonly Thread _thread;
    private readonly Func<(bool Password, bool AddressBar)> _inspect;
    private volatile bool _stopped;
    private volatile bool _password;
    private volatile bool _addressBar;
    private long _pendingSince;
    private IUIAutomation? _automation;
    private bool _unavailable;

    public FocusInspector() : this(null) { }

    /// <summary><paramref name="inspect"/> chỉ thay khi kiểm thử.</summary>
    internal FocusInspector(Func<(bool Password, bool AddressBar)>? inspect)
    {
        _inspect = inspect ?? Inspect;
        _thread = new Thread(Run) { Name = "KVietKey.Focus", IsBackground = true };
        if (OperatingSystem.IsWindows()) _thread.SetApartmentState(ApartmentState.MTA);
        _thread.Start();
    }

    private bool IsStale
    {
        get
        {
            long since = Volatile.Read(ref _pendingSince);
            return since != 0 && Environment.TickCount64 - since > StaleMs;
        }
    }

    public bool IsPassword => _password && !IsStale;
    public bool IsAddressBar => _addressBar && !IsStale;

    /// <summary>Focus có thể đã đổi. Trả về ngay, gọi dồn dập cũng chỉ dò một lần.</summary>
    public void Request()
    {
        if (_stopped) return;
        Interlocked.CompareExchange(ref _pendingSince, Math.Max(1, Environment.TickCount64), 0);
        _wake.Set();
    }

    public void Dispose()
    {
        _stopped = true;
        _wake.Set();
    }

    private void Run()
    {
        while (true)
        {
            _wake.WaitOne();
            if (_stopped) return;
            Thread.Sleep(SettleMs);
            _wake.Reset();
            (bool Password, bool AddressBar) found = default;
            try { found = _inspect(); }
            catch (Exception e) { Debug.WriteLine($"[Focus] {e.Message}"); }
            (_password, _addressBar) = found;
            Volatile.Write(ref _pendingSince, 0);
        }
    }

    private (bool Password, bool AddressBar) Inspect()
    {
        // Ô nhập Win32 cổ điển: biết ngay từ kiểu cửa sổ, không cần UI Automation.
        if (ClassicEditIsPassword() is { } classic) return (classic, false);
        if (_unavailable) return default;
        _automation ??= CreateAutomation();
        if (_automation is null || _automation.GetFocusedElement(out var element) != 0 || element is null) return default;
        try
        {
            bool password = Property(element, UIA_IsPasswordPropertyId) is true;
            bool addressBar = !password && IsAddressBarElement(
                Property(element, UIA_ClassNamePropertyId) as string, () => Property(element, UIA_AutomationIdPropertyId) as string);
            return (password, addressBar);
        }
        finally
        {
            Marshal.ReleaseComObject(element);
        }
    }

    /// <summary>Chromium (Chrome, Edge, Brave, Cốc Cốc…) đặt tên lớp riêng cho thanh địa chỉ; Firefox đặt automation ID.</summary>
    internal static bool IsAddressBarElement(string? className, Func<string?> automationId) =>
        className is "OmniboxViewViews" || automationId() is "urlbar-input";

    private static object? Property(IUIAutomationElement element, int id) =>
        element.GetCurrentPropertyValue(id, out var value) == 0 ? value : null;

    /// <summary>null nếu ô đang focus không phải ô nhập Win32 cổ điển.</summary>
    private static unsafe bool? ClassicEditIsPassword()
    {
        uint thread = GetWindowThreadProcessId(GetForegroundWindow(), out _);
        var info = new GUITHREADINFO { cbSize = (uint)Marshal.SizeOf<GUITHREADINFO>() };
        if (thread == 0 || !GetGUIThreadInfo(thread, ref info) || info.hwndFocus == 0) return null;
        char* buffer = stackalloc char[64];
        int n = GetClassName(info.hwndFocus, buffer, 64);
        var name = new string(buffer, 0, n);
        if (name is "ConsoleWindowClass" or "CASCADIA_HOSTING_WINDOW_CLASS") return false;
        if (!name.Equals("Edit", StringComparison.OrdinalIgnoreCase)) return null;
        return (GetWindowLongPtr(info.hwndFocus, GWL_STYLE) & (nint)ES_PASSWORD) != 0;
    }

    private IUIAutomation? CreateAutomation()
    {
        try
        {
            var type = Type.GetTypeFromCLSID(new Guid("ff48dba4-60ef-4201-aa87-54103eef594e"));
            return type is null ? null : (IUIAutomation?)Activator.CreateInstance(type);
        }
        catch (Exception e) when (e is COMException or InvalidCastException or NotSupportedException or PlatformNotSupportedException)
        {
            _unavailable = true;
            return null;
        }
    }

    // Giao diện COM: chỉ khai báo đến hàm cần dùng; các hàm đứng trước phải có mặt để đúng vị trí trong vtable.
    // IID và thứ tự hàm lấy từ UIAutomationClient.h của Windows SDK.

    [ComImport, Guid("30cbe57d-d9d0-452a-ab13-7ac5ac4825ee"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IUIAutomation
    {
        [PreserveSig] int CompareElements(nint el1, nint el2);
        [PreserveSig] int CompareRuntimeIds(nint a, nint b);
        [PreserveSig] int GetRootElement(out IUIAutomationElement root);
        [PreserveSig] int ElementFromHandle(nint hwnd, out IUIAutomationElement element);
        [PreserveSig] int ElementFromPoint(long pt, out IUIAutomationElement element);
        [PreserveSig] int GetFocusedElement(out IUIAutomationElement element);
    }

    [ComImport, Guid("d22108aa-8ac5-49a5-837b-37bbb3d7591e"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IUIAutomationElement
    {
        [PreserveSig] int SetFocus();
        [PreserveSig] int GetRuntimeId(nint runtimeId);
        [PreserveSig] int FindFirst(int scope, nint condition, out IUIAutomationElement found);
        [PreserveSig] int FindAll(int scope, nint condition, nint found);
        [PreserveSig] int FindFirstBuildCache(int scope, nint condition, nint cache, out IUIAutomationElement found);
        [PreserveSig] int FindAllBuildCache(int scope, nint condition, nint cache, nint found);
        [PreserveSig] int BuildUpdatedCache(nint cache, out IUIAutomationElement updated);
        [PreserveSig] int GetCurrentPropertyValue(int propertyId, [MarshalAs(UnmanagedType.Struct)] out object value);
        [PreserveSig] int GetCurrentPropertyValueEx(int propertyId, int ignoreDefault, [MarshalAs(UnmanagedType.Struct)] out object value);
        [PreserveSig] int GetCachedPropertyValue(int propertyId, [MarshalAs(UnmanagedType.Struct)] out object value);
        [PreserveSig] int GetCachedPropertyValueEx(int propertyId, int ignoreDefault, [MarshalAs(UnmanagedType.Struct)] out object value);
        [PreserveSig] int GetCurrentPatternAs(int patternId, nint riid, nint pattern);
        [PreserveSig] int GetCachedPatternAs(int patternId, nint riid, nint pattern);
        [PreserveSig] int GetCurrentPattern(int patternId, [MarshalAs(UnmanagedType.IUnknown)] out object pattern);
    }
}
