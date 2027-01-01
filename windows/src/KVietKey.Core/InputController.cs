using System.Diagnostics;
using KVietKey.Engine;

namespace KVietKey.Core;

/// <summary>
/// Điều phối: nhận sự kiện bàn phím từ lớp nền tảng → gọi engine → gửi kết quả; quản lý trạng thái Việt/Anh.
/// Mọi phương thức công khai an toàn khi gọi từ nhiều luồng (luồng hook, luồng giao diện, luồng sự kiện foreground).
/// </summary>
/// <remarks>
/// Luồng hook giữ chân bàn phím của cả máy trong lúc xử lý một phím, và Windows gỡ hook nếu quá hạn. Vì vậy:
/// trong <c>_gate</c> chỉ tính toán, không bao giờ ghi file, gửi phím, hỏi Windows/ứng dụng khác hay gọi sự kiện;
/// còn trên luồng hook thì việc lưu cài đặt và phát âm thanh được đẩy qua <c>background</c>.
/// </remarks>
public sealed class InputController
{
    private readonly object _gate = new();
    private readonly Preferences _prefs;
    private readonly IInputSender _sender;
    private readonly IForegroundMonitor _monitor;
    private readonly ISystemServices _system;
    private readonly Action<Action> _background;
    private readonly Engine.Engine _engine = new() { ExpandsTemplates = true };

    private string? _app;
    private bool _vietnamese;
    private bool _secureInput;
    private bool _fullscreenSuspended;
    private readonly ModifierHotkey _modifierHotkey = new();
    private ModifierKeys _heldModifiers;
    /// <summary>Lần gần nhất người dùng làm thao tác có thể dẫn tới đổi ô nhập (click, phím tắt, Enter).</summary>
    private long _lastSwitchAction;
    /// <summary>Lúc bắt đầu từ đang gõ.</summary>
    private long _wordStart;
    /// <summary>Vừa bấm phím tắt đưa con trỏ vào thanh địa chỉ: coi là thanh địa chỉ tới lúc này, vì dò ô focus mất vài chục ms.</summary>
    private long _addressBarGuessUntil;

    private static readonly long SwitchWindow = Stopwatch.Frequency;            // 1 giây
    private static readonly long GuessWindow = Stopwatch.Frequency * 2 / 5;     // 0,4 giây
    private const int DefaultSlowDelayMicros = 1500;

    /// <summary>Chỉ dùng khi chẩn đoán (<c>--trace-file</c>): ghi vết từng sự kiện.</summary>
    public static Action<string>? Trace { get; set; }

    /// <summary>Đang ghi phím tắt mới trong Cài đặt: bỏ qua mọi phím tắt và không biến đổi phím.</summary>
    public volatile bool HotkeysSuspended;

    /// <summary>Thay đổi trạng thái (Việt/Anh, tạm dừng…). Có thể được gọi từ luồng bất kỳ, kể cả luồng hook: không được chặn.</summary>
    public event Action? StateChanged;

    /// <summary>Vừa chuyển Việt/Anh bằng phím tắt. Gọi trên luồng hook: không được chặn.</summary>
    public event Action<bool>? HotkeyToggled;

    /// <summary>Đọc clipboard cho gõ tắt có <c>{clipboard}</c>. Phải tự giới hạn thời gian chờ.</summary>
    public Func<string> ReadClipboard { get; set; } = () => "";

    public InputStats Stats { get; }

    /// <param name="background">Chạy việc chậm theo đúng thứ tự ở luồng khác; null thì chạy ngay tại chỗ (kiểm thử).</param>
    public InputController(Preferences prefs, IInputSender sender, IForegroundMonitor monitor, ISystemServices system,
        Action<Action>? background = null, InputStats? stats = null)
    {
        _prefs = prefs;
        _sender = sender;
        _monitor = monitor;
        _system = system;
        _background = background ?? (work => work());
        Stats = stats ?? new InputStats();
        _vietnamese = prefs.Current.IsVietnamese;
        prefs.SettingsChanged += SettingsChanged;
        prefs.MacrosChanged += () => { var m = _prefs.Macros; lock (_gate) _engine.Macros = m; };
        monitor.Changed += AppChanged;
        _engine.Macros = prefs.Macros;
        _engine.KeepWords = prefs.Current.KeepWords.ToHashSet();
        AppChanged();
    }

