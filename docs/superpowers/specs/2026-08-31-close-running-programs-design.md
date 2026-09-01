# restage 설계 — 열린 창 닫기

작성일: 2026-08-31
상태: 승인됨

## 1. 목표

패널 왼쪽 하단 버튼 하나로 지금 열려 있는 창을 목록으로 보고, 체크를 해제해 몇 개를 남긴 뒤, 나머지를 한 번에 닫는다. 한 앱의 창이 전부 선택되면 그 앱은 종료된다.

완료 기준은 다음과 같다.

- 패널 하단 왼쪽 버튼을 누르면 지금 열린 창이 앱별로 묶여 목록으로 뜨고, 처음에는 전부 체크되어 있다.
- 체크를 해제한 창은 그대로 남고, 체크된 창만 닫힌다.
- 한 앱의 창이 전부 체크된 상태로 확인하면 그 앱이 종료된다. 일부만 체크했으면 그 창들만 닫히고 앱은 살아 있다.
- 다이얼로그의 "전부 닫기" 버튼은 체크 상태를 무시하고 목록 전체를 닫는다.
- 저장하지 않은 문서가 있으면 앱이 직접 저장 여부를 묻고, 사용자가 취소하면 그 앱은 살아남는다. 어떤 경로로도 데이터를 강제로 버리지 않는다.
- 닫히지 않고 남은 창이 있으면 실행 후 목록으로 보고된다.

## 2. 스코프

**포함**

- CGWindowList 기반 열린 창 열거 (모든 Space)
- 창 라벨 생성 (앱 이름, 제목으로 구분, 같은 이름은 순번)
- 체크박스 목록 다이얼로그
- 선택 → 앱 종료 / 창 닫기 분류와 실행
- 결과 보고
- 패널 하단 왼쪽 진입 버튼
- 한국어·영어 문자열

**제외**

- 제외할 앱을 기억하는 기능 (예: Music은 항상 제외)
- 워크스페이스 실행 전 자동 정리 연동
- 강제 종료 (`forceTerminate`)
- 이 기능 전용 전역 단축키
- CLI 하위 명령

## 3. 창을 읽는 방법

`CGWindowListCopyWindowInfo(.optionAll)`로 창을 열거하고, 실행 중인 일반 앱(`activationPolicy == .regular`)의 pid에 해당하는 항목만 남긴다. 창 번호(`kCGWindowNumber`)가 그 창의 신원이다.

접근성 API로 열거하지 않는 이유는 하나다. **`kAXWindows`는 다른 Space에 있는 창을 아예 반환하지 않는다.** 오류가 아니라 성공(`AXError` 0)인데 목록이 빈다. 현재 Space에 창이 하나도 없는 앱은 창 개수가 0으로 나온다. 실측에서 Claude 3개, Google Chrome 3개, 카카오톡 1개가 전부 `kAXWindows` 0으로 나왔고, 그 Space로 이동한 뒤 같은 프로세스를 다시 물으면 그때 나타났다. `NSRunningApplication.isHidden`도 메시징 타임아웃도 원인이 아니라는 것까지 배제한 기록이 `docs/findings.md`의 "접근성 API와 Space"에 있다.

처음 설계는 접근성 열거를 골랐고, 그 대가로 "접근성 창을 노출하지 않는 앱은 목록에 나타나지 않는다"를 드문 예외로 받아들였다. 드물지 않았다. 현재 Space 밖에 있는 모든 창이 여기에 해당한다. 그래서 열거를 CGWindowList로 옮긴다.

바꾸면서 지불하기로 한 대가는 이렇다. **CGWindowList로 창 제목(`kCGWindowName`)을 읽으려면 화면 기록 권한이 필요하다.** 권한이 없으면 오류 없이 빈 문자열이 오고, `CloseSelection`의 라벨 규칙(5절)이 순번으로 떨어져 `앱 1`, `앱 2`로 보인다. 앱 이름과 아이콘은 그대로 나오므로 목록을 못 쓰게 되지는 않는다. 창을 닫을 접근성 요소는 열거 시점에 들고 있지 않고, 닫을 때 pid로 다시 물어 창 번호로 찾는다(8절).

제외 대상은 다음과 같다.

