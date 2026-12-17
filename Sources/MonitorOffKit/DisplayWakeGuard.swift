import Foundation

/// 화면이 꺼진 직후 짧은 시간 안에 깨어나면 다시 끄는 순수 상태 기계.
/// 무선 마우스 잔여 이벤트 같은 유령 깨어남은 잠든 직후 단시간에 발생하는데,
/// 수면 요청으로부터 `window` 초 이내에 깨어남이 오면 `reSleep` 를 다시 부른다.
///
/// 보호 기간는 수면 요청 시각에 고정되고 재수면으로 연장되지 않는다 —
/// 그렇지 않으면 의도적 깨어남이 계속 시도하는 동안 무한 재수면 루프에 빠진다.
/// 유령 깨어남이 이어져도 기간이 만료되면 멈춘다.
/// 재수면 실패 시 `logger` 로만 남기고 가드를 포기한다.
public final class DisplayWakeGuard {
    private let reSleep: () throws -> Void
    private let logger: (String) -> Void
    private let now: () -> Date
    public let window: TimeInterval
    /// nil = 활성 보호 기간 없음.
    private var episodeEnd: Date?

    public init(window: TimeInterval = 3.0,
                reSleep: @escaping () throws -> Void,
                logger: @escaping (String) -> Void = { _ in },
                now: @escaping () -> Date = { Date() }) {
        self.window = window
        self.reSleep = reSleep
        self.logger = logger
        self.now = now
    }

    /// 수면 요청 시점에 부른다. 지금부터 `window` 초가 보호 기간이 된다.
    public func onDisplaySleep() {
        episodeEnd = now().addingTimeInterval(window)
    }

    public func onDisplayWake() {
        guard let end = episodeEnd else { return }
        guard now() <= end else {
            episodeEnd = nil  // 기간 만료 — 다음 수면 요청 전까지 가드는 쉬는다.
            return
        }
        do {
            try reSleep()
            // 보호 기간을 연장하지 않는다: 의도적 깨어남이 루프에 빠지지 않게 위함.
        } catch {
            logger("MonitorOff re-sleep failed: \(error)")
            episodeEnd = nil
        }
    }
}