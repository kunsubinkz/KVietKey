using System.Diagnostics;
using System.Runtime.InteropServices;
using static KVietKey.Platform.Windows.NativeMethods;

namespace KVietKey.Platform.Windows;

/// <summary>
/// Báo khi có click chuột ở bất kỳ đâu, bằng Raw Input. Khác với hook chuột mức thấp (WH_MOUSE_LL), Windows không chờ bộ gõ xử lý
/// xong từng cử động chuột, nên bộ gõ bận cỡ nào con trỏ cũng không khựng.
/// </summary>
public sealed class MouseClickMonitor : IDisposable
{
    // RI_MOUSE_*_BUTTON_DOWN: trái, phải, giữa, hai nút phụ.
    private const ushort AnyButtonDown = 0x0001 | 0x0004 | 0x0010 | 0x0040 | 0x0100;

    private readonly Action _onMouseDown;
    private readonly MessageLoopThread _loop;
    private nint _window;

    public MouseClickMonitor(Action onMouseDown)
    {
        _onMouseDown = onMouseDown;
        _loop = new MessageLoopThread("KVietKey.Mouse", Install, Uninstall, OnMessage);
    }

    /// <summary>false nếu Windows từ chối; khi đó bộ gõ vẫn chạy, chỉ kém nhận biết việc đổi vị trí con trỏ bằng chuột.</summary>
    public bool Start()
    {
        try
        {
            _loop.Start();
            return true;
        }
        catch (InvalidOperationException e)
        {
            Debug.WriteLine($"[Mouse] {e.Message}");
            return false;
        }
    }

    public void Dispose() => _loop.Stop();

    internal static bool IsButtonDown(ushort buttonFlags) => (buttonFlags & AnyButtonDown) != 0;

    private unsafe void Install()
    {
        // Cửa sổ chỉ nhận thông điệp, không hiện ra; WM_INPUT được đọc ngay trong vòng lặp nên không cần lớp cửa sổ riêng.
        _window = CreateWindowEx(0, "STATIC", null, 0, 0, 0, 0, 0, HWND_MESSAGE, 0, 0, 0);
        if (_window == 0) throw new InvalidOperationException($"CreateWindowEx thất bại ({Marshal.GetLastWin32Error()})");
        var device = new RAWINPUTDEVICE
        {
            usUsagePage = HID_USAGE_PAGE_GENERIC, usUsage = HID_USAGE_GENERIC_MOUSE, dwFlags = RIDEV_INPUTSINK, hwndTarget = _window,
        };
        if (!RegisterRawInputDevices(&device, 1, (uint)sizeof(RAWINPUTDEVICE)))
        {
            int error = Marshal.GetLastWin32Error();
            DestroyWindow(_window);
            _window = 0;
            throw new InvalidOperationException($"RegisterRawInputDevices thất bại ({error})");
        }
    }

    private unsafe void Uninstall()
    {
        var device = new RAWINPUTDEVICE { usUsagePage = HID_USAGE_PAGE_GENERIC, usUsage = HID_USAGE_GENERIC_MOUSE, dwFlags = RIDEV_REMOVE };
        RegisterRawInputDevices(&device, 1, (uint)sizeof(RAWINPUTDEVICE));
        if (_window != 0) DestroyWindow(_window);
        _window = 0;
    }

    private unsafe void OnMessage(MSG msg)
    {
        if (msg.message != WM_INPUT) return;
        RAWMOUSEINPUT input;
        uint size = (uint)sizeof(RAWMOUSEINPUT);
        uint read = GetRawInputData(msg.lParam, RID_INPUT, &input, ref size, (uint)sizeof(RAWINPUTHEADER));
        if (read == uint.MaxValue || read < sizeof(RAWMOUSEINPUT) || input.header.dwType != RIM_TYPEMOUSE) return;
        if (IsButtonDown(input.mouse.usButtonFlags)) _onMouseDown();
    }
}
