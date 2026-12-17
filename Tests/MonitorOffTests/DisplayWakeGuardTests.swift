import XCTest
@testable import MonitorOffKit

private struct ReSleepFailure: Error {}

final class DisplayWakeGuardTests: XCTestCase {
    private var now = Date()
    private var reSleepCalls = 0
    private var reSleepError: Error?
    private var logs: [String] = []

    private func makeSUT(window: TimeInterval = 3.0) -> DisplayWakeGuard {
        now = Date()
        reSleepCalls = 0
        reSleepError = nil
        logs = []
        return DisplayWakeGuard(
            window: window,
            reSleep: { [weak self] in
                guard let self else { return }
                self.reSleepCalls += 1
                if let error = self.reSleepError { throw error }
            },
            logger: { [weak self] in self?.logs.append($0) },
            now: { [weak self] in self?.now ?? Date() }
        )
    }

    func test_wake_without_prior_sleep_does_not_resleep() {
        let guard_ = makeSUT()
        guard_.onDisplayWake()
        XCTAssertEqual(reSleepCalls, 0)
    }

    func test_wake_within_window_resleeps() {
        let guard_ = makeSUT()
        guard_.onDisplaySleep()
        now = now.addingTimeInterval(1.0)
        guard_.onDisplayWake()
        XCTAssertEqual(reSleepCalls, 1)
    }

    func test_wake_after_window_does_not_resleep() {
        let guard_ = makeSUT()
        guard_.onDisplaySleep()
        now = now.addingTimeInterval(3.5)
        guard_.onDisplayWake()
        XCTAssertEqual(reSleepCalls, 0)
    }

    func test_wake_exactly_at_window_boundary_resleeps() {
        let guard_ = makeSUT()
        guard_.onDisplaySleep()
        now = now.addingTimeInterval(3.0)
        guard_.onDisplayWake()
        XCTAssertEqual(reSleepCalls, 1)
    }

    func test_repeated_wakes_within_window_all_resleep() {
        let guard_ = makeSUT()
        guard_.onDisplaySleep()  // t=0, 보호 기간 t=3까지
        now = now.addingTimeInterval(1.0)
        guard_.onDisplayWake()
        now = now.addingTimeInterval(1.0)
        guard_.onDisplayWake()
        now = now.addingTimeInterval(0.9)
        guard_.onDisplayWake()  // t=2.9 — 여전히 기간 안
        XCTAssertEqual(reSleepCalls, 3)
    }

    /// 재수면이 보호 기간을 연장하지 않는다 — 의도적 깨어남의 무한 반사 루프 방지.
    /// (구버그: 재수마다 윈도우가 리셋돼 3.5초짜리 의도적 깨어남까지 반사됐다.)
    func test_window_is_not_extended_by_resleep() {
        let guard_ = makeSUT()
        guard_.onDisplaySleep()  // t=0, 보호 기간 t=3까지
        now = now.addingTimeInterval(1.0)
        guard_.onDisplayWake()   // t=1 유령 → 재수면
        XCTAssertEqual(reSleepCalls, 1)
        now = now.addingTimeInterval(2.5)
        guard_.onDisplayWake()   // t=3.5 — 기간 만료. 재수면 기준 2.5초 지만 반사하면 안 된다.
        XCTAssertEqual(reSleepCalls, 1)
        now = now.addingTimeInterval(1.0)
        guard_.onDisplayWake()   // t=4.5 — 아무 일도 없어야 한다.
        XCTAssertEqual(reSleepCalls, 1)
    }

    func test_resleep_failure_is_logged_not_thrown() {
        let guard_ = makeSUT()
        reSleepError = ReSleepFailure()
        guard_.onDisplaySleep()
        guard_.onDisplayWake()
        XCTAssertEqual(reSleepCalls, 1)
        XCTAssertEqual(logs.count, 1)
        XCTAssertTrue(logs[0].contains("re-sleep"))
    }

    func test_resleep_failure_stops_further_attempts() {
        let guard_ = makeSUT()
        reSleepError = ReSleepFailure()
        guard_.onDisplaySleep()
        guard_.onDisplayWake()
        reSleepError = nil
        now = now.addingTimeInterval(1.0)
        guard_.onDisplayWake()  // 실패 후 기간이 비었으므로 재시도하지 않는다.
        XCTAssertEqual(reSleepCalls, 1)
    }
}