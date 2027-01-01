using System.Text;
using KVietKey.Core;
using KVietKey.Engine;
using KVietKey.Platform.Fake;

namespace KVietKey.Core.Tests;

/// <summary>Luồng hook giữ bàn phím của cả máy: không tình huống nào được bắt nó chờ.</summary>
public class HookNeverBlocksTests
{
    private static string Dir() => Path.Combine(Path.GetTempPath(), "kvk-" + Guid.NewGuid());

    [Fact]
    public async Task SlowFullscreenQueryDoesNotHoldUpTyping()
    {
        using var rig = new Rig(s => s.DisableInFullscreen = true);
        using var asked = new ManualResetEventSlim();
        using var answer = new ManualResetEventSlim();
        rig.Foreground.OnFullscreenQuery = () => { asked.Set(); answer.Wait(5000); };
        var refresh = Task.Run(rig.Controller.RefreshFullscreen);
        Assert.True(asked.Wait(5000));
        var typing = Task.Run(() => rig.Type("vieetj "));
        bool finished = await Task.WhenAny(typing, Task.Delay(1000)) == typing;
        answer.Set();
        await refresh.WaitAsync(TimeSpan.FromSeconds(5));
        Assert.True(finished, "gõ phím bị chờ câu hỏi toàn màn hình");
        Assert.Equal("việt ", rig.Screen.Text);
    }

    [Fact]
    public void ToggleTakesEffectBeforeItIsSaved()
    {
        var dir = Dir();
        try
        {
            var prefs = new Preferences(dir);
            var screen = new FakeInputSender();
            var system = new FakeSystemServices();
            var pending = new Queue<Action>();
            var controller = new InputController(prefs, screen, new FakeForegroundMonitor(), system, pending.Enqueue);
            prefs.Update(s => s.SoundOnToggle = true);
            controller.Toggle();
            new VirtualKeyboard(controller, screen).Type("as");
            Assert.Equal("as", screen.Text);
            Assert.True(prefs.Current.IsVietnamese);   // chưa ghi file, chưa phát âm thanh trên luồng hook
            Assert.Empty(system.Sounds);
            while (pending.TryDequeue(out var work)) work();
            Assert.False(prefs.Current.IsVietnamese);
            Assert.Equal([false], system.Sounds);
        }
        finally { if (Directory.Exists(dir)) Directory.Delete(dir, true); }
    }

    [Fact]
    public void SerialWorkerKeepsOrderSurvivesErrorsAndFinishesOnDispose()
    {
        var seen = new List<int>();
        var worker = new SerialWorker();
        for (int i = 0; i < 50; i++)
        {
            int n = i;
            worker.Post(() => { if (n == 10) throw new InvalidOperationException(); seen.Add(n); });
        }
        worker.Dispose();
        Assert.Equal(Enumerable.Range(0, 50).Where(n => n != 10), seen);
        worker.Post(() => seen.Add(99));
        Assert.Equal(99, seen[^1]);
    }

    [Fact]
    public async Task KeysAreFastEvenWhileStateKeepsChanging()
    {
        using var rig = new Rig();
        using var cts = new CancellationTokenSource();
        var noise = Task.Run(() =>
        {
            while (!cts.IsCancellationRequested)
            {
                rig.Prefs.Update(s => s.SoundOnToggle = !s.SoundOnToggle);
                rig.Controller.RefreshFullscreen();
            }
        });
        for (int i = 0; i < 400; i++) rig.Type("tieengs ");
        await cts.CancelAsync();
        await noise.WaitAsync(TimeSpan.FromSeconds(5));
        Assert.Equal(string.Concat(Enumerable.Repeat("tiếng ", 400)), rig.Screen.Text);
        var d = rig.Controller.Stats.Snapshot();
        Assert.Equal(3200, d.Keys);
        Assert.True(d.Handling.Percentile(0.99) <= 4, $"p99 {d.Handling.Percentile(0.99)} ms");
    }
}

public class FeatureTests
{
    private const ModifierKeys CtrlAlt = ModifierKeys.Ctrl | ModifierKeys.Alt;

