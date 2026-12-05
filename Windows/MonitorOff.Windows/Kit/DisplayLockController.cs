namespace MonitorOff.Kit;

/// <summary>
/// Sources/MonitorOffKit/DisplayLockController.swift 의 포트.
/// 화면이 꺼질 때 사용자 세션을 잠그는 순수 상태 기계.
/// 실제 잠금은 <paramref name="locker"/> 로 주입한다. 실패는 조용히 <paramref name="log"/> 로만 남긴다.
/// </summary>
public sealed class DisplayLockController
{
    private readonly IScreenLocker _locker;
    private readonly Action<string> _log;

    public DisplayLockController(IScreenLocker locker, bool enabled = false, Action<string>? log = null)
    {
        _locker = locker;
        Enabled = enabled;
        _log = log ?? (_ => { });
    }

    public bool Enabled { get; private set; }

    public void OnDisplaySleep()
    {
        if (!Enabled)
        {
            return;
        }

        try
        {
            _locker.Lock();
        }
        catch (Exception ex)
        {
            _log($"MonitorOff lock failed: {ex.Message}");
        }
    }

    public void SetEnabled(bool value) => Enabled = value;
}