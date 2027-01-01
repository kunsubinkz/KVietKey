using System.Text.Json;
using System.Text.Json.Nodes;
using KVietKey.Engine;

namespace KVietKey.Core;

/// <summary>Sao lưu cài đặt, gõ tắt và quy tắc ứng dụng vào một file JSON, dùng chung được với bản macOS (<c>Backup.swift</c>).</summary>
public static class Backup
{
    public const string Platform = "windows";

    /// <summary>Gắn với máy này, không bao giờ lấy từ file.</summary>
    private static readonly string[] MachineKeys = ["launchAtLogin", "onboardingDone"];

    /// <summary>Khác nhau giữa các hệ điều hành: bỏ qua khi file đến từ hệ khác.</summary>
    private static readonly string[] PlatformKeys = ["hotkey", "restoreHotkey", "toolsHotkey", "appRules", "lastAppState", "electronDelayMicros", "settingsVersion"];

    private static readonly JsonSerializerOptions Options = new()
    {
        WriteIndented = true,
        Encoder = System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping,
    };

    public static string Export(Settings settings, MacroTable macros)
    {
        var s = JsonNode.Parse(settings.ToJson())!.AsObject();
        foreach (var k in MachineKeys) s.Remove(k);
        var m = new JsonObject();
        foreach (var (k, v) in macros.Entries.OrderBy(e => e.Key, StringComparer.Ordinal)) m[k] = v;
        return new JsonObject { ["app"] = "KVietKey", ["format"] = 1, ["platform"] = Platform, ["settings"] = s, ["macros"] = m }.ToJsonString(Options);
    }

    /// <summary>
    /// Ghép nội dung file vào cài đặt hiện tại: khóa không có trong file giữ nguyên, gõ tắt trùng thì lấy theo file.
    /// null nếu không phải file sao lưu của KVietKey.
    /// </summary>
    public static (Settings Settings, MacroTable Macros)? Restore(string json, Settings settings, MacroTable macros)
    {
        try
        {
            if (JsonNode.Parse(json) is not JsonObject root || (string?)root["app"] != "KVietKey" || root["settings"] is not JsonObject incoming) return null;
            var skipped = new HashSet<string>(MachineKeys);
            if ((string?)root["platform"] != Platform) skipped.UnionWith(PlatformKeys);
            var merged = JsonNode.Parse(settings.ToJson())!.AsObject();
            foreach (var (k, v) in incoming)
                if (!skipped.Contains(k)) merged[k] = v?.DeepClone();
            var table = macros.Clone();
            if (root["macros"] is JsonObject entries)
                foreach (var (k, v) in entries)
                    if (v is JsonValue value && value.TryGetValue(out string? text)) table.Entries[k] = text;
            return (Settings.FromJson(merged.ToJsonString()), table);
        }
        catch (Exception e) when (e is JsonException or InvalidOperationException or FormatException)
        {
            return null;
        }
    }
}