- restage 자신 (self pid)
- `kCGWindowLayer`가 0이 아닌 창 (메뉴바, 도크, 패널 같은 시스템 레이어)
- 가로·세로가 100pt 미만인 창

마지막 항목이 예전의 "제목도 없고 크기도 없는 창"을 대신한다. 물어볼 접근성 요소가 없으니 크기로 거른다. `WindowSnapshot`이 이미 같은 100pt 기준을 쓴다.

Finder는 목록에 포함한다. 창은 닫되 앱은 종료하지 않는다 (4절).

## 4. 닫기 규칙

선택 결과를 앱 단위로 모아서 세 갈래로 나눈다.

| 상황 | 동작 |
| --- | --- |
| 앱의 창이 **전부** 선택됨 | `NSRunningApplication.terminate()` — 일반 종료 요청 |
| 개별 창이 **현재 Space**에 있음 | `AXCloseButton` 누르기. 앱은 유지 |
| 개별 창이 **다른 Space**에 있음 | 그 Space로 이동해 닫고, 원래 Space로 돌아온다 |
| Finder (전부 선택되어도) | 창만 닫는다. 종료하지 않는다 |

앱을 통째로 종료하는 첫 갈래는 Space와 무관하다. `NSRunningApplication.terminate()`는 프로세스 단위 API라 창이 어느 Space에 있든 똑같이 동작한다. Space를 타는 것은 개별 창을 닫는 두 번째·세 번째 갈래뿐이다. 3절의 실측대로 다른 Space의 창은 접근성 요소 자체가 존재하지 않으므로, 그 Space로 이동해 요소가 생긴 뒤에 눌러야 한다.

순서는 **현재 Space의 창이 먼저**다. 그래야 흔한 경우 — 닫을 창이 전부 현재 Space에 있는 경우 — 에는 화면이 한 번도 움직이지 않고, 다른 Space 작업이 중간에 실패해도 사용자가 아무것도 못 한 채로 남지 않는다. 다른 Space의 창은 Space별로 묶어서 한 Space를 한 번만 방문한다. 이동 직후에는 접근성 요소가 나타날 때까지 폴링한다(실측상 1초 남짓). 고정 대기보다 빠를 때 이득이고 느릴 때 안전하다. 시작 Space는 `HomeSpace.capture()`로 잡아 두고 `defer`로 되돌린다 — 워크스페이스 실행이 이미 쓰는 짝이고, 중간에 실패해도 사용자는 원래 Space로 돌아온다.

앱 전체가 선택됐을 때 창을 하나씩 닫지 않고 앱에 종료를 요청하는 이유는, 그쪽이 macOS의 정상 종료 경로이기 때문이다. 저장 대화상자가 앱의 방식대로 한 번에 뜨고, 접근성 호출 실패 지점이 줄어든다.

`AppLauncher.terminate`는 재사용하지 않는다. 그 함수는 시간 안에 안 죽으면 `forceTerminate`로 넘어가는데, 여기서는 강제 종료를 하지 않기로 했다.

종료 요청은 앱마다 순서대로 보내지 않고 한 번에 보낸다. 창이 전부 선택된 앱을 모두 골라 `terminate()`를 동시에 요청한 뒤, 그 묶음 전체가 사라졌는지 하나의 3초 예산으로 확인한다. `OtherAppsHider.hide()`가 모든 대상에 `hide()`를 먼저 보내고 `settle`을 한 번만 부르는 방식과 같다. 창을 닫는 쪽은 반대로 하나씩 순차로 처리한다. 한 앱의 창 여러 개를 동시에 닫으라고 요청하면 그 앱이 저장 대화상자를 띄우는 순서와 경합하기 때문이다.

대기 한도도 둘로 나뉜다. 앱 종료는 프로세스 하나를 통째로 정리하는 무거운 동작이라 `WindowWaiter`가 쓰는 3초를 맞춰 썼다. 창 닫기는 그보다 가볍다. 닫힐 창은 거의 즉시 닫히고, 저장 대화상자가 뜬 창은 얼마를 기다려도 닫히지 않으므로 1.5초로 충분하다. 어느 쪽이든 한도를 넘기면 남은 것으로 기록하고 진행한다.

## 5. 목록과 라벨

앱별로 묶어서 보여준다. 라벨 규칙은 기존 `DraftSelection.label`과 같은 모양을 따른다.

