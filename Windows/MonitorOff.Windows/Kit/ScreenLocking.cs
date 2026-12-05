using System.Runtime.InteropServices;

namespace MonitorOff.Kit;

/// <summary>
/// Sources/MonitorOffKit/ScreenLocking.swift 의 포트.
/// 테스트에서 가짜 구현을 주입하기 위한 경계.
/// </summary>
public interface IScreenLocker
{
    /// <summary>사용자 세션을 잠근다. 실패하면 예외를 던진다.</summary>
    void Lock();
}

/// <summary>
/// user32 의 LockWorkStation() 으로 사용자 세션을 잠근다.
/// 시스템 수면과 달리 프로세스는 계속 실행된다. LockWorkStation 은 종료 권한이
/// 필요 없어 일반 사용자 세션에서 동작한다(macOS 의 SACLockScreenImmediate 대응).
/// </summary>
public sealed class Win32ScreenLocker : IScreenLocker
{
    public void Lock()
    {
        if (!LockWorkStation())
        {
            throw new InvalidOperationException(
                $"LockWorkStation failed (Win32 error {Marshal.GetLastWin32Error()}).");
        }
    }

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool LockWorkStation();
}