    // Trạng thái

    public Preferences Prefs => _prefs;

    public bool Vietnamese { get { lock (_gate) return _vietnamese; } }
    public bool SecureInput { get { lock (_gate) return _secureInput; } }
    public bool FullscreenSuspended { get { lock (_gate) return _fullscreenSuspended; } }
    public bool ForegroundElevated => _monitor.IsForegroundElevated;
    public string? ForegroundApp => _monitor.ProcessName;

    /// <summary>Đang thực sự biến đổi phím (bật tiếng Việt, không bị tạm dừng).</summary>
    public bool IsActive { get { lock (_gate) return IsActiveLocked(); } }

    private AppRule? CurrentRuleLocked() =>
        _app is { } name && _prefs.Current.AppRules.TryGetValue(name, out var rule) ? rule : null;

    private bool IsActiveLocked() =>
        _vietnamese && !_secureInput && !_fullscreenSuspended && CurrentRuleLocked()?.Mode != AppMode.Off;

    public void Stop()
    {
        lock (_gate) _engine.Reset();
    }

    /// <summary>Có hiệu lực ngay cho phím kế tiếp; việc lưu và âm thanh chạy nền.</summary>
    public void SetVietnamese(bool on, bool userInitiated = true)
    {
        string? app;
        lock (_gate)
        {
            if (userInitiated && CurrentRuleLocked()?.Mode == AppMode.Off) return;
            if (_vietnamese == on) return;
            _vietnamese = on;
            _engine.Reset();
            app = _app;
        }
        _background(() =>
        {
            _prefs.Update(s =>
            {
                s.IsVietnamese = on;
                if (userInitiated && s.RememberAppState && app is not null) s.LastAppState[app] = on;
            });
            if (userInitiated && _prefs.Current.SoundOnToggle) _system.PlayToggleSound(on);
        });
        StateChanged?.Invoke();
    }

    public void Toggle() => SetVietnamese(!Vietnamese);

    private void ToggleByHotkey()
    {
        bool before = Vietnamese;
        Toggle();
        bool now = Vietnamese;
        if (now != before) HotkeyToggled?.Invoke(now);
    }

    private void ResetWordLocked(string cause)
    {
        if (_engine.HasPendingWord) Stats.MidWordReset(cause);
        _engine.Reset();
    }

    /// <summary>Áp cấu hình gõ cho ứng dụng hiện tại. Trả về true nếu có thay đổi (từ đang gõ dở không còn dùng được).</summary>
    private bool ApplyConfigLocked()
    {
        var config = _prefs.Current.ToEngineConfig(CurrentRuleLocked()?.Charset);
        if (config == _engine.Config) return false;
        _engine.Config = config;
        return true;
    }

    private void SettingsChanged(Settings old, Settings updated)
    {
        lock (_gate)
        {
            if (!old.KeepWords.SequenceEqual(updated.KeepWords)) _engine.KeepWords = updated.KeepWords.ToHashSet();
            // Nhiều cài đặt không liên quan tới cách gõ (trạng thái theo app, âm thanh…): không được làm mất từ đang gõ.
            if (ApplyConfigLocked()) ResetWordLocked("settings");
        }
        if (old.DisableInFullscreen != updated.DisableInFullscreen || !RulesEqual(old.AppRules, updated.AppRules)) AppChanged();
        else StateChanged?.Invoke();
    }

