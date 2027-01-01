using System.Diagnostics;
using System.Text.Json;

namespace KVietKey.Core;

/// <summary>Phân bố thời gian theo các ngăn cố định (ms). Chỉ giữ số đếm, không giữ từng lần đo.</summary>
public sealed class LatencyHistogram
{
    private static readonly double[] Bounds = [0.1, 0.25, 0.5, 1, 2, 4, 8, 16, 32, 64, 128, 256];

    public int[] Counts { get; set; } = new int[Bounds.Length + 1];
    public double MaxMs { get; set; }

    public int Total() => Counts.Sum();

    internal void Add(double ms)
    {
        int i = Array.FindIndex(Bounds, b => ms <= b);
        Counts[i < 0 ? Bounds.Length : i]++;
        MaxMs = Math.Max(MaxMs, ms);
    }

    /// <summary>Cận trên của ngăn chứa phân vị <paramref name="p"/> (0…1); không vượt quá giá trị lớn nhất đã đo.</summary>
    public double Percentile(double p)
    {
        int total = Total();
        if (total == 0) return 0;
        int rank = Math.Max(1, (int)Math.Ceiling(total * p)), seen = 0;
        for (int i = 0; i < Counts.Length; i++)
        {
            seen += Counts[i];
            if (seen >= rank) return i < Bounds.Length ? Math.Min(Bounds[i], MaxMs) : MaxMs;
        }
        return MaxMs;
    }

    internal LatencyHistogram Copy() => new() { Counts = (int[])Counts.Clone(), MaxMs = MaxMs };
    internal bool IsValid => Counts is not null && Counts.Length == Bounds.Length + 1;
}

/// <summary>
/// Số liệu chẩn đoán lớp bắt/gửi phím. CHỈ có số đếm, thời gian và tên file exe của ứng dụng bị chậm — không bao giờ có phím
/// hay nội dung đã gõ. Lưu trên máy, không gửi đi đâu. Dùng được từ mọi luồng.
/// </summary>
public sealed class InputStats
{
    public const string FileName = "stats.json";
    public const double SlowMs = 20;

    public sealed class Data
    {
        public DateTimeOffset Since { get; set; } = DateTimeOffset.Now;
        public int Keys { get; set; }
        /// <summary>Thời gian bộ gõ xử lý một phím.</summary>
        public LatencyHistogram Handling { get; set; } = new();
        /// <summary>Thời gian phím nằm chờ trước khi bộ gõ nhận được (độ phân giải của Windows khoảng 10–16 ms).</summary>
        public LatencyHistogram Waiting { get; set; } = new();
        public Dictionary<string, int> SlowByApp { get; set; } = [];
        public Dictionary<string, int> MidWordResets { get; set; } = [];
        /// <summary>Số lần Windows đã âm thầm gỡ hook và bộ gõ phải cài lại.</summary>
        public int HookLosses { get; set; }

        internal Data Copy() => new()
        {
            Since = Since, Keys = Keys, Handling = Handling.Copy(), Waiting = Waiting.Copy(),
            SlowByApp = new(SlowByApp), MidWordResets = new(MidWordResets), HookLosses = HookLosses,
        };
    }

    private readonly object _gate = new();
    private readonly string? _path;
    private Data _data;
    private bool _dirty;

    /// <summary><paramref name="path"/> null: chỉ giữ trong bộ nhớ.</summary>
    public InputStats(string? path = null)
    {
        _path = path;
        _data = Load(path) ?? new Data();
    }

    private static Data? Load(string? path)
    {
        if (path is null || !File.Exists(path)) return null;
        try
        {
            var d = JsonSerializer.Deserialize<Data>(File.ReadAllText(path));
            return d is { Handling.IsValid: true, Waiting.IsValid: true, SlowByApp: not null, MidWordResets: not null } ? d : null;
        }
        catch (Exception e) when (e is IOException or JsonException or UnauthorizedAccessException)
        {
            return null;
        }
    }

    public Data Snapshot() { lock (_gate) return _data.Copy(); }

    private void Update(Action<Data> change)
    {
        lock (_gate)
        {
            change(_data);
            _dirty = true;
        }
    }

    private static void Count(Dictionary<string, int> d, string key) => d[key] = d.GetValueOrDefault(key) + 1;

    public void Key(double handlingMs, double? waitingMs, string? app) => Update(d =>
    {
        d.Keys++;
        d.Handling.Add(handlingMs);
        if (waitingMs is { } w) d.Waiting.Add(w);
        if (handlingMs > SlowMs) Count(d.SlowByApp, app ?? "?");
    });

    public void MidWordReset(string cause) => Update(d => Count(d.MidWordResets, cause));
    public void HookLost() => Update(d => d.HookLosses++);

    public void Clear()
    {
        lock (_gate) { _data = new Data(); _dirty = true; }
        Save();
    }

    /// <summary>Ghi ra đĩa nếu có thay đổi. Không gọi từ luồng hook.</summary>
    public void Save()
    {
        Data copy;
        lock (_gate)
        {
            if (!_dirty || _path is null) return;
            _dirty = false;
            copy = _data.Copy();
        }
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(_path)!);
            File.WriteAllText(_path, JsonSerializer.Serialize(copy));
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            Debug.WriteLine($"[InputStats] {e.Message}");
        }
    }

    /// <summary>Báo cáo dạng chữ để gửi kèm khi báo lỗi.</summary>
    public string Report(string version, IEnumerable<string> environment)
    {
        var d = Snapshot();
        static string F(double v) => v.ToString("F2", System.Globalization.CultureInfo.InvariantCulture);
        static string Line(LatencyHistogram h) => $"p50 <= {F(h.Percentile(0.5))} ms, p99 <= {F(h.Percentile(0.99))} ms, max {F(h.MaxMs)} ms ({h.Total()})";
        static string List(Dictionary<string, int> x) => x.Count == 0 ? "0" : string.Join(", ", x.OrderByDescending(e => e.Value).Select(e => $"{e.Key}={e.Value}"));
        return string.Join("\n", new[]
        {
            $"KVietKey {version} · {Environment.OSVersion}",
            $"since: {d.Since:O}", $"keys: {d.Keys}", $"handling: {Line(d.Handling)}", $"waiting: {Line(d.Waiting)}",
            $"slow (> {SlowMs} ms) by app: {List(d.SlowByApp)}", $"mid-word resets: {List(d.MidWordResets)}", $"hook losses: {d.HookLosses}",
        }.Concat(environment));
    }
}
