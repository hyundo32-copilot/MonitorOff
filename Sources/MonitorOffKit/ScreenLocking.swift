import Foundation

public protocol ScreenLocking {
    func lock() throws
}

public enum ScreenLockError: Error {
    /// login.framework 또는 `SACLockScreenImmediate` 심볼을 찾지 못했다.
    case unavailable
}

/// `login.framework` 의 `SACLockScreenImmediate` 로 사용자 세션을 잠근다.
/// 시스템 수면과 달리 프로세스는 계속 실행된다.
public struct LoginFrameworkScreenLocker: ScreenLocking {
    public typealias LockFunction = @convention(c) () -> Void

    private static let frameworkPath = "/System/Library/PrivateFrameworks/login.framework/login"

    public init() {}

    public func lock() throws {
        guard let lockFunction = Self.lockFunction() else {
            throw ScreenLockError.unavailable
        }
        lockFunction()
    }

    /// 한 번만 로드하고 핸들은 프로세스가 끝날 때까지 유지한다.
    /// 함수 포인터를 얻은 뒤 `dlclose` 하면 호출 시점에 코드가 사라질 수 있다.
    private static let loadedHandle: UnsafeMutableRawPointer? = dlopen(frameworkPath, RTLD_NOW)

    static func lockFunction() -> LockFunction? {
        guard let handle = loadedHandle,
              let symbol = dlsym(handle, "SACLockScreenImmediate") else { return nil }
        return unsafeBitCast(symbol, to: LockFunction.self)
    }
}