    [Fact]
    public void LateAppSwitchNotificationKeepsTheNewWord()
    {
        using var rig = new Rig();
        rig.Controller.OnMouseDown();
        rig.Type("vie");
        rig.Foreground.SetForeground("word.exe");
        Assert.Equal("việt", rig.Type("etj"));

        using var other = new Rig();
        other.Type("vie");
        other.Foreground.SetForeground("word.exe"); // ứng dụng khác tự giành focus: bỏ từ cũ
        other.Screen.Clear();
        Assert.Equal("ẹt", other.Type("etj"));
        Assert.Equal(1, other.Controller.Stats.Snapshot().MidWordResets["appSwitch"]);
    }

    [Fact]
    public void UnrelatedSettingsDoNotInterruptTheWord()
    {
        using var rig = new Rig();
        rig.Type("tie");
        rig.Prefs.Update(s => s.SoundOnToggle = true);
        Assert.Equal("tiếng", rig.Type("engs"));
    }

    [Fact]
    public void RestoreHotkeySwitchesTheLastWord()
    {
        using var rig = new Rig();
        rig.Type("car ");
        Assert.Equal(KeyDecision.Swallow, rig.Keyboard.Press('Z', CtrlAlt));
        Assert.Equal("car ", rig.Screen.Text);
        rig.Keyboard.Press('Z', CtrlAlt);
        Assert.Equal("cả ", rig.Screen.Text);

        rig.Controller.OnMouseDown();
        Assert.Equal(KeyDecision.Pass, rig.Keyboard.Press('Z', CtrlAlt)); // không có từ nào: phím tới ứng dụng
        rig.Prefs.Update(s => s.RestoreHotkey = Hotkey.None);
        Assert.True(rig.Prefs.Current.RestoreHotkey.IsNone);
        Assert.True(Settings.FromJson(rig.Prefs.Current.ToJson()).RestoreHotkey.IsNone);
    }

    [Fact]
    public void KeepWordsApplyImmediately()
    {
        using var rig = new Rig(s => s.KeepWords = ["car"]);
        Assert.Equal("car cá keep ", rig.Type("car cars keep "));
        rig.Prefs.Update(s => s.KeepWords = []);
        rig.Screen.Clear();
        Assert.Equal("cả ", rig.Type("car "));
    }

    [Fact]
    public void AddressBarIsGuessedFromShortcutsOnlyInBrowsers()
    {
        using var rig = new Rig();
        rig.Foreground.SetForeground("chrome.exe");
        rig.Type("as ");
        Assert.False(rig.Screen.LastOptions!.DismissSuggestion);
        rig.Keyboard.Press('L', ModifierKeys.Ctrl);
        rig.Type("as ");
        Assert.True(rig.Screen.LastOptions!.DismissSuggestion);
        rig.Controller.OnMouseDown();
        rig.Type("as ");
        Assert.False(rig.Screen.LastOptions!.DismissSuggestion);

        rig.Foreground.SetForeground("notepad.exe");
        rig.Keyboard.Press('L', ModifierKeys.Ctrl);
        rig.Type("as ");
        Assert.False(rig.Screen.LastOptions!.DismissSuggestion);
    }

    [Fact]
    public void SendingCanBeSetPerApplication()
    {
        static int Delay(string app, AppRule rule)
        {
            using var rig = new Rig(s => s.AppRules[app] = rule);
            rig.Foreground.SetForeground(app);
            rig.Type("as");
            return rig.Screen.LastOptions!.DelayMicros;
        }
        Assert.Equal(0, Delay("code.exe", new AppRule()));
        Assert.Equal(1500, Delay("notepad.exe", new AppRule { Sending = SendingMode.Slow }));
        Assert.Equal(700, Delay("notepad.exe", new AppRule { Sending = SendingMode.Slow, DelayMicros = 700 }));
        Assert.Equal(0, Delay("code.exe", new AppRule { Sending = SendingMode.Fast, DelayMicros = 700 }));
    }

