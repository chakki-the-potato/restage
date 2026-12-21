<div align="center">

<img src="docs/images/app-icon.png" width="96" alt="restage 앱 아이콘">

# restage

**미리 선언한 앱과 창 배치를 한 번에 되돌리는 macOS 도구.**

[![ci](https://github.com/chakki-the-potato/restage/actions/workflows/ci.yml/badge.svg)](https://github.com/chakki-the-potato/restage/actions/workflows/ci.yml)
[![release](https://img.shields.io/github/v/release/chakki-the-potato/restage?color=141417)](https://github.com/chakki-the-potato/restage/releases/latest)
[![macOS](https://img.shields.io/badge/macOS-13%2B-555555)](https://www.apple.com/macos/)
[![license](https://img.shields.io/badge/license-MIT-555555)](LICENSE)

[![macOS용 다운로드](https://img.shields.io/badge/macOS%EC%9A%A9_%EB%8B%A4%EC%9A%B4%EB%A1%9C%EB%93%9C-restage.dmg-141417?style=for-the-badge&logo=apple&logoColor=white)](https://github.com/chakki-the-potato/restage/releases/latest/download/restage.dmg)

[English](README.md) · 한국어

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/panel-dark.png">
  <img src="docs/images/panel-light.png" width="360" alt="워크스페이스 셋이 담긴 restage 패널">
</picture>

</div>

---

일을 시작할 때마다 같은 앱을 열고 같은 창을 같은 구석으로 끌어다 놓는다. 그것을 한 번만
적어 두면 된다.

```yaml
format: 2
workspace: dev
hotkey: "ctrl+alt+cmd+1"
versions:
  - configuration: L
    editedAt: 2026-12-20T09:00:00Z
    screens:
      - kind: L
        area: [1512, 982]
        center: [756, 491]
        items:
          - {type: app, app: cursor, cell: left-half}
          - {type: app, app: iterm,  cell: right-half}
```

```console
$ restage open dev
```

앱이 뜨고, 창이 적어 둔 자리에 놓이고, 브라우저 탭이 열린다. 단축키를 눌러도 되고 메뉴바에서
클릭해도 된다.

## 세 가지 약속

**좌표를 저장하지 않는다.** 자리는 `left-half` 같은 이름이고, 실행하는 시점의 화면으로
계산한다. 모니터가 바뀌어도 파일은 그대로 쓴다.

**이미 맞으면 건드리지 않는다.** 두 번 실행해도 두 번째에는 아무것도 움직이지 않는다.

**선언하지 않은 것은 손대지 않는다.** 파일에 없는 앱은 숨기지도 종료하지도 않고, 이미 열린
탭은 닫지 않고 없는 것만 추가한다. 유일한 예외가 `hideOthers`이고, 직접 켜야 동작한다.

## 설치

**[restage.dmg](https://github.com/chakki-the-potato/restage/releases/latest/download/restage.dmg)**를 내려받아 열고,
restage를 응용 프로그램 폴더로 끌어다 놓는다. Apple의 서명과 공증을 받은 앱이라 Gatekeeper
경고 없이 바로 열린다. macOS 13 이상이 필요하다.

터미널로 설치할 수도 있다.

```bash
brew install chakki-the-potato/tap/restage
open $(brew --prefix restage)/restage.app
```

<details>
<summary>Homebrew가 없다면</summary>

```bash
curl -fsSL https://raw.githubusercontent.com/chakki-the-potato/restage/main/install.sh | bash
```

</details>

이 둘은 소스를 받아 이 컴퓨터에서 빌드하므로 Xcode 명령줄 도구가 더 필요하다. 없으면 설치
스크립트가 안내한다. 직접 빌드한 앱도 Gatekeeper가 막지 않는다.

> [!IMPORTANT]
> 창을 옮기려면 **접근성** 권한이 필요하다. 앱을 처음 열면 안내가 뜬다. 직접 켜려면 시스템
> 설정 → 개인정보 보호 및 보안 → 손쉬운 사용에서 **restage**를 켠다.
>
> 터미널에서 쓸 때 승인 대상은 *명령을 실행한 터미널 앱*이다. iTerm에서 실행한다면 iTerm을
> 켜고, 켠 뒤 터미널을 완전히 종료했다 다시 연다.

## 첫 워크스페이스

창을 원하는 대로 배치해 두고 명령 하나면 된다.

```console
$ restage new dev
```

지금 열린 창을 읽어 이렇게 보여준다.

```
현재 창 배치를 읽었습니다.

  내장 화면
    1. Safari · 문서       왼쪽 절반   탭 2개
    2. Safari · 메일       오른쪽 절반
  가로 모니터
    3. iTerm               좌하?       [다른 데스크탑]

  ? 는 자리가 애매하다는 뜻입니다. 번호를 눌러 직접 고르세요.
[Enter] 저장   [숫자] 자리 바꾸기   [-숫자] 제외   [+] 앱 추가   [w] 웹 추가   [q] 취소
```

Enter를 누르면 `~/.config/restage/dev.yaml`이 만들어진다. 그다음부터는 `restage open dev`로
다시 불러온다.

워크스페이스는 화면 구성마다 배치를 하나씩 가진다. 화면 구성은 켜져 있는 화면의 개수와
종류(내장 화면 `L`, 가로 모니터 `H`, 세로 모니터 `V`)다. 저장하면 지금 화면 구성의 배치로
들어가고 다른 구성에 저장해 둔 배치는 그대로 남는다. 내장 화면이 있는 구성에서 저장하면
모니터를 빼서 생기는 작은 구성도 모두 함께 된다. `L+H+V`에서 저장하면 `L+H`, `L+V`, `L`도
열린다. 이 자동 배치는 파일을 읽을 때 만들어지고 파일에 쓰지 않으며, 직접 저장한 배치가 항상
우선한다. 빠진 모니터의 창은 남은 화면 중 같은 종류에서 가장 넓은 화면, 없으면 가장 넓은
모니터, 그것도 없으면 내장 화면으로 가고 화면 안 위치는 그대로다. 덮개를 닫았는데 그 구성에
저장한 배치가 없으면 덮개를 연 구성의 배치에서 내장 화면의 창을 가장 넓은 가로 모니터로 옮겨
쓴다(가로 모니터 하나만 있으면 `L` 배치를 쓴다). 실행하면 지금 구성의 배치가 열린다. 없으면
그렇다고 알리고 지금 화면을 저장하라고 안내한다. 카드에는 배치마다 칩이 있다. 지금 구성의
칩은 실행하고 다른 칩은 담긴 내용을 보여 준다. `restage list`는 워크스페이스마다 열리는 구성을
보여 주고 자동 배치를 표시한다. 저장할 때는 이 구성에 배치가 이미 있을 때만 바꿀지 묻는다.

메뉴바의 **현재 창 배치로 새로 만들기**는 창을 체크박스 목록으로 보여 주고, 브라우저는 탭마다
체크박스가 있다. 그 구성에 직접 저장한 배치가 없으면 모두 체크된 채 시작하고, 다시 저장할
때는 그 배치에 든 것만 체크된 채 시작한다. 최소화한 창과 숨긴 앱의 창도 목록에 보이며, 배치에
이미 든 것만 체크된 채 시작하고 저장된 자리를 유지한다. 다른 데스크탑의 창과 전체화면 창에는
표시가 붙는다. 배치에 들어 있는데 지금 닫혀 있는 항목은 '닫혀 있음'으로 체크된 채 보이고,
체크를 두면 자리를 유지한다. Chrome 계열 브라우저의 비공개 창은 빠지고, Safari의 비공개 창은
구분하지 못한다. 지금 구성의 칩을 오른쪽 클릭해 **현재 배치로 업데이트**를 고르면 그 배치로
같은 목록이 열린다. 다시 저장하며 새 앱을 넣으면 직접 저장한 다른 배치에도 같은 종류의 화면에
들어가고, 앱을 빼면 다른 배치에서도 뺄지 고르지 않는 한 이 배치에서만 빠진다. 목록이 열린
동안 화면이 바뀌면 5초 동안 안정될 때까지 저장할 수 없고, 그때 구성이 달라졌으면 저장하지
않고 목록을 닫는다. `restage new`도 같은 체크 상태에서 시작한다.

아무 칩이나 오른쪽 클릭해 **편집**을 고르면 그 배치를 손으로 고칠 수 있다. 창을 다른 자리나
다른 화면으로 드래그하면 화면에 대한 크기 비율이 유지되고, **칸에 맞추기**를 켜면 반쪽이나
4분의 1 칸에 붙는다. 창을 오른쪽 클릭하면 뺄 수 있다. 새 앱과 창은 저장이나 업데이트로만
더한다. 바꾼 것이 있는 채로 **완료**를 눌러야 편집으로 친다. 자동 배치나 덮개 닫힘 배치를
편집하면 그 구성에 직접 저장한 배치가 되고, 원래 배치는 그대로 남는다. **버전 지우기…**는
직접 저장한 배치를 지우며, 자동 배치와 덮개 닫힘 배치는 지울 수 없다. 확인 창은 그 자리에
무엇이 오는지, 어떤 다른 배치가 다시 만들어지거나 사라지는지 알려 준다. 워크스페이스를
지우면 모든 배치와 단축키가 지워지고 열려 있는 창은 그대로 둔다. 그 워크스페이스가 실행
중일 때는 둘 다 지울 수 없다.

<img src="docs/images/editor-light.png" width="460" alt="창 목록을 보여주는 편집기. 같은 앱은 번호가 붙고 주소 없는 브라우저는 표시된다">

## 메뉴바

카드를 누르면 실행된다. 카드는 그 안에 무엇이 들었는지 보여준다. 실제 앱 아이콘을 세 개까지
겹쳐 놓고 넘으면 `+2`로 세며, 이름 아래에 배치 모양을 그린다. 마우스를 올리면 편집과 더보기가
나오고, 원하는 키 조합을 누르면 그 카드의 단축키가 된다.

패널 왼쪽 아래의 **열린 창 닫기**를 누르면 지금 열린 창이 앱별로 모두 체크된 채 나온다. 남길
창만 체크를 풀고 닫기를 누른다. 한 앱의 창이 전부 체크돼 있으면 그 앱이 종료되고, 일부만
체크돼 있으면 그 창만 닫힌다. 저장하지 않은 작업이 있는 앱은 닫기 전에 직접 묻고, 강제
종료는 하지 않는다.

카드마다 **화면이 바뀌면 자동 배치** 스위치가 있고, 켤 수 있는 카드는 하나뿐이다. 화면을
꽂거나 빼고 덮개를 열고 닫은 뒤 화면이 5초 동안 그대로면, 그 세팅이 이미 열려 있는 창을 새
화면 구성의 배치로 옮긴다. 앱 실행, 탭 열기는 하지 않고 최소화·숨긴 창과 전체화면 창은 그대로
둔다. 12시간 안에 쓴 세팅이면 바로 옮기고, 아니면 "배치를 적용할까요?" 알림으로 먼저 묻는다.
한 번도 쓰지 않은 세팅은 아무것도 하지 않는다. 옮긴 뒤에는 10분 동안, 화면이 다시 바뀌거나
어느 세팅이든 실행·저장하기 전까지 알림과 카드에 되돌리기가 남는다. 화면이 잠겼거나 잠든 동안,
restage를 켠 뒤 30초 동안은 옮기지 않는다. 처음 만든 세팅은 스위치가 켜진 채로 시작한다.

자동 배치는 사용자와 다투지 않는다. 옮긴 뒤 1분 안에 바로 전 화면 구성으로 돌아가거나, 그 세팅이
처음 보는 화면이 끼어 있으면(실행, 저장, 알림 적용 때 연결된 화면을 기억한다) 옮기지 않고 묻는다.
미러링을 켜고 끈 것으로는 옮기지 않는다. 마우스 버튼을 누르고 있으면 놓은 뒤 1초 뒤에 옮긴다.
떠난 지 12시간 안에 전에 쓰던 화면 구성으로 돌아오면 떠나기 직전 창 위치로 돌려놓는다. 화면
구성은 그대로인데 macOS가 창을 한쪽으로 모았으면 새 되돌리기 없이 원래 자리로 돌려놓는다.

톱니에는 로그인 시 자동 실행, 화면 모드, 순환 단축키, 업데이트 확인, config 폴더 열기,
종료가 있다.

## 자세히

<details>
<summary><b>config 형식</b></summary>

config는 `~/.config/restage/<이름>.yaml`에 둔다. `examples/`에 단일 화면, 브라우저 탭,
듀얼 모니터 예시가 있다.

```yaml
format: 2                 # 필수. 없으면 이전 restage로 저장된 파일이다
workspace: dev            # 필수. 워크스페이스 이름
hideOthers: false         # 선택. 실행할 때 여기 없는 앱을 숨긴다
autoArrange: false        # 선택. 화면이 바뀌면 열려 있는 창을 옮긴다
createdAt: 2026-12-20T09:00:00Z  # 세팅을 만들 때 적힌다
hotkey: "ctrl+alt+cmd+1"  # 선택. 메뉴바 실행 중에만 동작

versions:
  - configuration: L+H    # 필수. 화면 구성마다 배치 하나
    editedAt: 2026-12-20T09:00:00Z
    uncheckedApps: [slack] # 저장할 때 적힌다. 체크하지 않은 앱으로, 다른 버전에서 더해도 여기엔 넣지 않는다
    screens:
      - kind: L           # L | H | V
        area: [1512, 982] # 화면 크기(포인트)
        center: [756, 491]
        mode: desktop     # desktop | fullscreen. 기본값 desktop
        anchor: cursor    # 선택. 이 화면 처리 후 포커스할 앱
        items:
          - {type: app, app: cursor, cell: left-half}
          - {type: app, app: iterm,  cell: right-half}
          - {type: app, app: notes,  frame: [0.1, 0.2, 0.6, 0.5]}

      - kind: H
        area: [2560, 1440]
        center: [2792, -229]
        items:
          - type: browser
            app: safari
            window: existing  # existing | separate | shared. 기본값 existing
            cell: full        # 선택. cell과 frame이 모두 없으면 창 크기를 건드리지 않는다
            tabs:
              - https://example.com
              - https://example.org

  - configuration: L
    editedAt: 2026-12-19T18:30:00Z
    screens:
      - kind: L
        area: [1512, 982]
        center: [756, 491]
        items:
          - {type: app, app: cursor, cell: full}
```

**configuration** — 배치가 속한 화면 구성. 켜져 있는 화면의 종류를 `L`, `H`, `V` 순서로 정렬해
`+`로 잇는다. 예: `L+H+V`, `H+V`, `L`. `L`은 내장 화면이고, 덮개를 닫으면 `L`이 없다. 외부
화면은 너비가 높이 이상이면 `H`, 아니면 `V`다. 미러링으로 묶인 화면은 하나로 센다. 구성마다
한 번만 적고, 그 `screens`의 종류는 구성과 같아야 한다. 인치는 따지지 않는다. 노트북 화면은
노트북 화면과 짝짓고, 외부 화면은 방향별로 큰 화면부터(넓이 차이가 2% 이내면 같은 크기),
그다음 왼쪽에서 오른쪽, 위에서 아래 순서로 짝짓는다. 저장된 화면과 지금 화면의 같은 크기 묶음
모양이 다르면 그 방향은 왼쪽에서 오른쪽, 위에서 아래 순서로만 짝짓는다.

**area**, **center** — 저장할 때의 화면 크기(포인트)와 전역 좌표의 화면 중심.

**cell** — `full`, `left-half`, `right-half`, `top-half`, `bottom-half`,
`q1`~`q4`, `third-1`~`third-3`, `center`. 사분면은 읽는 순서다. `q1` 좌상, `q2` 우상,
`q3` 좌하, `q4` 우하. 3분할은 왼쪽부터 세로 열이다. `center`는 `frame`의 크기를 유지한다.
`cell`과 `frame`이 모두 없으면 `type: app`은 `full`이고, `type: browser`는 창 크기를 건드리지
않는다.

**frame** — 화면의 쓸 수 있는 영역(메뉴 막대와 Dock 제외)에 대한 비율 `[x, y, 너비, 높이]`.
왼쪽 위 모서리가 기준이다. 창이 어떤 칸과도 3% 이내로 맞지 않으면 `frame`으로 저장해서, 크기가
다른 화면에서도 같은 비율을 차지한다.

`format: 2`가 없는, 이전 restage로 저장된 파일은 오류로 보인다. 앱을 열어 두고 같은 이름으로
다시 저장하면 된다. 이전 파일은 백업으로 옮겨진다.

**hideOthers** — 켜지 않으면 꺼져 있다. 켜면 워크스페이스를 실행한 뒤 파일에 없는 앱을 전부
숨겨서 화면에 선언한 것만 남긴다. 종료하지 않고 닫지도 않는다. Finder와 백그라운드 앱은
건드리지 않고, 숨긴 앱은 누르면 바로 돌아온다. 몇 개를 숨겼는지, 어떤 앱인지 보고에 적힌다.

**autoArrange** — 많아야 한 세팅만 `true`다. 화면이 바뀌면 열려 있는 창을 다시 배치하는
세팅이다(메뉴바 참고). 한 세팅에서 켜면 다른 세팅은 꺼진다. 그 세팅을 지우면 남은 세팅 중
`createdAt`이 가장 이른 세팅으로 넘어간다.

**createdAt** — 세팅을 처음 저장한 때다. `autoArrange`를 넘겨받을 세팅을 정할 때만 쓰고,
없는 세팅은 맨 뒤로 간다.

**전체 화면** — 자리 대신 고르면 그 앱만 전용 데스크탑으로 보낸다. 창 메뉴의 "전체 화면"과
같다.

```yaml
- {type: app, app: Cursor, cell: full, fullscreen: true}
```

전체화면 항목은 적힌 순서대로 하나씩 열려서, 새 Space가 기존 것들 뒤에 그 순서대로
줄을 선다. 하나를 열 때마다 실행을 시작한 데스크탑으로 돌아와서 다음 창을 연다. 전체화면 창을 보고 있을 때
실행했으면 그 화면의 첫 번째 데스크탑을 대신 쓴다. 창이 다른 데스크탑에 있고 제목이나 탭으로
알아볼 수 있으면 그 데스크탑으로 가서 전체화면으로 만든다. 배치에 든
창이 이미 전체화면인데 순서가 다르면 전체화면을 풀었다가 다시 열어 제자리에 오게 한다. 배치에
없는 전체화면 창은 건드리지 않고, 순서는 화면마다 따로 맞춘다. 브라우저 창은 탭과 창에 보이는
제목으로 알아보는데, 여기에는 화면 기록 권한이 필요하다. 두 창의 제목이 같으면 구분할 수 없어서
지금 순서를 그대로 둔다. 저장할 때는 전체화면 창을
Mission Control 순서대로 담는다. 시스템 설정의 "최근 사용 내역에 따라 Space 자동 재정렬"이
켜져 있으면 macOS가 순서를 다시 섞으므로, 순서를 유지하려면 꺼둔다.

Split View, 즉 두 앱이 한 전체화면 Space를 나눠 쓰는 상태는 전체화면 항목 두 개로 저장된다.
config에 "이 둘이 한 Space를 나눈다"고 적을 방법이 없기 때문이다. 워크스페이스를 열면 각각
전용 전체화면이 된다. 이미 제자리에 있는 Split View는 그대로 두고, 순서를 바꿔야 하면 두 창을
모두 꺼내 각각 전용 전체화면으로 만든다. 저장할 때 그 사실을 알려준다.

**창이 여러 개인 앱** — `title`로 어느 창을 옮길지 지정한다. 제목의 일부면 된다. 없으면 아직
다른 항목이 잡지 않은 창 중 가장 최근 활성 창을 고르므로, 같은 앱을 두 번 적으면 서로 다른
창 두 개가 배치된다.

```yaml
items:
  - {type: app, app: safari, cell: left-half,  title: 시작 페이지}
  - {type: app, app: safari, cell: right-half, title: 작업}
```

**창마다 프로젝트 하나** — `open`에 앱으로 열 폴더를 적으면 폴더 이름이 찾을 제목이 된다.
그 이름이 붙은 창이 어느 데스크탑에든, 전체화면이든 아니든 이미 있으면 그대로 쓰고, 없으면
폴더를 열어 새 창을 배치한다. 워크스페이스를 두 번 열어도 창이 하나 더 생기지 않는다.
Cursor 같은 편집기는 마지막 창이 전체화면이면 새 창도 바로 전체화면으로 여는데, 그 경우도
알아보고 완료로 친다. 다른 데스크탑의 창 제목을 읽으려면 restage에 화면 기록 권한이 필요하다.
없으면 폴더는 열리지만 다른 데스크탑에 이미 있는 창은 알아보지 못한다.

```yaml
items:
  - {type: app, app: Cursor, open: ~/code/api,  fullscreen: true}
  - {type: app, app: Cursor, open: ~/code/web,  fullscreen: true}
```

**브라우저 창** — 기본값 `window: existing`과 `separate`는 저장된 브라우저 창을 지금 열린
같은 브라우저 창과 1:1로 짝짓는다. 겹치는 탭이 많은 쌍부터 정한다. 짝지어진 창에는 없는 탭만
열고, 겹치는 탭이 하나도 없는 저장 창은 새 창으로 만든다. 다만 그 탭이 모두 다른 창에 이미 있으면
새 창을 만들지 않고 그 줄에 이미 열려 있다고 표시한다. 다른 창에 있는 탭은 그 자리에 둔다.
지원하는 브라우저 중 페이지를 잃지 않고 탭을 옮길 수 있는 것이 없기 때문이다. 탭은 절대 닫지 않는다. `shared`는 짝이 없을 때 앞 창을 쓴다. 저장된 `profile`이 있으면
이 모든 일을 그 크로미엄 프로필 안에서만 하고, 프로필이 없어졌으면 그 줄은 실패한다.
탭이 전부 빈 페이지인 창 — 브라우저가 켜지며 여는 시작 창 — 은 버리지 않고 재활용하므로,
브라우저를 새로 띄워도 빈 창이 남지 않는다.

탭이 이미 열려 있는지는 주소로 판단한다. `www.`, `http`와 `https` 차이, 끝의 `/`, `?` 뒤
이름의 순서, 열린 탭에만 있는 이름, `utm_*`·`fbclid`·YouTube의 `t` 같은 추적용 이름, `#` 뒤는
무시한다. 단 `#/inbox`처럼 경로 역할을 하는 `#` 뒤는 비교한다. restage가 연 탭이 다른 주소로
넘어가면 도착한 주소를 `~/Library/Application Support/restage/state.json`에 기억해 두고, 다음
실행에서 다시 열지 않는다. restage가 브라우저를 직접 띄웠으면 창 수와 탭 수가 3초간 변하지
않을 때까지(최대 30초) 기다린 뒤 없는 탭을 판단한다.

**백업** — 워크스페이스 파일을 덮어쓰거나 단축키를 바꾸거나 삭제하기 직전에, 이전 내용이
`~/.config/restage/.backups/`에 복사되고 워크스페이스마다 최신 10벌이 유지된다. 패널에서
삭제하면 지금처럼 휴지통으로도 이동한다.

**앱 이름** — 설치된 앱이면 무엇이든 되고, Finder에 보이는 이름을 그대로 적는다. 대소문자를
가리지 않고 짧은 이름도 알아듣는다. `chrome`은 Google Chrome을, `edge`는 Microsoft Edge를
가리킨다. 정확히 일치하는 이름이 있으면 항상 그쪽이 이긴다. 이름이 여럿에 걸리면 후보를
알려주고 멈추며, 없는 이름이면 비슷한 것을 제안한다.

</details>

<details>
<summary><b>저장할 때 잡히는 것</b></summary>

- 브라우저는 **열려 있는 탭까지 함께 담는다.** 시작 페이지나 새 탭은 담지 않는다
- 자리가 애매하면 `?`가 붙는다. **조용히 추측하지 않는다**
- 같은 앱의 창 여러 개도 전부 담는다. 제목이 다른 것은 제목으로, 나머지는 순서대로 자리를
  잡으며 `Cursor 1`, `Cursor 2`로 보인다
- 시작 페이지뿐인 브라우저는 주소 없이 담긴다. 편집에서 주소 수를 눌러 넣는다
- 안 켜둔 앱은 `+`로, 지금 안 열려 있는 URL은 `w`로 추가한다

메뉴바 편집기에서는 창 이름을 누르면 그 창이 앞으로 와서 어느 것인지 알 수 있고, **웹**을
고르면 붙여 넣은 주소로 브라우저를 더한다.

</details>

<details>
<summary><b>메뉴바 자세히</b></summary>

| | |
|---|---|
| **마우스를 올리면** | 단축키 칩이 사라지고 편집과 더보기가 들어온다 |
| **단축키** | 원하는 조합을 그냥 누른다. config의 `hotkey` 줄만 바뀐다 |
| **실행 중** | 어느 앱을 여는 중인지 보이고 항목마다 체크된다 |
| **다 끝나면** | 문제가 없으면 완료 문구 뒤 목록이 사라진다 |
| **실패하면** | 항목별 결과와 다시 시도, 이대로 쓰기가 남는다 |
| **다른 세팅** | 실행 중에 누르면 지금 실행을 멈추고 그 세팅을 실행한다 |
| **화면이 바뀌면** | 실행을 멈추고 5초 동안 안정된 뒤 처음부터 다시 실행한다 |
| **잠금이나 잠자기** | 실행을 멈추고 다시 시도를 남긴다 |
| **없는 앱** | 점선 표시와 함께 사유가 붙는다 |

**순환 단축키**는 키 하나로 다음 워크스페이스로 넘어간다. 순서는 목록에 보이는 그대로다.
마지막으로 연 것은 앱이 기억하고 config 파일에는 남기지 않는다. 그 카드에는 점이 붙는다.

**언어와 화면 모드**는 기본이 시스템을 따른다. 목록 아래에 **한국어 · English**가 있고,
톱니의 **화면 모드**는 시스템 설정 · 라이트 · 다크 중 고른다. 어느 쪽이든 바로 바뀐다.
패널을 띄워 둔 채 바꿔도 그 자리에서 바뀐다.

**업데이트**는 **업데이트 확인**을 누를 때만 GitHub에 물어본다. 주기적으로 확인하지 않는다.
이 도구를 쓰는 데 네트워크가 필요 없어야 하기 때문이다. 새 버전이 있으면 받는 방법을
알려준다. Homebrew로 설치했으면 그 명령을, 아니면 릴리스 페이지를 안내한다.

</details>

<details>
<summary><b>명령과 결과</b></summary>

```bash
restage new dev               # 현재 창 배치로 새로 만들기
restage open dev              # 이름으로
restage open ./my.yaml        # 경로로
restage list                  # 등록된 워크스페이스
restage menubar               # 메뉴바 실행
restage --version             # 버전
restage --help                # 사용법
```

`restage open`은 결과를 표로 출력한다.

```
SCREEN   APP      RESULT            EXPECTED         ACTUAL           NOTE
L        safari   placed            0,33 864x1027    0,33 864x1027
L        notion   alreadySatisfied  864,33 864x1027  -                이미 목표 상태
```

| 결과 | 의미 |
|---|---|
| `placed` | 배치했다 |
| `alreadySatisfied` | 이미 목표 상태여서 건드리지 않았다 |
| `constrained` | 앱이 막았다. 최소 크기, 크기 고정, 전체화면 미지원 |
| `unreachable` | 창이 다른 Space에 있어 접근할 수 없다 |
| `failed` | 그 외 실패 |
| `skipped` | 건너뛴 화면이나 미지원 기능 |

한 항목이 실패해도 나머지는 계속 진행하고, 마지막에 실패 목록을 사유와 함께 보고한다.

</details>

<details>
<summary><b>알려진 한계</b></summary>

macOS가 허용하지 않아 생기는 제약이 대부분이다.

**특정 데스크탑(Space)에 배치할 수 없다.** 공개 API가 없다. 대신 `mode: fullscreen`을 쓰면
macOS가 전용 Space를 만들어 준다.

**전체화면 해제는 창에 닿을 수 있을 때만 된다.** 접근성으로 전체화면 속성을 끌 수 있고
restage는 배치 전에 그렇게 한다. 다만 전체화면 앱의 창은 전용 Space에 있어서, 다른 곳에서는
접근성이 그 창을 아예 보지 못한다. 끌 대상이 없는 것이다. restage가 그 Space까지 따라가
보고, 그래도 안 되면 `ctrl+cmd+F`로 직접 해제해야 한다.

**아예 전체화면이 안 되는 창도 있다.** TextEdit의 문서 창이 그렇다. 접근성이 전체화면 속성을
설정 불가로 보고하고, 창 버튼을 하나도 내보이지 않으며, 자기 메뉴의 보기 > 전체 화면 시작도
비활성으로 둔다. 그런 창에 `fullscreen: true`를 주면 `constrained`로 보고하고 창은 그대로 둔다.

**다른 데스크탑이나 전체화면에 있는 창은 그대로 둔다.** 창을 다른 데스크탑으로 옮기는 것은
공개 API로도 비공개 API로도 되지 않는다. 창 서버의 비공개 함수를 직접 불러 확인했고, 다른 앱의
창에는 조용히 무시된다. yabai 같은 도구가 SIP 부분 해제를 요구하는 이유다. 실행 중에 화면을
그쪽으로 보내 쫓아가지도 않는다. 그런 항목은 "다른 데스크탑"이나 "전체화면"으로 표시하고 실패로
치지 않는다. 잰 기록은 [findings](docs/findings.md#spaces)에 있다.

**일부 앱은 최소 크기를 강제한다.** Xcode는 너비 940, KakaoTalk은 높이 640 아래로 줄지 않는다.
`constrained`로 보고된다.

**브라우저 탭 순서는 첫 실행에만 정확하다.** 이후 추가되는 탭은 창 끝에 붙는다. 순서를
보장하려면 기존 탭을 닫아야 하는데 사용자 작업을 지우게 되므로 그렇게 하지 않는다.

**Firefox 계열은 탭을 다룰 수 없다.** 탭 제어 어휘를 외부에 열어두지 않는다. 창 배치는 되지만
`tabs`는 실패로 보고한다. Safari와 Chromium 계열(Chrome, Edge, Brave, Arc, Whale, Vivaldi)은
같은 경로로 동작한다. **Safari, Chrome, Brave 세 가지로 검증했고** 나머지는 같은 코드를 타지만
확인하지 않았다. 탭 제어에는 Apple Events 권한이 대상 앱별로 최초 1회 필요하다.

**화면이 잠겨 있으면 동작하지 않는다.** 잠긴 상태에서는 접근성 API가 창을 조회하지 못한다.
restage가 이를 감지해 사유를 밝히고 멈춘다.

</details>

<details>
<summary><b>개발</b></summary>

```bash
swift build
swift test        # 294개
```

실행 중인 앱을 대상으로 배치 성공률을 측정한다.

```bash
restage probe --slot left-half
```

기본값은 아무 앱도 종료하지 않는다. 콜드 스타트까지 보려면 `--cold`를 준다. 대상 앱을 **강제
종료하므로** `--app`으로 하나만 지정해야 하고, 실행 전에 확인을 받는다.

화면도 화면 기록 권한도 없이 패널을 PNG로 그려 볼 수 있다.

```bash
RESTAGE_SNAPSHOT_DIR=/tmp/shots swift test --filter renderPanel
```

```
Sources/RestageKit/         OS에 의존하지 않는 스키마·검증·좌표 계산과 번역 문구
Sources/RestageKitDarwin/   AX·AppKit·AppleScript 구현
Sources/restage/            CLI와 메뉴바
Sources/RestageBrand/       앱·메뉴바·패널 아이콘의 도형 정의
Sources/restage-icon/       .iconset을 굽는 빌드 도구
docs/superpowers/           설계 스펙과 검증 기록
```

`docs/`는 왜 그렇게 만들었는지와 macOS가 실제로 어떻게 동작하는지를 적어둔 것이다. 사용
설명서가 아니라, 같은 문제를 겪는 사람에게 참고가 될 수 있는 기록이다.
[findings.md](docs/findings.md)가 요약본이다. 실제 기계에서 재본 것들 중 코드를 읽어서는
알 수 없는 것만 모았다.

</details>

## 라이선스

MIT. [LICENSE](LICENSE) 참조.