- 앱에 창이 하나면 앱 이름만. `Cursor`
- 창이 여럿이고 제목으로 구분되면 `앱 이름 · 제목`. `Cursor · restage`
- 제목이 없거나 서로 겹치는 창이 둘 이상이면 순번. `Cursor 1`, `Cursor 2`
- 그런 창이 하나뿐이면 순번 없이 앱 이름만. 기존 `DraftSelection`과 같은 규칙이다

제목은 `WindowIdentity.stableTitle`을 통과시킨다. Cursor의 `main.swift — restage`에서 `restage`를 뽑아내는 로직이 이미 있다. 긴 제목은 24자에서 자른다.

각 행에는 앱 아이콘(`WorkspaceIcons.mark`)을 붙이고, 최소화된 창과 다른 데스크탑에 있는 창에는 작은 표시를 단다. 최소화 여부는 `AXMinimized`에서, 다른 데스크탑 여부는 CGWindowList의 창 번호 + `SpaceInventory`에서 읽는다. 둘 다 화면 기록 권한 없이 읽힌다. 최소화 여부는 접근성으로 읽으므로 현재 Space의 창에만 정확하다. 다른 Space의 창은 어차피 "다른 데스크탑" 표시가 붙고, 두 표시는 서로 배타적이라 문제되지 않는다.

그 앱의 창이 전부 체크되어 앱이 통째로 종료될 상황이면, 그 앱에 속한 모든 행에 작은 표시("종료됨")를 추가로 붙인다. 이 판정은 4절의 규칙(`CloseSelection.plan`)을 그대로 다시 물어서 얻으며, 체크박스를 토글할 때마다 갱신된다.

## 6. 흐름

1. 패널 하단 왼쪽 버튼 클릭 → 패널이 닫힌다
2. 접근성 권한이 없으면 기존 권한 배너와 같은 안내를 띄우고 끝낸다
3. 열린 창을 열거한다. 하나도 없으면 "열린 창이 없습니다" 알림 후 패널로 복귀
4. 다이얼로그를 띄운다
   - 헤더: `%d개 선택됨` 카운트, `전체 선택` / `전체 해제` 링크
   - 본문: 앱별로 묶인 체크박스 목록 (처음에는 전부 체크)
   - 버튼: `닫기` / `전부 닫기` / `취소`
5. `닫기`는 체크된 창만, `전부 닫기`는 체크 상태를 무시하고 목록 전체를 대상으로 한다. 아무것도 체크하지 않고 `닫기`를 누르면 아무 일도 하지 않고 닫힌다
6. 실행 후, 닫히지 않고 남은 창이 있으면 그 목록을 알림으로 보여준다. 전부 닫혔으면 조용히 패널로 복귀한다

다이얼로그는 `NSAlert` 모달이라 실행 중 진행 상태를 그 안에 그릴 수 없다. 세 버튼 구성은 `Prompt.confirm(confirmTitle:alternateTitle:)`이 이미 지원한다.

`닫기`는 파괴적 동작이라 기본 버튼으로 두지 않는다. `Prompt.confirm(destructive:)`를 `true`로 넘겨 `NSAlert`의 기본 버튼 지정을 없앤다 — 목록이 전부 체크된 채로 뜨므로, 다이얼로그를 열자마자 Return을 눌러도 아무것도 닫히지 않는다.

패널 하단의 진입 버튼은 실행이 끝날 때까지 다시 누를 수 없다. `PanelStore.isClosingWindows`가 실행 중을 표시하고, 그 사이 패널이 다시 열려도 버튼은 비활성 상태로 그려진다.

## 7. 파일 구성

**새로 만들 것**

| 경로 | 책임 |
| --- | --- |
| `Sources/RestageKit/CloseSelection.swift` | 순수 로직. 라벨 생성, 선택 → 앱 종료 / 창 닫기 분류 |
| `Sources/RestageKitDarwin/OpenWindows.swift` | CGWindowList로 열린 창 열거 |
| `Sources/RestageKitDarwin/WindowCloser.swift` | 닫기 실행과 결과 리포트 |
| `Sources/restage/CloseWindowsView.swift` | 체크박스 목록 SwiftUI 뷰와 뷰모델 |
| `Sources/restage/CloseWindowsDialog.swift` | 다이얼로그 조립과 결과 요약 |

