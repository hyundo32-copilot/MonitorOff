# 화면 꺼지면 잠그기 (macOS) — 설계

## 목적

MonitorOff가 화면을 끄거나 유휴 타이머로 화면이 꺼질 때, 시스템 수면 없이

사용자 세션만 잠근다. 잠금 중에도 프로세스·다운로드·에이전트 작업은 계속

실행된다.

## 범위

- 포함: macOS 앱, 메뉴 옵션, 설정 저장, 잠금 서비스, 단위 테스트
- 제외: Windows 포트, 잠금 지연 설정, "지금 잠그기" 메뉴, 잠금 해제 시 동작

## 구성 요소

### ScreenLocking (프로토콜)

```swift
public protocol ScreenLocking {
    func lock() throws
}
```

테스트에서 가짜 구현을 주입하기 위한 경계.

### LoginFrameworkScreenLocker

`/System/Library/PrivateFrameworks/login.framework/login`을 `dlopen`하고

`SACLockScreenImmediate`를 `dlsym`해 호출한다. 심볼이 없으면 `ScreenLockError`

를 던진다. macOS 27에서 심볼 존재를 확인했다(호출 검증은 수동).

### DisplayLockController

`enabled` 값과 `onDisplaySleep()`만 가진 순수 상태 객체. 화면이 다시 켜질 때

되돌릴 상태가 없다. 잠금 실패는 `logger`로만 남긴다.

## UI / 설정

- 메뉴: "화면 꺼지면 소리 끄기" 바로 아래에 "화면 꺼지면 잠그기"
- `UserDefaults` 키 `lockOnDisplaySleep`, 기본값 꺼짐
- `L10nKey.lockOnDisplaySleep` 추가(한국어/영어), `L10nTests` 갱신

## 동작 순서

`screensDidSleep` 알림에서 음소거를 먼저 적용하고 잠금을 나중에 건다.

잠금이 먼저 걸리면 사용자 세션이 잠겨 `osascript` 음소거가 실패할 수 있기

때문이다. 두 동작은 서로 독립적이어서 한쪽 실패가 다른 쪽을 막지 않는다.

## 오류 처리

잠금 실패는 사용자 알림 없이 `NSLog`로만 기록한다(기존 음소거 실패와 동일).

## 테스트

- `DisplayLockControllerTests`: 꺼짐이면 호출 안 함, 켜짐이면 호출, 잠금기가

  던진 에러가 밖으로 나가지 않음, 켠 뒤 끄기/다시 켜기
- `L10nTests`: 새 키의 한국어/영어 문구
- 실제 잠금은 수동 검증: 메뉴에서 켜고 아이콘 더블클릭 → 잠금 확인,

  백그라운드 카운터 프로세스가 계속 증가하는지 확인
