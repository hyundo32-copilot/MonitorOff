import AppKit
import MonitorOffKit

@MainActor
final class StatusBarController: NSObject {
    static let doubleClickInterval: TimeInterval = 0.28
    static let muteStorageKey = "muteOnDisplaySleep"
    static let lockStorageKey = "lockOnDisplaySleep"
    /// 화면이 잠든 직후 무선 마우스 잔여 이벤트 등으로 불필요하게 깨어나는 것을
    /// 잡기 위한 재수면 윈도우.
    static let wakeGuardWindow: TimeInterval = 3.0

    private let statusItem: NSStatusItem
    private let onSleep: () throws -> Void
    private let loginService: LoginItemService
    private let languageService: LanguageService
    private let defaults: UserDefaults
    private let muteController: DisplayMuteController
    private let lockController: DisplayLockController
    private let wakeGuard: DisplayWakeGuard
    private var discriminator = ClickDiscriminator(interval: doubleClickInterval)
    private var pendingTimer: Timer?
    private var lastSleepAt = Date.distantPast

    init(
        statusItem: NSStatusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength),
        sleepService: SleepService = SleepService(),
        loginService: LoginItemService = LoginItemService(),
        languageService: LanguageService = LanguageService(),
        defaults: UserDefaults = .standard,
        audioMuter: AudioMuting = AppleScriptAudioMuter(),
        screenLocker: ScreenLocking = LoginFrameworkScreenLocker()
    ) {
        self.statusItem = statusItem
        let service = sleepService
        self.onSleep = { try service.sleep() }
        self.loginService = loginService
        self.languageService = languageService
        self.defaults = defaults
        // 키가 없으면 기본 켜짐.
        let muteEnabled = (defaults.object(forKey: Self.muteStorageKey) as? Bool) ?? true
        self.muteController = DisplayMuteController(
            audio: audioMuter,
            enabled: muteEnabled,
            logger: { NSLog("%@", $0) }
        )
        // 새 옵션이라 기본 꺼짐.
        let lockEnabled = (defaults.object(forKey: Self.lockStorageKey) as? Bool) ?? false
        self.lockController = DisplayLockController(
            locker: screenLocker,
            enabled: lockEnabled,
            logger: { NSLog("%@", $0) }
        )
        // 재수면은 performSleep 의 1초 디바운스를 우회하고 직접 service.sleep() 을 부른다.
        // 유령 깨어남은 잠든 직후 1초 이내에 오므로 디바운스를 타면 오히려 못 잡는다.
        self.wakeGuard = DisplayWakeGuard(
            window: Self.wakeGuardWindow,
            reSleep: { try service.sleep() },
            logger: { NSLog("%@", $0) }
        )
        super.init()
        configureButton()
        // MonitorOff가 끈 경우든 절전 타이머가 끈 경우든 화면 꺼짐/켜짐을 같이 받는다.
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(screensDidSleep(_:)),
                           name: NSWorkspace.screensDidSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(screensDidWake(_:)),
                           name: NSWorkspace.screensDidWakeNotification, object: nil)
    }

    /// 앱 종료 시 우리가 걸어 둔 음소거를 되돌린다.
    func restoreOnExit() {
        muteController.restoreOnExit()
    }

    @objc private func screensDidSleep(_ note: Notification) {
        // 음소거를 먼저 한다. 잠금이 먼저 걸리면 세션이 잠겨 osascript 가 실패할 수 있다.
        muteController.onDisplaySleep()
        lockController.onDisplaySleep()
    }

    @objc private func screensDidWake(_ note: Notification) {
        muteController.onDisplayWake()
        // 유령 깨어남이면 여기서 바로 다시 끈다.
        wakeGuard.onDisplayWake()
        // 참고: 기록은 수면 요청 시점(performSleep)에서만 한다. screensDidSleep 알림은
        // 수 초 늦게 도착하므로 기록에 쓰면 보호 기간이 밀린다는 게 실측으로 확인됐다.
    }

    private func t(_ key: L10nKey) -> String {
        L10n.string(key, language: languageService.effectiveLanguage())
    }

    private func configureButton() {
        guard let button = statusItem.button else { return }
        button.image = NSImage(systemSymbolName: "moon.fill", accessibilityDescription: "Monitor Off")
        button.image?.isTemplate = true
        button.target = self
        button.action = #selector(handleStatusButtonAction(_:))
        button.sendAction(on: [.leftMouseUp])
    }

    @objc private func handleStatusButtonAction(_ sender: Any?) {
        let now = Date()
        if let outcome = discriminator.click(at: now) {
            if outcome == .double {
                pendingTimer?.invalidate()
                pendingTimer = nil
                performSleep()
            }
            return
        }
        pendingTimer?.invalidate()
        pendingTimer = Timer.scheduledTimer(withTimeInterval: Self.doubleClickInterval, repeats: false) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                let result = self.discriminator.timeout()
                self.pendingTimer = nil
                if result == .some(.single) {
                    self.showMenu()
                }
            }
        }
    }

    private func performSleep() {
        if Date().timeIntervalSince(lastSleepAt) < 1.0 { return }
        do {
            try onSleep()
            lastSleepAt = Date()
            // 보호 기간은 수면 요청 시점을 기준으로 잡는다. NSWorkspace의
            // screensDidSleep 알림은 수 초 늦게 도착함이 실측으로 확인돼 있어
            // 기록 출처로 쓰지 않는다.
            wakeGuard.onDisplaySleep()
        } catch {
            NSLog("MonitorOff sleep failed: \(error)")
            let alert = NSAlert()
            alert.messageText = t(.sleepFailedTitle)
            alert.informativeText = "\(error)"
            alert.runModal()
        }
    }

    private func showMenu() {
        let menu = NSMenu()
        let sleepItem = NSMenuItem(title: t(.sleepNow), action: #selector(sleepMenuAction), keyEquivalent: "d")
        sleepItem.target = self
        menu.addItem(sleepItem)
        menu.addItem(.separator())
        let loginItem = NSMenuItem(title: t(.launchAtLogin), action: #selector(loginMenuAction), keyEquivalent: "")
        loginItem.target = self
        loginItem.state = loginService.isEnabled ? .on : .off
        menu.addItem(loginItem)
        let muteItem = NSMenuItem(title: t(.muteOnDisplaySleep), action: #selector(muteMenuAction(_:)), keyEquivalent: "")
        muteItem.target = self
        muteItem.state = muteController.enabled ? .on : .off
        menu.addItem(muteItem)
        let lockItem = NSMenuItem(title: t(.lockOnDisplaySleep), action: #selector(lockMenuAction(_:)), keyEquivalent: "")
        lockItem.target = self
        lockItem.state = lockController.enabled ? .on : .off
        menu.addItem(lockItem)
        let languageItem = NSMenuItem(title: "Language", action: nil, keyEquivalent: "")
        let languageMenu = NSMenu()
        let current = languageService.selection
        let options: [(AppLanguage, String)] = [(.system, "System Default"), (.korean, "한국어"), (.english, "English")]
        for option in options {
            let item = NSMenuItem(title: option.1, action: #selector(languageMenuAction(_:)), keyEquivalent: "")
            item.target = self
            item.state = (option.0 == current) ? .on : .off
            item.representedObject = option.0.rawValue
            languageMenu.addItem(item)
        }
        languageItem.submenu = languageMenu
        menu.addItem(languageItem)
        menu.addItem(.separator())
        let quitItem = NSMenuItem(title: t(.quit), action: #selector(quitMenuAction), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    @objc private func sleepMenuAction() {
        performSleep()
    }

    @objc private func loginMenuAction(_ sender: NSMenuItem) {
        do {
            try loginService.setEnabled(!loginService.isEnabled)
            sender.state = loginService.isEnabled ? .on : .off
        } catch {
            NSLog("MonitorOff login item failed: \(error)")
            let alert = NSAlert()
            alert.messageText = t(.loginFailedTitle)
            alert.informativeText = "\(error)"
            alert.runModal()
        }
    }

    @objc private func muteMenuAction(_ sender: NSMenuItem) {
        let newValue = !muteController.enabled
        defaults.set(newValue, forKey: Self.muteStorageKey)
        muteController.setEnabled(newValue)  // 끄는 시점에 우리가 건 음소거면 즉시 복원
        sender.state = newValue ? .on : .off
    }

    @objc private func lockMenuAction(_ sender: NSMenuItem) {
        let newValue = !lockController.enabled
        defaults.set(newValue, forKey: Self.lockStorageKey)
        lockController.setEnabled(newValue)
        sender.state = newValue ? .on : .off
    }

    @objc private func languageMenuAction(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let language = AppLanguage(rawValue: raw) else { return }
        languageService.setSelection(language)
    }

    @objc private func quitMenuAction() {
        NSApplication.shared.terminate(nil)
    }
}