**고칠 것**

| 경로 | 변경 |
| --- | --- |
| `Sources/RestageKitDarwin/AXAttributes.swift` | `AXCloseButton` 상수 추가 |
| `Sources/RestageKitDarwin/AXWindow.swift` | `pressCloseButton()` 추가(`pressFullScreenButton`과 `press(_:)` 공유). `windows(ofPID:)`에 메시징 타임아웃 인자 |
| `Sources/restage/WorkspacePanel.swift` | 하단 행을 좌우 배치로 바꾸고 왼쪽에 버튼 추가 |
| `Sources/RestageKit/Resources/en.lproj/Localizable.strings` | 문자열 |
| `Sources/RestageKit/Resources/ko.lproj/Localizable.strings` | 문자열 |

`WorkspacePanel.swift`는 391줄에 워크스페이스 카드, 옵션 메뉴, 이름 변경, 단축키, 업데이트 확인까지 이미 여러 책임을 안고 있다. 여기에는 버튼 배치와 `CloseWindowsDialog` 호출만 넣고, 열거·분류·실행 로직은 위 새 파일들이 소유한다.

## 8. 타입

```swift
// RestageKitDarwin
public struct OpenWindow: Sendable, Equatable {
    public let app: String          // 표시 이름
    public let bundleID: String
    public let pid: Int32
    public let number: Int          // CGWindowList의 창 번호. 이 창의 신원
    public let title: String
    public let isMinimized: Bool
    public let isOnCurrentSpace: Bool

    let space: Int?                 // 이 창이 사는 Space. 이동할 때 쓴다
}

// RestageKit — 순수 로직
public enum CloseSelection {
    public struct Candidate: Sendable, Equatable {
        public let app: String
        public let bundleID: String
        public let title: String
    }

    public struct Row: Sendable, Equatable, Identifiable {
        public let index: Int       // 입력 배열에서의 위치
        public let app: String
        public let bundleID: String // 행에 그릴 앱 아이콘을 찾는 데 쓴다
        public let label: String
        public let startsApp: Bool  // 앱 묶음의 첫 행

        public var id: Int { index }
    }

    public struct Plan: Sendable, Equatable {
        public let quitting: [String]        // bundleID
        public let closing: [Int]            // 입력 배열 인덱스
    }

    public static func rows(for windows: [Candidate]) -> [Row]
    public static func plan(selected: Set<Int>, among windows: [Candidate]) -> Plan
}
```

`CloseSelection`은 `OpenWindow`를 직접 참조하지 않고 `Candidate` 값만 받는다. RestageKit이 Darwin 계층에 의존하지 않게 하고, 테스트에서 실제 창 없이 검증하기 위함이다. 이 경계는 `WindowIdentity`가 이미 쓰는 방식과 같다.

`rows(for:)`는 입력 순서를 유지하되 같은 앱의 창끼리 붙여서 내보낸다. 앱의 순서는 그 앱의 첫 창이 나온 순서다. `startsApp`은 앱 묶음의 첫 행을 표시하며 행 간격을 벌리는 데만 쓴다 — 머리글은 그리지 않는다. 창이 하나뿐인 앱은 이미 그 행의 라벨 자체가 앱 이름이라, 머리글을 그리면 같은 이름이 한 번 더 나올 뿐이다. 앱이 종료될지 여부는 대신 "종료됨" 표시가 알려준다(5절).

`plan(selected:among:)`의 `closing`에는 전부 선택된 앱(= `quitting`에 들어간 앱)의 창은 포함하지 않는다. 종료 요청이 그 창들을 함께 처리하기 때문이다. Finder는 `quitting`에서 빠지므로 창이 전부 선택돼도 `closing`으로 간다.

`OpenWindow`는 `AXWindow`를 들고 있지 않다. 다른 Space의 창은 열거 시점에 접근성 요소가 아예 없어서(3절) 들고 있을 것이 없기 때문이다. 그래서 평범한 값 타입이고 `Sendable`, `Equatable`이다. 닫을 때 `WindowCloser`가 `pid`로 접근성 창을 다시 물어 `number`로 골라낸다 — 다른 Space의 창이라면 그 Space에 도착한 뒤에야 찾아진다.

