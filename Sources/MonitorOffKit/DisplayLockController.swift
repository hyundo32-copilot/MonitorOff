import Foundation

/// 화면이 꺼질 때 사용자 세션을 잠그는 순수 상태 기계.
/// 실제 잠금은 `ScreenLocking` 으로 주입한다. 실패는 조용히 `logger` 로만 남긴다.
public final class DisplayLockController {
    private let locker: ScreenLocking
    private let logger: (String) -> Void
    public private(set) var enabled: Bool

    public init(locker: ScreenLocking, enabled: Bool = false, logger: @escaping (String) -> Void = { _ in }) {
        self.locker = locker
        self.enabled = enabled
        self.logger = logger
    }

    public func onDisplaySleep() {
        guard enabled else { return }
        do {
            try locker.lock()
        } catch {
            logger("MonitorOff lock failed: \(error)")
        }
    }

    public func setEnabled(_ value: Bool) {
        enabled = value
    }
}
