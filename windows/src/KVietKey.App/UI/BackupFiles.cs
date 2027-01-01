using Avalonia.Controls;
using Avalonia.Platform.Storage;
using KVietKey.Core;

namespace KVietKey.App.UI;

/// <summary>Hộp thoại sao lưu và khôi phục cài đặt.</summary>
internal static class BackupFiles
{
    private static readonly FilePickerFileType Json = new("JSON") { Patterns = ["*.json"] };

    private static void Tell(string title, string message) => new InfoDialog(title, message).Show();

    public static async Task SaveAsync(AppServices s, Control anchor)
    {
        if (TopLevel.GetTopLevel(anchor) is not { } top) return;
        var file = await top.StorageProvider.SaveFilePickerAsync(new FilePickerSaveOptions
        {
            SuggestedFileName = "kvietkey-backup.json", DefaultExtension = "json", FileTypeChoices = [Json],
        });
        if (file is null) return;
        try
        {
            await using var stream = await file.OpenWriteAsync();
            stream.SetLength(0);
            await using var writer = new StreamWriter(stream, new System.Text.UTF8Encoding(false));
            await writer.WriteAsync(Backup.Export(s.Prefs.Current, s.Prefs.Macros));
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            Tell(Loc.Tr("Không lưu được file sao lưu", "Could not save the backup"), e.Message);
        }
    }

    /// <summary>File được chọn thay cài đặt hiện tại; gõ tắt được gộp, mục trùng lấy theo file.</summary>
    public static async Task RestoreAsync(AppServices s, Control anchor)
    {
        if (TopLevel.GetTopLevel(anchor) is not Window owner) return;
        var files = await owner.StorageProvider.OpenFilePickerAsync(new FilePickerOpenOptions { AllowMultiple = false, FileTypeFilter = [Json] });
        if (files.Count == 0) return;
        string json;
        try
        {
            await using var stream = await files[0].OpenReadAsync();
            using var reader = new StreamReader(stream);
            json = await reader.ReadToEndAsync();
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            Tell(Loc.Tr("Không đọc được file", "Could not read the file"), e.Message);
            return;
        }
        if (Backup.Restore(json, s.Prefs.Current, s.Prefs.Macros) is not { } result)
        {
            Tell(Loc.Tr("Không đọc được file", "Could not read the file"),
                Loc.Tr("Đây không phải file sao lưu của KVietKey.", "This is not a KVietKey backup."));
            return;
        }
        bool ok = await new ConfirmDialog(Loc.Tr($"Khôi phục từ “{files[0].Name}”?", $"Restore from “{files[0].Name}”?"),
            Loc.Tr("Cài đặt hiện tại sẽ được thay bằng cài đặt trong file. Gõ tắt được gộp, mục trùng lấy theo file.",
                "Current settings will be replaced by those in the file. Macros are merged, duplicates use the file."),
            Loc.Tr("Khôi phục", "Restore")).ShowDialog<bool>(owner);
        if (!ok) return;
        s.Prefs.Replace(result.Settings);
        s.Prefs.SetMacros(result.Macros);
    }
}