    [Theory]
    [InlineData(false, true)]
    [InlineData(true, false)]
    public void NewAppsStartInVietnameseUnlessToldToFollow(bool follow, bool expected)
    {
        using var rig = new Rig(s => s.NewAppsFollowCurrent = follow);
        rig.Controller.Toggle();
        rig.Foreground.SetForeground("new.exe");
        Assert.Equal(expected, rig.Controller.Vietnamese);
        rig.Foreground.SetForeground("notepad.exe");
        Assert.False(rig.Controller.Vietnamese);
    }

    [Fact]
    public void MacroTemplatesTypeLinesClipboardAndCursor()
    {
        using var rig = new Rig();
        rig.Controller.ReadClipboard = () => "đã copy";
        rig.Prefs.SetMacros(new MacroTable(new Dictionary<string, string>
        {
            ["ky"] = "Trân trọng,\nAn", ["dan"] = "[{clipboard}]", ["the"] = "<b>{con trỏ}</b>", ["vn"] = "Việt Nam",
        }));
        Assert.Equal("Trân trọng,\nAn ", rig.Type("ky "));
        Assert.Contains($"press vk={VirtualKeys.Return} mods=Shift", rig.Screen.Log);
        rig.Screen.Clear();
        Assert.Equal("[đã copy]. Việt Nam ", rig.Type("dan. vn "));
        rig.Screen.Clear();
        rig.Screen.Log.Clear();
        Assert.Equal("<b></b>", rig.Type("the "));
        Assert.Equal(4, rig.Screen.Log.Count(l => l.StartsWith($"press vk={VirtualKeys.Left}")));
    }

    [Fact]
    public void HotkeyToggleIsAnnouncedButMenuToggleIsNot()
    {
        using var rig = new Rig();
        var announced = new List<bool>();
        rig.Controller.HotkeyToggled += announced.Add;
        rig.Controller.OnModifiersChanged(ModifierKeys.Ctrl | ModifierKeys.Shift);
        rig.Controller.OnModifiersChanged(ModifierKeys.Ctrl);
        rig.Controller.Toggle();
        Assert.Equal([false], announced);
    }

    [Fact]
    public void TemplatesAndMacroFilesMatchMacOs()
    {
        var noon = new DateTime(2027, 1, 1, 12, 5, 0);
        Assert.Equal("Ngày 01/01/2027 lúc 12:05", MacroTemplate.Resolve("Ngày {ngày} lúc {GIỜ}", noon, () => "").Text);
        Assert.Equal("Thứ Sáu", MacroTemplate.Resolve("{thứ}", noon, () => "").Text);
        Assert.Equal("{ngày}", MacroTemplate.Resolve("{clipboard}", noon, () => "{ngày}").Text);
        Assert.Equal(new MacroTemplate.Output("{khác} {", null), MacroTemplate.Resolve("{khác} {", noon, () => ""));
        Assert.False(MacroTemplate.IsTemplate("{ x } }{"));

        var table = new MacroTable(new Dictionary<string, string> { ["ky"] = "Trân trọng,\nAn", ["url"] = "https://a.vn:80" });
        Assert.Equal(table, MacroTable.Parse(table.ExportText()));
        var unikey = ";DO NOT DELETE THIS LINE*** version=1 ***\r\nvn:Việt Nam\r\n";
        foreach (var encoding in new Encoding[] { new UTF8Encoding(true), new UTF8Encoding(false), Encoding.Unicode })
        {
            var bytes = encoding.GetPreamble().Concat(encoding.GetBytes(unikey)).ToArray();
            Assert.Equal("Việt Nam", Assert.Single(MacroTable.Parse(new MemoryStream(bytes)).Entries).Value);
        }
    }

