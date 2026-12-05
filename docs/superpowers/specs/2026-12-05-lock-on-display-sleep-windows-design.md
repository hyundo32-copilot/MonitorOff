# 화면 꺼지면 잠그기 (Windows) — 설계

## 목적

2026-11-30 macOS 설계(`2026-11-30-lock-on-display-sleep-design.md`)의 Windows 포트.
동일한 동작: 화면이 꺼질 때(MonitorOff 트리거든 유휴 타이머든 무관) 사용자 세션만
잠근다. 잠금 중에도 프로세스·다운로드·에이전트 작업은 계속 실행된다.

## 범위

- 포함: Windows 포트(`IScreenLocker`/`Win32ScreenLocker`, `DisplayLockController`),
  메뉴 옵션, 설정 저장, L10n
- 제외: 잠금 지연 설정, "지금 잠그기" 메뉴, 잠금 해제 시 동작 (macOS 설계와 동일 제외)

## 구성 요소

### IScreenLocker (인터페이스)

macOS `ScreenLocking` 프로토콜의 포트. 테스트에서 가짜 구현을 주입하기 위한 경계.

### Win32ScreenLocker

`user32.dll`의 `LockWorkStation()`을 P/Invoke로 호출한다. macOS의 비공개 심볼
`SACLockScreenImmediate`에 대응하는 공개 API이며, 종료 권한(SE_SHUTDOWN)이 필요
없어 일반 사용자 세션에서 동작한다. 실패하면 `InvalidOperationException`을
던진다(위임된 예외는 `DisplayLockController`이 잡아 로그로만 남긴다).

### DisplayLockController

`Enabled` 값과 `OnDisplaySleep()`만 가진 순수 상태 기계. 화면이 다시 켜질 때
되돌릴 상태가 없다(macOS와 동일). 잠금 실패는 `log`로만 남긴다.

## UI / 설정

- 메뉴: "화면 꺼지면 소리 끄기" 바로 아래에 "화면 꺼지면 잠그기"
- `settings.json` 키 `lockOnDisplaySleep`, 기본값 꺼짐
- `L10nKey.LockOnDisplaySleep` 추가(한국어/영어)

## 동작 순서

`DisplayPowerNotifier` 콜백에서 음소거를 먼저 하고 잠금을 나중에 한다(macOS와
동일 순서). 두 동작은 서로 독립적이어서 한쪽 실패가 다른 쪽을 막지 않는다.

## 오류 처리

잠금 실패는 사용자 알림 없이 `Trace.WriteLine`으로만 기록한다(기존 음소거 실패와
동일 경로).

## 테스트

Windows에는 테스트 프로젝트가 없으므로(기존 구조) 컴파일 빌드로 검증한다.
실제 잠금은 수동 검증: 메뉴에서 켜고 아이콘 더블클릭 → 잠금 확인,
백그라운드 카운터 프로세스가 계속 증가하는지 확인.