창이 아직 열려 있는지 판정하는 `OpenWindows.isOpen(_:)`도 같은 파일이 소유한다. 목록에 넣을지 말지를 정한 곳이 그 판정의 의미를 아는 곳이기 때문이다. 판정은 CGWindowList에서 창 번호를 찾는 것 하나뿐이다. 이 조회는 Space를 가리지 않으므로 제목으로 맞춰보는 대체 경로도, "모르면 열려 있음"이라는 안전 규칙도 필요 없다. 답이 정확해졌다.

`WindowCloser`는 `Plan`을 받아 실행하고 남은 창 목록을 돌려준다.

## 9. 오류 처리

- 접근성 권한 없음 — 열거 자체가 불가능하므로 진입 시점에 안내하고 중단한다
- 열거 중 응답 없는 앱 — 메시징 타임아웃(1초)을 넘기면 그 앱은 목록에서 빠진다. 오류로 알리지 않는다
- 접근성 호출 실패 (`AXCloseButton` 없음, 누르기 실패) — 그 창을 "남음"으로 기록한다. 다만 그 시점에 창이 이미 사라졌다면, 앱이 이미 사라진 경우와 같은 규칙으로 성공으로 본다.
- 종료 요청 후 시간 초과 — 그 앱의 창을 "남음"으로 기록하고 다음으로 넘어간다. 강제 종료하지 않는다
- 실행 도중 앱이 이미 사라짐 — 성공으로 본다
- 창이 어느 Space에 있는지 알 수 없거나, 그 Space로 이동하지 못함 — 시도하지 않고 "남음"으로 기록한다. 갈 수 없는 곳의 창은 닫을 방법이 없다

한 항목의 실패가 나머지를 막지 않는다. 기존 워크스페이스 실행 루프와 같은 방침이다.

## 10. 검증

**유닛 테스트** (`Tests/RestageKitTests/CloseSelectionTests.swift`)

`CloseSelection`은 순수 함수라 유닛 테스트 대상이다.

- 앱에 창이 하나면 라벨이 앱 이름
- 창이 여럿이고 제목이 서로 다르면 `앱 · 제목`
- 창이 여럿이고 제목이 겹치거나 빈 창이 둘 이상이면 `앱 1`, `앱 2`
- 그런 창이 하나뿐이면 순번 없이 앱 이름만
- 제목이 길면 24자에서 잘린다
- 앱별로 묶이고 `startsApp`이 묶음의 첫 행만 표시한다
- 한 앱의 창을 전부 선택하면 그 앱이 `quitting`에 들어가고, 그 창들은 `closing`에 없다
- 일부만 선택하면 `closing`에만 들어가고 `quitting`은 비어 있다
- Finder는 전부 선택해도 `quitting`에 들어가지 않고 `closing`으로 간다
- 아무것도 선택하지 않으면 양쪽 다 빈다
- 앱 하나는 전부, 다른 앱은 일부만 선택하면 `quitting`과 `closing`이 각각 채워진다
- 두 앱의 창이 번갈아 놓이고 양쪽 다 일부만 선택되면 `closing`이 오름차순으로 나온다

**수동 검증**

1. Cursor 창 2개, Safari 1개, 저장하지 않은 메모 1개를 열어둔다
2. 패널 → 열린 창 닫기 → 목록에 `Cursor · <프로젝트>` 두 줄이 구분되어 보이는지 확인
3. Safari 체크 해제 → 닫기 → Safari만 남고 Cursor는 종료, 메모는 저장 대화상자를 띄우는지 확인
4. 메모 대화상자에서 취소 → 메모가 살아남고 결과 알림에 남은 창으로 보고되는지 확인
5. 전체화면 창 하나로 3번을 반복
6. 다른 데스크탑에 창을 둔 상태에서 목록에 표시가 붙는지 확인
7. `전부 닫기` 버튼으로 체크 상태가 무시되는지 확인

**빌드**

```
swift build
swift test
```

## 11. 이름

패널의 버튼 라벨은 "열린 창 닫기" (영문 `Close Open Windows`), 아이콘은 `xmark.circle`로 한다. 그냥 "닫기"로 두면 "패널 닫기"로 읽힐 수 있다.
