using System.Collections.Concurrent;
using System.Diagnostics;

namespace KVietKey.Core;

/// <summary>Chạy lần lượt các việc chậm (ghi file, âm thanh) trên một luồng nền, để luồng hook không phải chờ.</summary>
public sealed class SerialWorker : IDisposable
{
    private readonly BlockingCollection<Action> _queue = [];
    private readonly Thread _thread;

    public SerialWorker()
    {
        _thread = new Thread(Run) { Name = "KVietKey.Worker", IsBackground = true };
        _thread.Start();
    }

    public void Post(Action work)
    {
        try { _queue.Add(work); }
        catch (InvalidOperationException) { work(); } // đang thoát: làm nốt tại chỗ
    }

    private void Run()
    {
        foreach (var work in _queue.GetConsumingEnumerable())
        {
            try { work(); }
            catch (Exception e) { Debug.WriteLine($"[Worker] {e}"); }
        }
    }

    /// <summary>Làm nốt các việc còn lại (chờ tối đa 2 giây).</summary>
    public void Dispose()
    {
        if (_queue.IsAddingCompleted) return;
        _queue.CompleteAdding();
        if (Thread.CurrentThread != _thread) _thread.Join(TimeSpan.FromSeconds(2));
    }
}