    private static bool RulesEqual(Dictionary<string, AppRule> a, Dictionary<string, AppRule> b) =>
        a.Count == b.Count && a.All(e => b.TryGetValue(e.Key, out var v) && v == e.Value);

    private void AppChanged()
    {
        // Hỏi Windows trước khi vào khóa: câu hỏi toàn màn hình phải chờ tiến trình khác trả lời.
        var s = _prefs.Current;
        var app = _monitor.ProcessName;
        bool fullscreen = s.DisableInFullscreen && _monitor.IsFullscreen();
        lock (_gate)
        {
            // Thông báo đổi ứng dụng tới trễ, có khi người dùng đã gõ vài chữ vào ứng dụng mới. Nếu từ đang gõ bắt đầu ngay sau
            // một thao tác chuyển (Alt+Tab, click, Enter) thì nó thuộc về ứng dụng mới và phải được giữ lại.
            bool keepWord = _engine.HasPendingWord && _wordStart > _lastSwitchAction
                && Stopwatch.GetTimestamp() - _lastSwitchAction < SwitchWindow;
            if (_app != app) _addressBarGuessUntil = 0;
            _app = app;
            if (app is not null)
            {
                switch (s.AppRules.TryGetValue(app, out var rule) ? rule.Mode : AppMode.Auto)
                {
                    case AppMode.Vietnamese: _vietnamese = true; break;
                    case AppMode.English or AppMode.Off: _vietnamese = false; break;
                    default:
                        if (s.RememberAppState)
                            _vietnamese = s.LastAppState.TryGetValue(app, out var last) ? last : !s.NewAppsFollowCurrent || s.IsVietnamese;
                        break;
                }
            }
            _fullscreenSuspended = fullscreen;
            bool configChanged = ApplyConfigLocked();
            if (!keepWord || configChanged || !IsActiveLocked()) ResetWordLocked("appSwitch");
        }
        StateChanged?.Invoke();
    }

    /// <summary>Kiểm tra lại trạng thái toàn màn hình (gọi định kỳ khi bật "tạm dừng khi toàn màn hình").</summary>
    public void RefreshFullscreen()
    {
        bool now = _prefs.Current.DisableInFullscreen && _monitor.IsFullscreen();
        lock (_gate)
        {
            if (now == _fullscreenSuspended) return;
            _fullscreenSuspended = now;
            _engine.Reset();
        }
        StateChanged?.Invoke();
    }

    // Xử lý sự kiện

    /// <summary>Click chuột: con trỏ đã đổi chỗ nên bỏ từ đang gõ.</summary>
    public void OnMouseDown()
    {
        lock (_gate)
        {
            _modifierHotkey.Interrupt(_heldModifiers);
            _lastSwitchAction = Stopwatch.GetTimestamp();
            _addressBarGuessUntil = 0;
            _engine.Reset();
        }
    }

    /// <summary>Hook bị Windows gỡ rồi cài lại: có phím đã tới ứng dụng mà engine không thấy.</summary>
    public void OnHookRestored()
    {
        Stats.HookLost();
        lock (_gate)
        {
            ResetWordLocked("hookLost");
            _modifierHotkey.Reset();
            _heldModifiers = ModifierKeys.None;
        }
    }

    /// <summary>Phím bổ trợ đổi trạng thái: nhận biết phím tắt chỉ gồm phím bổ trợ (vd. Ctrl+Shift bấm rồi nhả).</summary>
    public void OnModifiersChanged(ModifierKeys current)
    {
        bool toggle;
        lock (_gate)
        {
            // Nhả Alt/Win là lúc Alt+Tab, Win+số thật sự chuyển ứng dụng.
            const ModifierKeys switching = ModifierKeys.Alt | ModifierKeys.Win;
            if ((_heldModifiers & switching) != 0 && (current & switching) == 0) _lastSwitchAction = Stopwatch.GetTimestamp();
            _heldModifiers = current;
            var hotkey = _prefs.Current.Hotkey;
            if (hotkey.KeyCode is not null || hotkey.IsNone || HotkeysSuspended)
            {
                _modifierHotkey.Reset();
                return;
            }
            toggle = _modifierHotkey.ModifiersChanged(current, hotkey.Mods);
        }
        if (toggle) ToggleByHotkey();
    }