    [Fact]
    public void TextToolsMatchMacOs()
    {
        Assert.Equal("Duong pho Ha Noi, nguoi oi! cafe n", TextTools.RemoveDiacritics("Đường phố Hà Nội, người ơi! café ñ"));
        Assert.Equal("日本 が", TextTools.RemoveDiacritics("日本 が"));
        Assert.Equal("ha-noi-mua-thu-2026", TextTools.Slug("  Hà Nội, mùa thu 2026! "));
        Assert.Equal("Nguyễn Văn An, Tp. Hồ Chí Minh", TextTools.TitleCase("nguyễn VĂN an, tp. hồ chí minh"));
        Assert.Equal("Xin chào. Hôm nay 3.5 độ! Vào vnexpress.net\nĐược", TextTools.SentenceCase("XIN CHÀO. hôm nay 3.5 độ! vào vnexpress.net\nđược"));
    }

    [Fact]
    public void BackupRoundTripsAndKeepsPlatformSpecificKeys()
    {
        var s = new Settings { Method = InputMethod.Vni, LaunchAtLogin = true, KeepWords = ["car"], Hotkey = Hotkey.CtrlSpace, ElectronDelayMicros = 900 };
        s.AppRules["a.exe"] = new AppRule { Mode = AppMode.English, Sending = SendingMode.Slow };
        var json = Backup.Export(s, new MacroTable([KeyValuePair.Create("ky", "a\nb")]));
        var same = Backup.Restore(json, new Settings(), new MacroTable([KeyValuePair.Create("vn", "Việt Nam")]))!.Value;
        Assert.Equal(InputMethod.Vni, same.Settings.Method);
        Assert.Equal(Hotkey.CtrlSpace, same.Settings.Hotkey);
        Assert.Equal(s.AppRules["a.exe"], same.Settings.AppRules["a.exe"]);
        Assert.False(same.Settings.LaunchAtLogin);
        Assert.Equal(2, same.Macros.Entries.Count);

        // File do bản macOS xuất: cùng khóa, khác hotkey và khóa ứng dụng.
        var mac = """
            {"app":"KVietKey","format":1,"platform":"macos","macros":{"vn":"Việt Nam"},
             "settings":{"method":"vni","keepWords":["car"],"hotkey":{"modifiers":393216},"electronDelayMicros":1500,
                         "appRules":{"com.apple.Safari":{"mode":"english"}}}}
            """;
        var cross = Backup.Restore(mac, new Settings(), new MacroTable())!.Value;
        Assert.Equal(InputMethod.Vni, cross.Settings.Method);
        Assert.Equal(["car"], cross.Settings.KeepWords);
        Assert.Equal(Hotkey.CtrlShift, cross.Settings.Hotkey);
        Assert.Empty(cross.Settings.AppRules);
        Assert.Equal(0, cross.Settings.ElectronDelayMicros);
        Assert.Null(Backup.Restore("{}", s, new MacroTable()));
        Assert.Null(Backup.Restore("không phải json", s, new MacroTable()));
    }

    [Fact]
    public void OldDefaultElectronDelayIsDroppedButCustomValuesStay()
    {
        Assert.Equal(0, Settings.FromJson("""{"electronDelayMicros":1500}""").ElectronDelayMicros);
        Assert.Equal(2000, Settings.FromJson("""{"electronDelayMicros":2000}""").ElectronDelayMicros);
        Assert.Equal(1500, new Settings { ElectronDelayMicros = 1500 }.Clone().ElectronDelayMicros);
    }

    [Fact]
    public void StatsPersistAndReport()
    {
        var path = Path.Combine(Path.GetTempPath(), "kvk-" + Guid.NewGuid(), InputStats.FileName);
        try
        {
            var stats = new InputStats(path);
            stats.Key(25, 3, "a.exe");
            stats.Save();
            Assert.Equal(1, new InputStats(path).Snapshot().SlowByApp["a.exe"]);
            Assert.Contains("slow (> 20 ms) by app: a.exe=1", stats.Report("1.0.1", ["hook: running"]));
            File.WriteAllText(path, "{\"Handling\":{\"Counts\":[1]}}"); // file hỏng
            Assert.Equal(0, new InputStats(path).Snapshot().Keys);
        }
        finally { Directory.Delete(Path.GetDirectoryName(path)!, true); }
    }
}
