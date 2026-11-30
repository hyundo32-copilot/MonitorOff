import XCTest
@testable import MonitorOffKit

private final class FakeLocker: ScreenLocking {
    var calls = 0
    var error: Error?
    func lock() throws {
        calls += 1
        if let error { throw error }
    }
}

private struct LockFailure: Error {}

final class DisplayLockControllerTests: XCTestCase {
    func test_disabled_does_not_lock() {
        let locker = FakeLocker()
        let c = DisplayLockController(locker: locker, enabled: false)
        c.onDisplaySleep()
        XCTAssertEqual(locker.calls, 0)
    }

    func test_enabled_locks_on_display_sleep() {
        let locker = FakeLocker()
        let c = DisplayLockController(locker: locker, enabled: true)
        c.onDisplaySleep()
        XCTAssertEqual(locker.calls, 1)
    }

    func test_lock_failure_is_logged_not_thrown() {
        let locker = FakeLocker()
        locker.error = LockFailure()
        var logs: [String] = []
        let c = DisplayLockController(locker: locker, enabled: true, logger: { logs.append($0) })
        c.onDisplaySleep()
        XCTAssertEqual(logs.count, 1)
        XCTAssertTrue(logs[0].contains("lock"))
    }

    func test_disabling_stops_locking() {
        let locker = FakeLocker()
        let c = DisplayLockController(locker: locker, enabled: true)
        c.setEnabled(false)
        c.onDisplaySleep()
        XCTAssertEqual(locker.calls, 0)
        XCTAssertFalse(c.enabled)
    }

    func test_reenabling_locks_again() {
        let locker = FakeLocker()
        let c = DisplayLockController(locker: locker, enabled: false)
        c.setEnabled(true)
        c.onDisplaySleep()
        XCTAssertEqual(locker.calls, 1)
    }
}