    private readonly record struct Outcome(KeyDecision Decision, EngineResult? Result = null, SendOptions? Options = null, bool Toggle = false);

    /// <param name="waitingMs">Phím đã nằm chờ bao lâu trước khi tới đây (chỉ để thống kê).</param>
    public KeyDecision OnKeyDown(in KeyInput key, double? waitingMs = null)
    {
        long start = Stopwatch.GetTimestamp();
        Outcome outcome;
        bool notify = false;
        bool secure = _monitor.IsSecureInput, addressBar = _monitor.IsAddressBar;
        string? app;
        lock (_gate)
        {
            app = _app;
            if (secure != _secureInput)
            {
                _secureInput = secure;
                _engine.Reset();
                notify = true;
            }
            outcome = HandleKeyLocked(key, addressBar);
        }
        // Từ đây không còn giữ khóa. Chỉ luồng hook gọi hàm này nên thứ tự gửi vẫn đúng.
        var decision = outcome.Decision;
        if (outcome.Result is { } result) decision = Emit(result, outcome.Options!, key);
        if (outcome.Toggle) ToggleByHotkey();
        if (notify) StateChanged?.Invoke();
        Stats.Key(Stopwatch.GetElapsedTime(start).TotalMilliseconds, waitingMs, app);
        return decision;
    }

    private Outcome HandleKeyLocked(in KeyInput key, bool addressBar)
    {
        _modifierHotkey.Interrupt(key.Modifiers);
        if (HotkeysSuspended) return new(KeyDecision.Pass);
        var settings = _prefs.Current;
        if (settings.Hotkey.Matches(key)) return new(KeyDecision.Swallow, Toggle: true);
        bool active = IsActiveLocked();
        // Không có từ nào để đổi thì phím tắt vẫn tới ứng dụng như bình thường.
        if (active && settings.RestoreHotkey.Matches(key) && _engine.ToggleLastWord() is { } change)
            return new(KeyDecision.Swallow, change, SendOptionsLocked(addressBar));

        bool shortcut = (key.Modifiers & ~ModifierKeys.Shift) != 0;
        bool breaker = VirtualKeys.WordBreakers.Contains(key.VirtualKey);
        if (shortcut || breaker || key.VirtualKey == VirtualKeys.Escape)
        {
            _lastSwitchAction = Stopwatch.GetTimestamp();
            _addressBarGuessUntil = OpensAddressBar(key) ? _lastSwitchAction + GuessWindow : 0;
        }
        if (!active)
        {
            Trace?.Invoke($"down vk={key.VirtualKey} bỏ qua (không hoạt động)");
            return new(KeyDecision.Pass);
        }
        if (shortcut || VirtualKeys.Navigation.Contains(key.VirtualKey))
        {
            _engine.Reset();
            return new(KeyDecision.Pass);
        }
        if (key.VirtualKey == VirtualKeys.Back)
        {
            _engine.Backspace();
            return new(KeyDecision.Pass);
        }
        if (breaker)
            return new(KeyDecision.Pass, _engine.ProcessBreak(key.VirtualKey == VirtualKeys.Tab ? '\t' : '\n'), SendOptionsLocked(addressBar));
        if (key.Character is not { } ch)
        {
            if (!VirtualKeys.IsModifier(key.VirtualKey)) _engine.Reset();
            Trace?.Invoke($"down vk={key.VirtualKey} không có ký tự → reset");
            return new(KeyDecision.Pass);
        }
        if (!_engine.HasPendingWord) _wordStart = Stopwatch.GetTimestamp();
        var result = _engine.Process(ch);
        Trace?.Invoke($"down vk={key.VirtualKey} ch={ch} → xoá={result.Backspaces} gửi={result.Text} choQua={result.Passthrough} từ={_engine.CurrentWord} app={_app ?? "?"}");
        return new(KeyDecision.Pass, result, SendOptionsLocked(addressBar));
    }

