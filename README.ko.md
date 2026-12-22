<div align="center">

<img src="docs/images/app-icon.png" width="96" alt="restage 앱 아이콘">

# restage

**미리 선언한 앱과 창 배치를 한 번에 되돌리는 macOS 도구.**

[![ci](https://github.com/chakki-the-potato/restage/actions/workflows/ci.yml/badge.svg)](https://github.com/chakki-the-potato/restage/actions/workflows/ci.yml)
[![release](https://img.shields.io/github/v/release/chakki-the-potato/restage?color=2F81F7)](https://github.com/chakki-the-potato/restage/releases/latest)
[![macOS](https://img.shields.io/badge/macOS-13%2B-6E7681)](https://www.apple.com/macos/)
[![license](https://img.shields.io/badge/license-MIT-6E7681)](LICENSE)

<br>

<a href="https://github.com/chakki-the-potato/restage/releases/latest/download/restage.dmg">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/download-ko-dark.png">
    <img src="docs/images/download-ko-light.png" height="48" alt="macOS용 다운로드 (restage.dmg)">
  </picture>
</a>

<sub>macOS 13 이상 · Apple 서명 및 공증 완료 · 오픈소스</sub>

<br>

[English](README.md) · **한국어**

<br>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/demo-dark.webp">
  <img src="docs/images/demo-light.webp" width="760" alt="restage 시연: 빈 바탕화면에서 앱과 브라우저 탭을 실행해 배치하고, 흐트러진 창을 단축키 한 번으로 다시 정렬합니다">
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

앱이 뜨고, 창이 적어 둔 자리에 놓이고, 브라우저 탭이 열린다. 터미널 명령, 전역 단축키,
메뉴바 클릭 중 편한 방식으로 실행하면 된다.

---

## 세 가지 약속

- **좌표를 저장하지 않는다.** 자리는 `left-half` 같은 이름이고 실행 시점의 화면으로 계산한다.
  모니터가 바뀌어도 파일은 그대로 쓴다.
- **이미 맞으면 건드리지 않는다.** 두 번 실행해도 두 번째에는 아무것도 움직이지 않는다.
- **선언하지 않은 것은 손대지 않는다.** 파일에 없는 앱은 숨기지도 종료하지도 않고, 이미 열린
  탭은 닫지 않고 없는 것만 추가한다. 유일한 예외가 `hideOthers`이고, 직접 켜야 동작한다.

---

## 설치

### 방법 1 — 직접 다운로드 (권장)

<a href="https://github.com/chakki-the-potato/restage/releases/latest/download/restage.dmg">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/download-ko-dark.png">
    <img src="docs/images/download-ko-light.png" height="42" alt="macOS용 다운로드 (restage.dmg)">
  </picture>
</a>

`restage.dmg`를 열고 **restage**를 **응용 프로그램** 폴더로 끌어다 놓는다. Apple의 서명과
공증을 받은 앱이라 Gatekeeper 경고 없이 바로 열린다. macOS 13 이상이 필요하다.

### 방법 2 — Homebrew

```bash
brew install chakki-the-potato/tap/restage
open $(brew --prefix restage)/restage.app
```

<details>
<summary>Homebrew 없이 소스에서 설치</summary>

```bash
curl -fsSL https://raw.githubusercontent.com/chakki-the-potato/restage/main/install.sh | bash
```

Homebrew와 `install.sh`는 이 Mac에서 소스로부터 빌드하므로 Xcode 명령줄 도구가 필요하다.
없으면 설치 스크립트가 안내한다.

</details>

> [!IMPORTANT]
> 창을 옮기려면 **접근성(손쉬운 사용)** 권한이 필요하다.
> - **앱 실행**: 처음 열 때 안내가 뜨며, *시스템 설정 → 개인정보 보호 및 보안 → 손쉬운 사용*에서
>   **restage**를 직접 켤 수 있다.
> - **터미널 실행**: 승인 대상은 *명령을 실행한 터미널 앱*(예: iTerm, 터미널)이다. 켠 뒤
>   터미널을 완전히 종료했다 다시 연다.

---

## 사용 방법

### 1. 현재 창 배치 저장하기

창을 원하는 대로 배치해 두고 메뉴바에서 **현재 창 배치로 새로 만들기**를 누르거나, 터미널에서
실행한다.

```console
$ restage new dev
```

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

Enter를 누르면 `~/.config/restage/dev.yaml`이 저장되고, 그다음부터는 `restage open dev`나
카드 클릭으로 바로 되돌릴 수 있다.

- **체크리스트로 선택 저장**: 메뉴바에서는 열려 있는 창과 브라우저 탭마다 체크박스가 나온다.
  최소화·숨긴 창과 지금 닫혀 있는 항목도 체크를 두면 저장된 자리를 유지한다.
- **빠른 업데이트**: 지금 화면 구성의 칩을 오른쪽 클릭해 **현재 배치로 업데이트**를 누르면
  그 배치를 바로 갱신한다.

<details>
<summary>저장 규칙과 예외 상황 자세히 보기</summary>

- 그 화면 구성에 직접 저장한 배치가 아직 없으면 모두 체크된 채 시작하고, 다시 저장할 때는
  그 배치에 든 것만 체크된 채 시작한다.
- 다른 데스크탑의 창과 전체화면 창에는 표시가 붙는다.
- Chrome 계열 브라우저의 비공개 창은 제외되며, Safari 비공개 창은 macOS에서 구분할 수 없다.
- 다시 저장하며 새 앱을 넣으면 직접 저장한 다른 배치에도 같은 종류의 화면에 들어가고, 앱을
  빼면 다른 배치에서도 뺄지 고르지 않는 한 이 배치에서만 빠진다.
- 목록이 열린 동안 화면이 바뀌면 5초 동안 안정될 때까지 저장을 기다리며, 구성이 달라졌으면
  저장하지 않고 목록을 닫는다.
- CLI의 `restage new`도 같은 체크 상태에서 시작한다.

</details>

### 2. 멀티 모니터 구성 (자동 대응)

워크스페이스는 켜져 있는 화면 조합마다 배치를 하나씩 가진다.

| 기호 | 화면 종류 |
|:---:|---|
| `L` | 내장 화면 (노트북) |
| `H` | 외부 가로 모니터 |
| `V` | 외부 세로 모니터 |

- **구성별 독립 저장**: 지금 화면 구성의 배치만 저장하고 다른 구성의 배치는 그대로 둔다.
- **모니터를 빼도 자동 동작**: `L`이 포함된 구성(예: `L+H+V`)을 저장하면 모니터를 뺐을 때
  생기는 작은 구성(`L+H`, `L+V`, `L`)도 자동으로 열린다. 자동 배치는 읽을 때 계산되며,
  직접 저장한 배치가 항상 우선한다.
- **덮개 닫힘(클램쉘) 대응**: 덮개를 닫은 구성에 저장된 배치가 없으면, 덮개를 연 구성에서
  내장 화면의 창을 가장 넓은 가로 모니터로 옮겨 쓴다(가로 모니터 하나만 있으면 `L` 배치 사용).
- **배치 칩**: 카드에는 구성마다 칩이 표시된다. 지금 구성의 칩을 누르면 실행되고, 다른 칩을
  누르면 담긴 내용을 본다. `restage list`에서도 자동 배치가 표시된다.

<details>
<summary>빠진 모니터의 창이 옮겨지는 규칙</summary>

빠진 모니터의 창은 남은 화면 중 같은 종류에서 가장 넓은 화면 → 가장 넓은 외부 모니터 →
내장 화면 순서로 이동하며 화면 안 위치는 그대로 유지된다. 지금 구성에 쓸 배치가 없으면
그렇다고 알리고 지금 화면을 저장하라고 안내한다. 저장할 때는 이 구성에 이미 배치가 있을
때만 덮어쓸지 묻는다.

</details>

### 3. 눈으로 보며 편집하기

아무 배치 칩이나 오른쪽 클릭해 **편집**을 누르면 창 자리를 손으로 조정할 수 있다.

- **드래그 이동**: 창을 다른 자리나 다른 화면으로 옮기면 화면 대비 크기 비율이 유지된다.
- **칸에 맞추기**: 체크하면 반쪽·4분의 1 칸에 딱 붙고, 창을 오른쪽 클릭하면 제외할 수 있다.
- **자동 배치 커스텀화**: 자동 배치나 덮개 닫힘 배치를 편집해 **완료**하면 그 구성의 직접
  저장 배치로 바뀌고 원래 배치는 유지된다. **버전 지우기…**는 직접 저장한 배치를 지우며
  대신 적용될 배치를 미리 안내한다.

<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/editor-dark.png">
  <img src="docs/images/editor-light.png" width="480" alt="창 목록과 자리를 보여주는 restage 편집기">
</picture>

</div>

---

## 메뉴바

<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/panel-dark.png">
  <img src="docs/images/panel-light.png" width="340" alt="워크스페이스 셋이 담긴 restage 패널">
</picture>

</div>

### 워크스페이스 카드
카드를 누르면 바로 실행된다. 실제 앱 아이콘을 세 개까지 겹쳐 보여주고(넘으면 `+N`), 이름
아래에 배치 모양을 그려준다. 마우스를 올리면 **편집**과 **더보기**가 나오며, 카드마다
단축키를 지정할 수 있다.

### 화면이 바뀌면 자동 배치
카드 하나에 **화면이 바뀌면 자동 배치** 스위치를 켜 두면 모니터를 꽂고 뺄 때마다 창을
자동으로 정리한다.

- **5초 안정화 후 이동**: 모니터를 연결·해제하거나 덮개를 열고 닫은 뒤 5초간 유지되면
  이미 열려 있는 창만 새 구성의 배치로 옮긴다.
- **작업 방해 없음**: 앱을 새로 띄우거나 탭을 열지 않고, 최소화·숨긴 창과 전체화면 창은
  그대로 둔다.
- **10분간 되돌리기**: 자동 배치 후 10분 동안 알림과 카드에 **되돌리기**가 남는다.

<details>
<summary>자동 배치 안전 규칙 자세히 보기</summary>

- 12시간 안에 쓴 세팅이면 바로 옮기고, 아니면 **"배치를 적용할까요?"** 알림으로 먼저 묻는다.
  한 번도 쓰지 않은 세팅은 아무것도 하지 않는다.
- 옮긴 뒤 1분 안에 이전 구성으로 돌아가거나, 처음 보는 모니터가 연결되면 옮기지 않고 묻는다.
- 떠난 지 12시간 안에 이전 구성으로 돌아오면 떠나기 직전 창 위치로 되돌린다.
- 화면 잠금·잠자기 상태, restage 실행 후 30초, 미러링 전환, 마우스 드래그 중(놓은 뒤 1초 대기)에는
  움직이지 않는다.
- 구성은 그대로인데 macOS가 창을 한쪽으로 모았으면 새 되돌리기 없이 원래 자리로 돌려놓는다.
- 처음 만든 세팅은 스위치가 켜진 채로 시작한다.

</details>

### 열린 창 닫기
패널 왼쪽 아래의 **열린 창 닫기**를 누르면 열린 창이 앱별로 모두 체크된 채 나온다. 남길
창만 체크를 풀고 **닫기**를 누르면, 창이 모두 체크된 앱은 깔끔하게 종료되고 일부만 체크된
앱은 해당 창만 닫힌다. 저장하지 않은 작업은 앱이 직접 물으며, 강제 종료는 하지 않는다.

### 설정 (톱니 메뉴)
**로그인 시 자동 실행** · **화면 모드**(시스템 설정 / 라이트 / 다크) · **순환 단축키** ·
**업데이트 확인** · **config 폴더 열기** · **종료**

---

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
`~/.config/restage/.backups/`에 복사되고 워크스페이스마다 최신 10벌이 유지된다. 복사하지 못하면
파일을 그대로 두고 이유를 알려 준다. 패널에서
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
