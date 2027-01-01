namespace KVietKey.Core;

/// <summary>
/// Nhận biết phím tắt chỉ gồm phím bổ trợ (vd. Ctrl + Shift: nhấn đủ rồi nhả).
/// Không kích hoạt khi tổ hợp chỉ là một phần của thao tác khác: Ctrl + Shift + Alt, Ctrl + Shift + Tab, Ctrl + Shift + click…
/// </summary>
internal sealed class ModifierHotkey
{
    private bool _armed;
    /// <summary>Đã có phím khác tham gia: bỏ qua cho tới khi nhả hết phím bổ trợ.</summary>
    private bool _blocked;

    /// <summary>Trạng thái phím bổ trợ thay đổi. Trả về <c>true</c> nếu phím tắt vừa được nhấn xong.</summary>
    public bool ModifiersChanged(ModifierKeys current, ModifierKeys hotkey)
    {
        if ((current & ~hotkey) != 0)
        {
            _armed = false;
            _blocked = true;
            return false;
        }
        if (current == hotkey)
        {
            _armed = !_blocked;
            return false;
        }
        bool fire = _armed;
        _armed = false;
        if (current == ModifierKeys.None) _blocked = false;
        return fire;
    }

    /// <summary>Một phím thường hoặc nút chuột được nhấn trong lúc đang giữ <paramref name="held"/>.</summary>
    public void Interrupt(ModifierKeys held)
    {
        _armed = false;
        _blocked = held != ModifierKeys.None;
    }

    public void Reset() => _armed = _blocked = false;
}