    /// <summary>Ctrl+L, Ctrl+T, Ctrl+N, Ctrl+K, Alt+D: đưa con trỏ vào thanh địa chỉ của trình duyệt.</summary>
    private bool OpensAddressBar(in KeyInput key) =>
        _app is not null && AppCompat.Browsers.Contains(_app)
        && ((key.Modifiers == ModifierKeys.Ctrl && key.VirtualKey is 'L' or 'T' or 'N' or 'K') || (key.Modifiers == ModifierKeys.Alt && key.VirtualKey == 'D'));

    private KeyDecision Emit(EngineResult result, SendOptions options, in KeyInput key)
    {
        if (result.IsEmpty) return result.Passthrough ? KeyDecision.Pass : KeyDecision.Swallow;
        if (result.Template is { } template)
        {
            Type(template, result.Backspaces, options, key);
            return KeyDecision.Swallow;
        }
        _sender.Send(result.Backspaces, result.Text, options);
        if (_prefs.Current.DebugLog)
        {
            // Chỉ ghi số liệu, không bao giờ ghi nội dung gõ.
            System.Diagnostics.Trace.WriteLine($"[KVietKey] emit backspaces={result.Backspaces} chars={result.Text.Length} passthrough={result.Passthrough}");
        }
        if (result.Passthrough) _sender.Repost(key);
        return KeyDecision.Swallow;
    }

    /// <summary>Gõ nội dung gõ tắt có biến, nhiều dòng hoặc vị trí con trỏ.</summary>
    private void Type(string template, int backspaces, SendOptions options, in KeyInput key)
    {
        Charset charset;
        lock (_gate) charset = _engine.Config.Charset;
        var output = MacroTemplate.Resolve(template, DateTime.Now, ReadClipboard);
        var lines = output.Text.Split('\n');
        for (int i = 0; i < lines.Length; i++)
        {
            // Shift+Enter: xuống dòng mà không gửi tin trong các ứng dụng chat.
            if (i > 0) _sender.Press(VirtualKeys.Return, ModifierKeys.Shift, 1);
            _sender.Send(i == 0 ? backspaces : 0, charset.Encode(lines[i]), options);
        }
        if (output.AfterCursor is { } after)
        {
            // Con trỏ đã nằm giữa nội dung nên phím kích hoạt (dấu cách, Enter) không còn chỗ hợp lý để gõ ra.
            _sender.Press(VirtualKeys.Left, ModifierKeys.None, new System.Globalization.StringInfo(charset.Encode(after)).LengthInTextElements);
        }
        else
        {
            _sender.Repost(key);
        }
    }

    private SendOptions SendOptionsLocked(bool addressBar)
    {
        if (_app is not { } app) return SendOptions.Default;
        var s = _prefs.Current;
        var rule = CurrentRuleLocked();
        bool electron = AppCompat.Electron.Contains(app);
        int delay = rule?.Sending switch
        {
            SendingMode.Fast => 0,
            SendingMode.Slow => rule.DelayMicros ?? (s.ElectronDelayMicros > 0 ? s.ElectronDelayMicros : DefaultSlowDelayMicros),
            _ => electron ? rule?.DelayMicros ?? s.ElectronDelayMicros : 0,
        };
        bool dismiss = s.BrowserAutocompleteFix && AppCompat.Browsers.Contains(app)
            && (addressBar || Stopwatch.GetTimestamp() < _addressBarGuessUntil);
        return delay == 0 && !dismiss ? SendOptions.Default : new SendOptions { DismissSuggestion = dismiss, DelayMicros = delay };
    }
}
