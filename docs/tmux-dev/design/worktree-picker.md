# prefix W 윈도우 피커: 멘탈 모델과 설계

`tmux-dev worktree` (prefix W). 2026-11-08~09 에 다시 짰다 (4단계: PR #63 공용 lib, #64 새 피커, #65 정리, 그리고 pane 전환).
prefix S(`session-picker.md`)와 같은 기준이고 공용 부분은 `lib/picker.sh` 를 쓴다. 이 문서는 W 에만 있는 것을 적는다.
이 문서의 코드 경로는 플러그인 디렉터리(`home/dot_config/tmux/plugins/tmux-dev/`) 기준이다.

## 한 줄 모델

> **W 는 지금 세션에 윈도우를 연다.** 출처는 세 가지 모드이고, 세션이 저장소면 워크트리 모드가 먼저 나온다. 정리는 워크트리만.

```
tmux 세션 (세션 디렉토리 = session_path)
 ├─ 윈도우 "main"     패널이 <메인> 안          ← worktree 모드: 워크트리 = 브랜치 = 윈도우
 ├─ 윈도우 "feat-a"   패널이 <워크트리> 안
 ├─ 윈도우 "lib"      패널이 <세션 디렉토리 아래>   ← subdirectory 모드
 └─ 윈도우 "notes"    패널이 <홈 아래 아무 곳>     ← directory 모드
```

- **윈도우는 패널의 경로로 찾는다.** 표지를 붙여 찾지 않는다("윈도우 찾기" 절).

- tmux 를 대체하지 않고 얹는다. `prefix c` 의 보통 윈도우, 순정 `tmux new -c <워크트리>` 모두 정상이다.
- 순정 대응: `git worktree add -b <브랜치> <경로> main` + `tmux new-window -n <브랜치> -c <경로>`.
- **저장소 판정은 세션 디렉토리다.** 패널의 cwd 로 하면 같은 세션에서도 어느 패널에서 눌렀느냐에 따라 모드가 달라진다.
  세션 디렉토리가 워크트리면 그 메인 저장소로 정규화된다(`git rev-parse --git-common-dir`).

## 모드

| 탭 | 켜지는 조건 | 후보 | 만드는 윈도우 |
|---|---|---|---|
| `worktree` | 세션 디렉토리가 git 저장소 | 워크트리 → 로컬 브랜치 → `origin/*` | 워크트리에서 시작, 이름 = 브랜치 |
| `subdirectory` | 항상 | 세션 디렉토리 아래 (`⌂` = 세션 디렉토리 자체) | 그 디렉토리에서 시작, 이름 = 디렉토리 이름 |
| `directory` | 항상 | 홈 전체 (S 의 디렉토리 모드와 같은 탐색) | 그 디렉토리에서 시작 |

- 시작 모드는 저장소면 `worktree`, 아니면 `subdirectory`. `alt-m`(다음)·`alt-n`(이전, n 이 m 왼쪽)이나 헤더의 모드 이름
  클릭으로 바꾼다. tab·shift-tab 은 fzf 순정의 다중 선택이다(worktree 모드에서만, 정리용).
- 탭 이름은 온전한 영어 단어다(누를 자리가 넓게, fzf 의 여러 바이트 글자 클릭 버그를 피해서. session-picker.md 화면 절).
- 창을 찾는 범위는 지금 세션 하나다.

## 화면

```
╭─ open window · dotfiles ─────────────────────────────────────────╮  ← 라벨 = 화면 제목 + 세션 이름
│     worktree  subdirectory  directory  │ feat-x                   │  ← 헤더 탭 (클릭 전환)
│ ╭──────────────────────────────────╮  │ ~/.local/…/feat-x        │
│ │ >                                │  │ merged into origin/main  │  ← 미리보기: 상태·판정·로그
│ ╰──────────────────────────────────╯  │ a1b2c3 fix: ...          │
│ ╭──────────────────────────────────╮  │                          │
│ │ main      ●0 2h ~/dev/jwlee/dotfiles                          │  ← 열린 윈도우 (창 번호 순)
│ │ fix-y     ◷ +2 dirty 3 1d                                     │  ← 최근 고른 것
│ │ feat-z    +5 3d claude:feat-z                                 │  ← 진행 중 워크트리 (최근 커밋 순)
│ │ feat-x    merged 2d                                           │  ← 끝난 워크트리 (흐리게)
│ │ spike     +1 2w (branch) try another layout                   │  ← 로컬 브랜치 (진행 중 → 끝남)
│ │ origin/pr-12  4d (remote) fix: ...                            │  ← 원격 (같은 이름 로컬 있으면 숨김)
│ ╰──────────────────────────────────╯  │                          │
│ ─────────────────────────────────────│                          │
│     enter open · alt-enter new branch · alt-l layout · ctrl-x …  │  ← 푸터: 안내 · 판정 · 진행 · 결과 (묻지 않는다)
╰──────────────────────────────────────────────────────────────────╯
```

- 행은 5칸 `"<이름>\t<표시>\t<종류>\t<경로>\t<브랜치>"`. fzf 는 1·2칸을 보이고 1칸만 검색한다. 종류는
  `worktree | prunable | branch | remote | dir`.
- 행 모양 `<이름 30칸> <창·최근> <상태> <dirty N> <나이> <짧은 위치 | (branch) 제목 | (remote) 제목>` (2026-11-09).
  마커를 위치보다 앞에 둔다: 위치가 길어(50~70자) 미리보기가 켜진 목록 폭에서는 뒤에 붙인 마커가 잘려 안 보였다.
- 마커: `●N` 열린 창 · `◷` 최근 · 상태는 **베이스 기준 하나**: `merged`(모두 들어감. 뒤의 `·r ·s ·t ·p` 는 판정 방법) · `new`(브랜치 끝이 베이스 끝과 같다 =
  아직 커밋이 없다) · `+N`(베이스에 없는 커밋 수) · `dirty N`(커밋 안 된 변경 수) · `missing` · `locked` · 나이(마지막 커밋,
  `5m 3h 2d 3w 4mo 2y`). 브랜치 자신의 업스트림 대비(ahead/behind/gone)는 행에서 빼고 미리보기에 말로 쓴다
  ("2 not pushed to origin/x", "upstream … was deleted"). 두 기준이 한 행에 섞여 헷갈렸다.
- 위치: 표준 모음 위치는 생략(미리보기에 전체 경로), Claude Code 의 `<메인>/.claude/worktrees/x` 는 `claude:x`, 나머지는 `~/…`.
  마커 없는 목록을 먼저 그리고 fzf 의 `load` 이벤트에서 `--marks` 로 바꿔 끼운다(행마다 git 이 돌아 비싸다).
  fetch 로 원격이 바뀌어 다시 읽을 때는 마커 없는 목록을 거치지 않고 `reload-sync(--list worktree --marks)` 로 한 번에
  바꾼다(2026-11-17). `reload-sync` 는 새 목록이 다 만들어질 때까지 지금 목록을 그대로 둔다(그동안 검색·선택도 된다). 예전에는
  겹친 목록(정리·만들기)을 보는 동안 fetch 가 끝나면 돌아왔을 때 마커가 빠져 있다가 몇 초 뒤 붙었다. 새로 생긴 행은 계산이
  끝난 뒤에 나타나고, 계산 중에 모드를 바꾸면 나중의 reload 가 이긴다(시험). 정리가 끝난 뒤와 모드를 바꿀 때는 예전대로 바로
  다시 읽는다: 정리 뒤에 지운 행이 몇 초 남거나, 모드를 바꿨는데 다른 모드의 목록이 남으면 그 행을 잘못 다룰 수 있다.
  처음에는 지난 마커를 목록에 합쳐 보이는 `--cached` 를 만들었다가, 상태 `rows` 의 뜻이 둘로 갈려(지우는 규칙, 한꺼번에
  정리의 신뢰 검사) 복잡도에 비해 얻는 것이 적어 `reload-sync` 로 바꿨다.

## worktree 모드의 동작

| 행 | Enter | ctrl-x |
|---|---|---|
| 워크트리, 창 열림 | 그 창으로 | 정리: 창 → 워크트리 → 백업 → 브랜치 |
| 워크트리, 창 없음 | 창 만들기 | 정리 (창 단계 없음) |
| 메인 체크아웃 | 메인 창으로 (없으면 만들기) | 하지 않음 |
| missing | **확인 목록** → prune 후 다시 만들기 | prune → 백업 → 브랜치 |
| 로컬 브랜치 | **확인 목록** → 워크트리 + 창 | 백업 → 브랜치 |
| 원격 브랜치 | **확인 목록** → 추적 브랜치 + 워크트리 + 창 | 하지 않음 |
| alt-enter (친 이름) | **확인 목록** (늘) → 새 이름: 새 브랜치 + 워크트리 + 창 · 있는 브랜치: 워크트리 + 창 · 워크트리가 있다: 그 창 | – |

`alt-l` 은 어느 행에서든 레이아웃 설정 화면을 연다. 행을 열지 않는다 (session-picker.md "레이아웃은 설정이다").

**디스크에 무언가 남는 동작은 확인 목록을 한 번 거친다** (session-picker.md 의 "확인 목록". 목록은 `lib/picker.sh` 의
`choose_confirm_step`, 내용은 이 스크립트의 `confirm_title`·`confirm_rows`·`confirm_preview`).

```
워크트리가 없는 브랜치 행의 enter          alt-enter 로 친 새 이름                    alt-enter 로 친, 워크트리가 있는 이름
┌ 'topic' has no worktree yet ─┐          ┌ new branch 'foo' ───────────────┐        ┌ 'topic' already has a worktree ─┐
│ > create worktree            │          │ > create from origin/main · …   │        │ > open window                   │
│   back · do nothing          │          │   create from main              │        │   back · do nothing             │
└ enter choose · esc back ─────┘          │   back · do nothing             │        └ enter choose · esc back ────────┘
                                          └ enter choose · esc back ────────┘
미리보기: 디스크에 남는 것(creates a worktree · a new directory on disk) · branch · worktree 경로 · layout · setup · 커밋
```

- **enter 는 고른 것, alt-enter 는 친 것.** 워크트리가 이미 있는 행의 enter 는 바로 연다(창은 tmux 안의 것이다). 워크트리를
  만들어야 하는 행의 enter 만 확인 목록을 만난다. 무심코 누른 enter 가 디렉토리를 만들고 setup 을 돌리지 않게 하는 장치다.
- **alt-enter 는 늘 거친다.** 친 이름이 새 것인지, 이미 있는 브랜치인지, 워크트리까지 있는지는 저장소를 봐야 알고, 메인 목록의
  푸터는 저장소를 보지 않는다(키마다 git 을 띄우지 않으려고. 2026-12-18 부터는 키 안내뿐이다, 결정 19). 그래서 확인 목록의
  제목이 실제로 일어날 일을 알린다(`already exists` …). 2026-11-29 까지는 워크트리가 있는 이름이면 말없이 그 창으로 갔다.
- **행은 할 수 있는 일들과 맨 끝의 `back`.** 대개 하나이고, 새 브랜치는 시작점마다 하나다(그것이 확인을 겸한다). `back` 은
  esc 와 같다: 한 행짜리 목록이 "확인" 으로 읽히게 하는 행이다. 첫 행은 하는 쪽이다: 워크트리 만들기는 `ctrl-x` → `enter` 로
  경고 없이 되돌릴 수 있어서(빈 브랜치는 `new` 로 판정된다) 안전한 행을 위에 두는 규칙의 대상이 아니다(사용자 확인).
- `confirm_open` 이 `execute(--choose-confirm)+transform(--on after-confirm)` 을 낸다. 고른 행의 id 는 상태 `confirm_pick`
  (create · create-remote · open), 대상은 상태 `target`(넷째 칸이 `typed` 면 alt-enter 로 친 이름). `after-confirm` 이 `decide`.
- 레이아웃은 이 목록에서 고르지 않는다. 미리보기의 `layout` 줄이 쓸 값과 출처를 보여 줄 뿐이다(`this time` 이면 이 피커에서
  `alt-l` 로 고른 것). 2026-11-29 까지는 `create with layout…` 행과 `alt-l` 이 있었다.
- 제목이 상황을 말한다: `new branch 'x'` · `'x' has no worktree yet` · `'x' is only on the remote (origin/x)` ·
  `the worktree of 'x' is missing` · (친 이름) `branch 'x' already exists · no worktree yet` · `'x' already has a worktree`.
- **새 브랜치를 어디서 가를지 (2026-11-29, 기본은 2026-12-02 에 바꿨다).** `create from origin/main · 2 ahead of main` 처럼
  베이스의 원격 쪽 행과 로컬 베이스 행(`create from main`)을 둔다. 원격 쪽이 있으면 그것이 첫 행 = 기본이다(사용자 결정
  2026-12-02: 로컬 main 은 pull 하지 않아 뒤처져 있기 쉽다). 로컬에 아직 푸시하지 않은 커밋을 담고 시작하고 싶을 때 둘째 행을 고른다.
  처음(2026-11-29)에는 로컬 베이스가 첫 행이었다.
  - 원격 쪽 = 로컬 베이스의 업스트림, 없으면 `origin/<베이스>` (`base_remote`. 머지 판정의 `judge_ref` 와 같은 방식).
    그런 원격 브랜치가 없거나 베이스가 로컬 브랜치가 아니면(`--base origin/x`) 행이 없다.
  - 행 뒤와 미리보기에 로컬과의 차이를 붙인다(`same commit as main` · `N ahead of main` · `N behind main`). 원격 쪽이
    최신인지는 피커가 뜰 때 도는 백그라운드 fetch 에 달렸다. 만들기 전에 따로 fetch 하지 않는다: 고른 뒤에 기다리게 하지
    않고, 차이를 보여 고르는 사람이 판단하게 한다.
  - 원격 쪽 행(id `create-remote`)을 고르면 `after-confirm` 이 그때의 `base_remote` 를 결정의 일곱째 칸에 싣고, 그것이
    `CREATE_FROM` 이 된다. **상태 `base` 는 바꾸지 않는다**: 마커, 머지 판정, "베이스 브랜치는 정리하지 않는다" 가 모두 그 값을
    읽는다. 고른 것은 상태 `confirm_pick` 하나뿐이고 `after-confirm` 이 읽으면서 지우므로, 앞에서 고른 값이 다음에 묻어 가지 않는다.
  - 원격 쪽이 있으면 이 행은 늘 나온다(같은 커밋이어도). "다를 때만" 띄우면 목록의 꼴이 fetch 시점에 따라 달라진다(사용자 확인).
  - 원격 추적 브랜치에서 가를 때는 `--no-track` 을 붙인다. 없으면 git 이 새 브랜치의 업스트림을 `origin/main` 으로 잡아
    (`branch.autoSetupMerge` 기본값) 미리보기가 "in sync with origin/main" 이라 하고 `git pull` 이 main 을 당겨 온다.
    셸의 `--base origin/main` 도 같은 길(`add_new_branch`)이라 같이 고쳐졌다.

**여는 동작은 "피커는 결정만"** 이다. 결정 `"<종류>US<경로>US<브랜치>US<레이아웃>US<만들기>US<부모>US<시작 ref>"` 를 적고
fzf 를 끝낸 뒤 `apply_decision` 이 만들고 연다(`CONFIRMED=1` 이라 셸 호출용 질문을 건너뛴다). 정리는 반대로 피커 안에서 끝난다
(피커를 계속 쓰려고).

## 디렉토리 모드

- 목록: 이 세션에 열린 창의 디렉토리(`●N`) → 최근(`◷`) → (`⌂` 세션 디렉토리) → 탐색. 경로가 같은 행은 앞의 것만.
- Enter: 그 디렉토리의 창이 있으면 그리로, 없으면 만들기. 고른 디렉토리가 이 저장소의 워크트리면 워크트리 창으로 연다.
  디렉토리의 창 = 현재 경로가 정확히 그 디렉토리인 패널이 있는 창, 없으면 시작 경로가 그런 창. 디렉토리는 겹칠 수 있어
  (`app` 과 `app/docs`) 워크트리처럼 "안에 있으면" 으로 보지 않는다. 목록의 `●N` 과 Enter 는 같은 함수(`open_window_for`)로 정한다.
- 새로 만들기: S 와 같다(alt-enter. 이름이면 위치 피커, 경로를 치면 확인 목록). subdirectory 에서는 위치 후보도 세션 디렉토리 아래로
  (`lib/picker.sh` 의 `LOC_ROOT`, 탐색 시작점은 `SCAN_ROOT`). 탐색은 시작점 아래만 나오므로 시작점 자체를 `⌂` 행으로 넣는다.
- 정리는 없다(디렉토리는 지우지 않는다).

## 윈도우 찾기 (2026-11-24)

"이 워크트리의 윈도우가 열려 있는가" 는 패널의 경로로 판정한다(`lib/panes.sh`). tmux 가 패널마다 들고 있는 두 값을 쓴다.

| 값 | 뜻 | 성질 |
|---|---|---|
| `pane_start_path` | 패널을 만들 때 받은 경로(`-c`) | `cd` 로 바뀌지 않는다. `break-pane`·`join-pane` 에서 패널을 따라간다. 받은 그대로라 심볼릭 링크는 풀어서 쓴다 |
| `pane_current_path` | 패널의 포그라운드 프로그램의 cwd | 셸이 아니라 돌고 있는 프로그램의 경로다. 실제 경로 |

- **패널의 주인(`pane_owner`)**: 현재 경로가 이 저장소의 워크트리 안이면 그 워크트리, 아니면 시작 경로의 워크트리. 겹치면 가장
  깊은 워크트리다(메인 체크아웃이 그 아래 `.claude/worktrees/*` 를 삼키지 않게). 한 패널의 주인은 하나다.
- **워크트리의 윈도우(`window_for`)**: 그 워크트리가 주인인 패널이 있는 가장 앞 번호의 윈도우. 범위는 지금 세션.
- **피커 자신은 뺀다**: 피커는 그 윈도우의 modal 패널이고 세션 디렉토리로 cd 해 있다(`pane_modal_flag`).
- 목록의 `●N`, Enter, 정리 미리보기, 정리, S 의 워크트리 이동이 모두 이 함수들을 쓴다.

현재 경로를 먼저 보는 이유는 지울 때 중요한 것이 "지금 거기 있는 프로세스" 여서다. 시작 경로로 물러나는 이유는 현재 경로가
프로그램에 따라 바뀌어서다(셸이 제자리여도 프로그램이 다른 곳으로 옮긴 동안에는 그 경로가 나온다). 물러남이 없으면 `●` 가 깜빡인다.

따라오는 동작:

- `prefix c` 로 워크트리 안에서 연 윈도우, handoff 가 연 윈도우, 떼어 낸 패널이 모두 같은 규칙으로 잡힌다.
- 메인 체크아웃 아래 디렉토리(`docs`)에서 연 윈도우는 메인의 윈도우다. 메인 행의 Enter 가 그리로 간다.
- 메인 윈도우의 셸이 다른 워크트리로 `cd` 해 있는 동안 그 윈도우는 그 워크트리의 것이다. 그때 메인 행에서 Enter 하면
  메인 윈도우가 하나 더 열린다.
- 메인에서 띄운 에이전트가 워크트리로 들어가면(`EnterWorktree`) 그 패널은 그 워크트리의 것이 되고, 그 워크트리를 정리하면 닫힌다.

전에는 만든 윈도우에 사용자 옵션 `@worktree`·`@dir` 을 붙여 그것으로 찾았다(메인 체크아웃 행만 활성 패널의 경로로 보완). 표지는
윈도우라는 자리에 붙는데 "워크트리 안에 있다" 는 패널의 성질이라 어긋났다: 표지 없는 윈도우는 잡히지 않아 같은 워크트리의
윈도우가 하나 더 생겼고, `break-pane` 으로 떼어 낸 패널은 표지를 잃고 남은 윈도우는 무관한 패널만 있어도 표지를 지녔으며,
정리는 표지 없는 윈도우의 프로세스를 지워지는 디렉토리에 남겼다. 피커가 뜬 윈도우가 메인의 윈도우로 잡히기도 했다(피커가
활성 패널이고 세션 디렉토리에 있어서). 표지는 세 단계로 없앴다: tmux-dev 가 읽지 않게, jw 플러그인의 handoff 가
읽지 않게(0.11.1), 양쪽이 쓰지 않게(0.11.2). 지금은 어느 표지도 쓰거나 읽지 않는다. 시험은 `test/tmux-dev/windows`(격리된 실제 tmux 서버).

## 정리 (ctrl-x)

```
ctrl-x ─▶ 검사 ─┬─ 메인 / 베이스 브랜치 / 원격 / locked ─▶ 벨 + 안내
                ├─ dirty ─▶ 변경 수와 함께 실패
                └─ 통과 ─▶ 정리 목록이 겹쳐 뜬다 (커서로 고르고 enter, esc 는 돌아가기)
                             ├─ clean up      패널 → 워크트리 → 백업 → 브랜치 삭제
                             └─ keep branch   패널 → 워크트리 제거까지 (브랜치는 남는다. 그 행에서 enter 로 다시 만든다)
                           → 실행 → 목록 다시 읽기 → 푸터에 결과 (백업 ref, 또는 "kept branch …")
```

- 정리 목록은 레이아웃·위치 목록과 같은 겹쳐 뜨는 fzf 다(`execute(--choose-cleanup)` → 상태 `cleanup_choice` →
  `transform(--on after-cleanup)`). 미리보기가 고른 항목이 할 일을 보여 준다: 닫을 창, 지울 경로, 쓸 백업 ref 이름
  (`next_archive_ref`), 복구 명령, 머지 안 된 커밋 수. 브랜치만 있는 행은 keep 이 할 일이 없어 clean up 만 있다.
- **머지 안 됨은 다시 묻지 않고 행 순서로 막는다 (2026-11-17).** 안전한 행(keep branch, 없으면 `back · do nothing`)을 맨 위
  (커서 자리)에 두고 clean up 에 `(+N not in origin/main) · branch archived` 를 붙인다. enter 를 연달아 눌러도 안전한 쪽만
  일어나고, 지우려면 커서를 내린다. 머지됐으면 clean up 이 맨 위다. 예전에는 clean up 을 고른 뒤 푸터에서 한 번 더 물었는데,
  그때는 정리 목록이 이미 닫혀 있어 esc 가 정리 목록이 아니라 메인 목록으로 물러났다.
- 처음엔 푸터 확인(enter · esc)이었다가 "브랜치는 두고 워크트리만" 이 필요해져 고르는 목록으로 바꿨다 (2026-11-09).
  푸터 키(alt-k)를 더하는 안도 있었지만 커서로 고르는 쪽이 자연스럽고, 우회 없이 피커의 기존 구조를 쓴다.
  tmux `display-menu` 는 고른 결과를 fzf 로 돌려받을 길이 없어(--listen 등 우회) 택하지 않았다.
- **커밋 안 된 변경은 지우지 않는다 (2026-11-17).** dirty 는 `git status --porcelain -unormal` 로 센다: 수정 + 추적 안 하는 새 파일,
  무시된 파일은 빼고(`git worktree remove` 와 같은 기준). `-unormal` 은 저장소의 `status.showUntrackedFiles=no` 를 덮는다(없으면
  새 파일만 있는 워크트리가 깨끗해 보였다). ctrl-x 때 한 번(`cleanable`), 실행할 때 다시 두 번(`dirty_guard`): 창을 닫기 전
  (괜히 닫지 않게), 창을 닫고 그 패널 프로세스가 끝나기를 기다린 뒤 옮기기 직전. 빠른 제거의 `git worktree move` 와
  뒤의 `remove --force --force` 는 dirty 를 막지 않으므로 이 검사가 유일한 안전장치다. 정리 목록을 보는 동안 에이전트가 파일을
  쓰거나, 창이 닫히며 에디터가 저장하는 경우를 시험으로 확인했다(`kill-window` 는 SIGHUP 만 보내고 바로 돌아와서 기다리지 않으면
  검사가 먼저 돈다). 걸리면 `dirty: N … · nothing removed` 로 실패하고, 한꺼번에 정리면 그 항목만 실패로 센다.
  - 기다릴 대상은 쉘(`pane_pid`)만이 아니라 패널의 터미널(`pane_tty`)을 쓰는 프로세스 전부다(`ps -t`, 창을 닫기 전에 모은다).
    쉘보다 늦게 끝나는 nvim·claude 와 그 자식, 백그라운드 작업이 들어간다. 5초 안에 다 끝나지 않으면 지우지 않고 실패한다
    (`processes in its windows are still running`). 살아남은 프로세스의 cwd 는 옮긴 휴지통을 따라가서, 시간이 지났다고
    진행하면 거기 쓴 것이 강제 삭제로 사라진다. (PR #144 리뷰)
- **서브모듈이 든 워크트리는 서브모듈에만 있는 것을 보고 --force 로 지운다 (2026-11-25).** git 은 초기화된 서브모듈이 있는
  워크트리를 `move`·`remove` 모두 거부한다(`working trees containing submodules cannot be moved or removed`). 서브모듈의 저장소가
  `<common>/worktrees/<id>/modules/` 에 있어 워크트리와 함께 사라지기 때문이다. 예전에는 이 에러로 실패해 패널만 닫히고 워크트리·
  브랜치가 남았다. 이제 `dirty_guard` 가 `submodule_guard` 를 부르고, `trash_worktree` 는 이 에러일 때만 `remove --force` 로 넘어간다.
  대상은 git 의 판정과 같게 잡는다: `modules/` 아래 저장소 전부(중첩, deinit 해서 체크아웃 없는 것 포함) + `submodule foreach
  --recursive` 로 체크아웃된 것 전부(흡수 안 된 옛 `.git` 디렉토리 포함). 각각에서 원격 추적 브랜치에 없는 커밋(로컬 브랜치·HEAD 기준,
  원격이 없으면 전부), `refs/stash`, 커밋 안 된 변경(`.gitmodules` 의 `ignore=` 로 상위 status 에 숨을 수 있어 직접 센다)을 본다.
  하나라도 있거나 판정을 못 하면 아무것도 지우지 않는다. Claude Code 의 WorktreeRemove 훅(`hook_remove`)은 Claude 가 지우기로
  정한 뒤라 예전처럼 `--force --force` 로 지운다.
  - `git status` 가 실패하면(깨진 `.git`, `safe.directory` 소유자 검사, 권한) 판정 못 함 = 막는다. 파이프(`… | wc -l`)로 세면
    실패해도 `0` 이 찍히고, `||`·`if` 안에서 불린 함수에서는 `set -e` 도 꺼져 있어 "깨끗함" 으로 읽혔다. 행 마커는 `dirty ?`,
    ctrl-x 는 `cannot check …`, 한꺼번에 정리는 `unchecked` 로 건너뛴다. (PR #144 리뷰)
- 순서: 창 닫기 → 워크트리 제거(missing 이면 `prune`) → 백업 → `git branch -D`. 창을 먼저 닫는 것은
  그 안의 프로세스(셸, nvim, 에이전트)를 먼저 끝내려고.
- **빠른 제거 (2026-11-09).** `git worktree remove` 는 디렉토리를 다 지울 때까지 기다린다(무시 파일 3만 개에 1.3초). 대신
  같은 부모의 `.trash/<이름>.<시각>.<pid>` 로 `git worktree move` 한다: 같은 파일시스템의 이름 바꾸기라 즉시(0.02초) 끝나고,
  원래 경로·목록 행이 바로 비고, `checkout --detach` 로 브랜치가 풀려 `git branch -D` 와 같은 이름으로 다시 만들기가 바로 된다.
  실제 삭제(`git worktree remove --force --force`)는 결과를 알린 뒤에. `mv` 가 아니라 `git worktree move` 인 것은 git 의 검사
  (메인·locked·서브모듈 거절)와 메타데이터를 그대로 쓰려고. 옮기지 못하면(서브모듈, 다른 파일시스템) 예전처럼 바로 지운다.
  휴지통의 워크트리는 목록에서 숨기고(`list_worktrees`), 중간에 끊겨 남은 것은 다음에 피커가 뜰 때 백그라운드 fetch 와 함께
  tmux 서버에서 마저 지운다(`trash_sweep`, `--empty-trash`).
- **진행 표시 (2026-11-09).** 정리는 콜백(transform)에서 바로 하지 않고 `tmux run-shell -b … --cleanup-job` 로 띄운다. fzf 가
  멈추지 않고, 피커가 끝나도(esc, 피커 창 닫힘) 정리는 끝까지 간다. 피커는 처음에 풀어 둔 `every(0.15)` 이벤트를 다시 묶어
  틱마다(`--cleanup-tick`, 저장소를 찾지 않는 가벼운 경로) 스피너와 상태 `progress`(`2/3 h2 · archiving branch`)를 푸터에 그리고,
  `finished` 가 생기면 `every` 를 풀고 목록을 다시 읽어 결과를 남긴다. 정리 중(`busy`)에는 enter·ctrl-x·alt-enter·alt-l·모드·ctrl-t(고르기 쪽) 가
  벨만 낸다. 상태 디렉토리는 피커가 끝나면 지워지므로 작업은 시작할 때 할 일을 다 읽고, 이후 쓰기는 실패해도 넘긴다. 작업이
  중간에 죽어도 EXIT 트랩이 결과를 남겨 스피너가 계속 돌지 않는다. fzf 의 `unbind`/`rebind` 는 `every(0.15)` 전체 이름으로 해야
  먹는다(시험: `every` 만 쓰면 다시 묶이지 않는다).
- 백업: `refs/archive/<날짜>/<브랜치>`, 같은 날 같은 이름이 있으면 `-2`, `-3` (날짜 없는 이름은 다시 쓰면 덮어써서 기각).
  `refs/heads` 밖이라 브랜치 목록에는 안 뜬다. 목록 `tmux-dev worktree --archived`, 복구 `git branch <이름> <ref>`.
- **닫는 것은 패널이다 (2026-11-24).** 그 워크트리가 주인인 패널을 닫는다("윈도우 찾기" 절의 규칙 그대로. 범위는 지금 세션).
  표지 없는 창의 패널도 닫히고, 한 창에 다른 곳의 패널이 섞여 있으면 그 패널과 창은 남는다. 정리 목록의 미리보기가 창마다
  `close window ●N (zsh, nvim)` 또는 `close 1 of 3 panes in window ●N (claude)` 로 닫을 것과 거기서 도는 프로그램을 보인다
  (`close_plan`. 실제로 닫는 `close_panes` 와 같은 주인 표를 본다).
- **피커가 그 창 안에 있을 때.** 피커는 정리할 창 안의 modal 패널일 수 있다(그 창에서 prefix W). modal 패널은 주인을 가릴 때부터
  빠져 있어 닫히지 않는다. modal pane 은 `move-pane`·`join-pane` 으로 옮길 수 없다(tmux 3.8 "pane is modal", 시험). 그 창에
  피커만 남으면 피커가 끝날 때 창도 닫히고 tmux 가 다른 창으로 옮겨 준다(시험). 푸터에 "this window closes when you leave the picker".
- 사라진 워크트리(missing)는 예전에 등록된 경로가 아니라 지금 규칙의 경로(`wt_dir`)에 다시 만든다(`open_target` 이 prune 뒤
  `add_worktree`). 확인 목록의 미리보기도 같은 `wt_dir` 을 쓰고, 경로가 다르면 `was at <예전 경로>` 를 따로 보인다.
  detached 였으면 다시 만들 브랜치가 없어 `prune the missing worktree` 한 행만 있다. (PR #144 리뷰)
- 닫고 나면 세션에 남는 창이 없을 때는 세션이 끝나지 않도록 세션 디렉토리에 창을 먼저 연다.
- **지우는 것은 `wtr rm` 이 한다 (2026-12-07).** 위의 검사·휴지통·보관은 이제 워크트리 도구 `wtr` 의 것이다 (`docs/wtr.md` 의
  `wtr rm`). 이 절에 나오는 함수 이름(`dirty_guard`, `submodule_guard`, `trash_worktree`, `next_archive_ref`, `cleanable`,
  `clean_one`, `hook_remove`, `--empty-trash`, `--archived`)은 그때의 기록이고 지금은 없다. 피커에 남은 것은 순서와 화면이다.
  - ctrl-x 는 `wtr rm -n --porcelain --base <피커의 베이스>` 로 먼저 묻는다(`rm_dry`). 막히면 그 이유(`not cleaned up · …`)를
    푸터에 보이고, 아니면 그 줄(보관할 ref, 머지 안 된 커밋 수, 브랜치가 남는 까닭)로 정리 목록과 미리보기를 그린다.
    여러 개를 골랐어도 한 번만 부른다.
  - 작업(`--cleanup-job`)은 다시 한 번 묻고(그사이 바뀌었을 수 있다) → 패널을 닫고 → `wtr rm --defer --porcelain` 을 **한 번**
    불러 줄이 나오는 대로 진행을 그린다 (`wtr rm` 은 대상 하나가 끝날 때마다 한 줄을 낸다). clean up 은 `--delete-branch`,
    keep branch 는 `--keep-branch`. 끝나면 `wtr gc` 가 휴지통을 비운다. 피커가 뜰 때는 `wtr gc -n` 에 휴지통 줄이 있을 때만 돌린다.
  - 피커는 `--force` 를 주지 않는다. dirty · 서브모듈에만 있는 것 · 판정 못 함 · locked 는 거절로 남는다. 달라진 것: 어느
    브랜치에도 없는 커밋을 가리키는 detached 워크트리도 거절한다(지우면 그 커밋을 가리키는 것이 없어진다).
  - 보관은 `git shelf add` 다. ref 는 여전히 `refs/archive/<날짜>/<브랜치>` 지만 같은 날 같은 브랜치의 두 번째는 브랜치가
    아니라 날짜에 번호가 붙는다(`2026-12-07.2/feat`). 목록은 `git shelf ls`, 복구는 `git shelf restore <날짜>/<브랜치>`
    (결과와 결과 시트의 `restore` 줄이 이 명령을 보인다).
  - tmux 서버의 PATH 에는 `~/.jongwan/bin` 이 없을 수 있다. `run-shell -b` 로 띄우는 작업(정리, fetch, gc)에 피커의 PATH 를
    넘기고, 스크립트도 `wtr` 를 못 찾으면 `~/.jongwan/bin` 을 PATH 뒤에 붙여 본다. 그래도 없으면 멈춘다(대신 하지 않는다).

### 한꺼번에 정리 (2026-11-09)

- **선택**: tab / shift-tab(fzf 순정 `--multi`)으로 하나씩, `ctrl-t` 토글로 merged 인 워크트리·브랜치를 모두 고르거나(선택이 없을 때) 모두 풀기(선택이 있을 때). 다중 선택은 정리에만 쓴다
  (enter 는 늘 커서 항목을 연다). worktree 모드에서만 tab 이 묶여 있고, 다른 모드로 가면 선택을 비우고 tab 을 푼다.
- `ctrl-t` 의 선택 쪽은 마커가 붙은 목록(상태 `rows`, `--list worktree --marks` 가 남긴다)에서 merged 행의 줄 번호로 `pos(N)+select` 를 만든다.
  검색어가 있으면 먼저 지우고 필터가 끝나는 `result` 이벤트에서 고른다(검색어가 없을 때만 목록 위치 = 줄 번호).
  마커가 아직이면 "markers are still loading".
- **ctrl-x 에 선택이 있으면**(`FZF_SELECT_COUNT`) fzf 의 `{+f}`(선택한 행들의 파일)로 받아 정리할 수 있는 것만 모으고, 같은 정리
  목록에 개수로 띄운다: `clean up 12` / `keep branches · remove 9 worktree(s) only`. 미리보기에 항목별 할 일과 건너뛸 것
  (`skipping 3 (2 dirty, 1 main)`, keep 이면 워크트리 없는 브랜치 행도)이 나온다. clean up 에 머지 안 된 것이 섞이면
  같은 규칙으로 `keep branches`(워크트리가 없으면 `back`)가 맨 위에 오고 `clean up N (4 not merged)` 로 경고한다. 하나가 실패해도 나머지는 계속하고 결과를 개수로
  (`cleaned up 12 · archived 12 branch(es) under refs/archive/<날짜>/ · 1 failed: …`, keep 이면 `removed 9 worktree(s) · branches kept`).
  규칙은 하나씩 정리와 같은 `cleanable` / `clean_one` 이다.

## 머지 판정

- `merged` = 브랜치의 변경이 베이스에 모두 들어 있다. ff·merge commit 은 `for-each-ref --merged` 로, rebase(새 SHA)는 고유 커밋의
  patch-id 가 베이스 쪽 집합에 있는지로, squash 는 merge-base 와 브랜치 트리의 diff 하나의 patch-id 로 본다. 그래도 아니면
  `git merge-tree --write-tree <베이스> <브랜치>` 의 결과 트리가 베이스 트리와 같은지 본다 (3-way 머지는 양쪽에 똑같이 들어간
  변경을 그대로 합치므로 diff 문맥이 달라져도, 스택 PR 이 차례로 squash 돼도 잡는다). 캐시
  `~/.cache/git-merged/merged/<브랜치 커밋>` 에 `<베이스 커밋> <0|방법>`, 베이스 쪽 집합 `patchids/<베이스 커밋>`.
- **판정 방법 표시 (2026-11-13).** 처음 맞은 방법을 `merged` 뒤에 흐린 글자로: 없음 = 조상(ff·merge commit), `·r` rebase,
  `·s` squash(diff patch-id), `·t` tree(merge-tree), `·p` GitHub PR. 미리보기에는 말로.
- **판정 방법 글자 색 (2026-11-17).** `·r ·s ·t` 는 흐린 초록, `·p` 는 마젠타. 색은 증명의 근거를 나눈다: 로컬 git 내용
  (merged 와 같은 계열이라 한 덩어리로 읽힌다) 대 GitHub 정보(fetch 때 갱신되는 캐시, GitHub 의 머지 PR 색).
  글자마다 다른 색은 외우기 어렵고, 노랑(살펴볼 것)·빨강(위험)은 "지워도 안전"과 뜻이 반대라 쓰지 않는다.
- **GitHub PR (2026-11-13).** 로컬 판정이 모두 아니면 머지된 PR 목록을 본다. 브랜치 커밋이 PR head 와 같거나, 같은 이름 PR 의
  head 가 로컬에 있고 브랜치 커밋을 담으면(로컬이 뒤처짐) merged. 이름이 아니라 커밋으로 비교해 이름을 다시 써도 안전하다.
  리뷰 제안처럼 GitHub 에서만 생긴 커밋까지 squash 돼 로컬 판정이 다 실패하는 경우를 잡는다. 목록은 백그라운드 fetch 때
  `gh pr list --state merged --limit 300` 으로 받아 `~/.cache/git-merged/prs/<origin URL 해시>` 를 통째로 바꾼다(저장소당 파일
  하나, `<head 커밋> <번호> <base 브랜치> <head 브랜치>`). fetch 와 동시에 돌고, 목록이 바뀌어도 다시 읽는다. gh 가 없거나 실패하면 예전
  파일을 두고, 파일이 없으면 건너뛴다. 60일 동안 안 갱신된 파일은 `merged_cache_prune` 이 치운다. `GIT_MERGED_PR_LIMIT` 로 개수 조절.
- **PR 은 베이스로 머지된 것만 (2026-11-27).** 목록에 PR 이 머지된 곳(`baseRefName`)을 같이 받아, 베이스 브랜치(업스트림이
  있으면 그 이름)로 머지된 PR 만 센다. 전에는 스택 PR 이 부모 브랜치로 머지된 것도 merged 였다: main 에는 없는데 정리 화면의
  "not merged" 경고가 빠졌다. 칸이 셋인 예전 형식의 줄은 base 를 몰라 세지 않는다(다음 fetch 가 파일을 새로 쓴다).
- **빈 patch-id 는 squash 가 아니다 (2026-11-27).** squash 판정은 diff 의 patch-id 가 비어도 merged 로 봤다. 비는 경우는
  변경이 없을 때만이 아니라 `git diff` 실패, 모드만 바뀐 변경도 있어서(뒤의 둘은 머지된 것이 아니다) 판정하지 않고 넘긴다.
  변경이 정말 없는 브랜치(커밋 뒤 되돌림)는 tree 가 잡는다.
- **판정은 git-merged 로 옮겼다 (2026-11-27).** 머지 판정은 tmux 와 상관없는 git 의 일이라 독립 명령
  `~/.jongwan/bin/git-merged` (`git merged <브랜치>`, `--explain` 은 방법마다 결과와 이유)로 뺐다. 피커는 그 파일을 source 해서
  같은 함수를 쓴다: 브랜치 수백 개를 프로세스를 새로 띄우지 않고 판정하고, `merge_prepare` 의 결과를 fork 한 자식이 상속받는
  구조가 그대로다(명령을 브랜치마다 부르면 느리다). 의존은 tmux-dev → git-merged 한쪽이다. 캐시도 따라갔다:
  `~/.cache/git-merged/{merged,patchids,prs}`. 피커에는 피커만의 것이 남는다: `new` 상태, 행 상태 캐시(`marks`), dirty 수.
  판정 테스트는 `test/git-merged/run` (피커의 목록이 같은 답을 내는지도 본다).
- **캐시를 베이스 끝 커밋에 묶지 않는다 (2026-11-30).** 전에는 patch-id 집합(`patchids/<베이스 커밋>`)도 판정도 베이스 끝
  커밋이 같을 때만 다시 썼다. squash 머지 환경에서는 머지된 브랜치가 조상이 되지 않아 로컬에 쌓이고, 가장 오래된 브랜치가
  집합의 범위를 정하는데, main 이 한 커밋만 움직여도(fetch 마다) 그 범위 전체를 `git log -p` 로 다시 훑고 모든 브랜치를 다시
  판정했다. 값마다 실제로 달린 것에 묶는다. (1) 커밋의 patch-id 는 안 바뀌므로 인덱스 `index/<저장소·베이스 이름 해시>` 하나에
  `<patch-id> <커밋>` 을 쌓고, 베이스가 나아가면 새 커밋의 것만 덧붙인다(이력이 바뀌면 새로 만든다). 커밋을 같이 두어
  squash 로 맞은 커밋을 찾는 데 로그를 다시 훑지 않는다. (2) "머지됨" 은 베이스가 앞으로만 가는 동안 그대로 쓴다. "아님" 은
  브랜치 쪽 값(merge-base, squash id, 커밋별 patch-id)을 판정 파일 둘째 줄에 두었다가 인덱스만 다시 보고, merge-tree 한 번만
  다시 돌린다. (3) 인덱스의 하한은 `GIT_MERGED_MAX_COMMITS`(기본 5000)개 안쪽으로 자른다. 그보다 전에 갈라진 브랜치는
  patch-id 로 못 찾아도 tree·pr 로 넘어간다. 자세한 형식은 `git-merged` 머리말.
- **목록과 상태는 `wtr` 에서 받는다 (2026-12-07).** 피커가 `git-merged` 를 source 하던 것, 브랜치·원격 목록을 직접 읽던
  `for-each-ref`, 워크트리마다 `git status` 를 띄우던 병렬 계산(`marks_for`), 행 상태 캐시(`~/.cache/tmux-dev/marks`), `new`
  판정(`never_committed`)을 걷어 냈다. 이 절과 "구현 구조와 시험" 에 나오는 그 이름들은 그때의 기록이다.
  - 첫 목록은 `wtr ls -a --porcelain`, 마커는 `wtr ls -a --status --base <피커의 베이스> --porcelain` 이다. 줄을 행으로 바꾸는 곳은
    `rows_worktree` 하나고, fzf 가 콜백에 넘기는 칸(종류·경로·브랜치)은 그대로다: `main`·`linked` → `worktree`, `missing`
    플래그 → `prunable`, 원격 행의 경로 칸 = 원격 ref, detached 의 이름 = `(detached <7자>)`. 빈 칸 `-` 는 행으로 넘기지 않는다.
  - 미리보기와 확인 목록의 상태 두 줄은 **목록이 남긴 줄**에서 읽는다(`row_state`). 마커까지 읽을 때 `wtr ls --status` 의 출력을
    상태 `wtr_ls` 에 남기고(다 받은 뒤 이름을 바꿔 넣는다), 미리보기는 그 줄의 상태 · 업스트림 대비 · 업스트림 ref · 판정 기준
    (9 · 10 · 13 · 14번 칸)을 bash 로 읽는다. 아무것도 띄우지 않고, 행의 마커와 미리보기가 늘 같은 답이다. 남긴 줄이 없으면
    (마커가 아직이다, 목록에 없는 이름이다, 피커 밖에서 불렀다) `wtr status --porcelain --base <베이스>` 에 묻는다. 변경 목록은
    전처럼 그 워크트리의 `git status --short` 다. 방법의 설명(ancestor, rebase, squash, tree, pr)은 피커의 문구다(`how_text`).
    - 왜: 처음에는 미리보기마다 `wtr status` 를 불렀는데 0.23초이던 것이 0.32초가 됐다. 그 안의 `git merged` 한 번이 0.18초다
      (브랜치 하나를 물어도 git 을 서른 번쯤 띄운다. 프로세스가 비싼 머신에서는 더 벌어진다). 커서를 옮길 때마다 판정을 다시
      돌릴 까닭이 없다: 같은 답이 방금 그린 행에 있다.
    - 브랜치 행의 `would create:` 는 `wtr add -n -q --new-worktree` 에 묻는다. 이 옵션은 스택을 찾지 않게 했다(워크트리마다
      `git merge-base` 한 번. 워크트리 14개에서 0.28초 → 0.08초).
  - fetch 는 `git merged --fetch` 다(`git fetch --prune origin` 과 머지된 PR 목록). 끝난 뒤 목록을 다시 읽는 것은 원격 ref 가
    바뀌었을 때뿐이다. 전에는 PR 목록 파일도 견줬는데, 그 파일은 `git-merged` 의 캐시라 들여다보지 않는다. PR 목록만 바뀐
    경우는 다음에 읽을 때 반영된다.
  - 의존은 명령의 계약뿐이다: tmux-dev → `wtr` (목록·상태·만들기·지우기) → `git-merged`, `git-shelf`. tmux-dev 가 `git-merged`
    를 직접 부르는 곳은 fetch 하나다. 판정 테스트 `test/git-merged/run` 끝의 피커 절은 세 명령을 PATH 로 받는다.
  - 달라진 것: detached 워크트리 행에 커밋 나이가 붙고 그 시각으로 정렬된다(전에는 나이가 없고 워크트리 묶음의 맨 끝). 그
    미리보기의 `+? commits not in …` 줄은 없다(브랜치가 없으니 판정할 것이 없다).
  - 비용 (2026-12-07, 이 머신, 캐시가 있을 때 가장 빠른 것). 행 캐시가 없어진 만큼 브랜치가 아주 많으면 마커가 느려졌고,
    받아들였다: 캐시는 `git-merged` 한 곳에만 둔다(`docs/wtr.md` "상태 칸의 비용").

    | 저장소 | 첫 목록 | 마커 |
    |---|---|---|
    | dotfiles (워크트리 14 · 브랜치 18) | 0.18초 → 0.15초 | 0.38초 → 0.41초 |
    | 브랜치 1,001개 (워크트리 1) | 0.31초 → 0.39초 | 0.73초 → 1.35초 |

    마커의 "후" 는 미리보기가 읽을 줄을 상태에 남기는 것까지다. 둘째 줄은 일괄 판정을 고친 `git-merged` (PR #263)로 잰 것이다. 그것이 없으면 마커가 13.5초다(전에는 행 캐시가 가렸다).
    미리보기 한 번은 dotfiles 의 워크트리 행 0.24초 → 0.05초, 브랜치 행 0.24초 → 0.10초, 브랜치 1,001개의 브랜치 행
    0.28초 → 0.10초다 (남긴 줄이 없을 때는 0.33 · 0.37 · 0.53초).
  - 확인 (2026-12-07): 격리한 tmux 서버(`tmux -L`)와 임시 홈·저장소에서 실제 fzf 로 띄워 봤다. 마커가 얹히고, 원격에서만 main 에
    들어간 브랜치가 백그라운드 fetch 뒤에 `merged` 로 바뀌고, 행마다 미리보기가 맞고, ctrl-t → ctrl-x → clean up 2 가 보관하고
    지우고, dirty 행의 ctrl-x 는 `not cleaned up · dirty: 2 uncommitted change(s)` 로 거절하고, 브랜치 행의 enter 가 확인 목록을
    거쳐 `wtr` 의 자리에 워크트리와 창을 만든다. fetch 는 `test/tmux-dev/windows` 에도 넣었다(결과를 버리는 호출이라 실패해도
    조용하다: origin/main 이 따라왔는지를 직접 본다).
- **merge-tree 는 임시 오브젝트 디렉토리에 쓴다.** `--write-tree` 는 결과 블롭·트리를 저장소에 써서, 머지 안 된 브랜치마다 참조
  없는 루즈 오브젝트가 gc 전까지 쌓인다. `GIT_OBJECT_DIRECTORY=<임시>` + `GIT_ALTERNATE_OBJECT_DIRECTORIES=<저장소 objects>`
  로 새 것은 임시 디렉토리에만 쓰고 바로 지운다. 죽어서 남은 `$TMPDIR/tmux-dev.mt.*` 는 기존 `tmux-dev.*` 1시간 정리가 치운다.
  `--quiet`(오브젝트를 안 쓰는 옵션)는 git 2.43 에 없고 트리 비교도 못 해서 쓰지 않는다.
- **기준 ref (`judge_ref`).** 로컬 베이스가 업스트림의 조상(같거나 뒤처짐)이면 `origin/<베이스>` 로, 아니면 로컬로. 업스트림이
  둘을 다 담으므로 "로컬 main 또는 origin/main 에 들어 있으면 머지됨" 을 계산 한 번으로 얻는다. 그래서 PR 로 머지한 뒤 pull
  하지 않아도 `merged` 로 보이고, 예전의 "main 을 origin 에 맞출까요?" 질문이 필요 없어졌다.
- 피커가 뜰 때 백그라운드에서 `git fetch --prune origin`(`start:bg-transform`). 원격 ref 가 바뀌었고 아직 worktree 모드이며 정리
  중이 아니면 목록을 다시 읽는다. 실패(오프라인 등)는 조용히 넘긴다.
  검색어를 바꿀 때 보내던 `bg-cancel` 은 돌고 있는 bg-transform 을 모두 끊어서 이 fetch 도 죽였다(검색어를 빨리 치면 원격이
  갱신되지 않았다. 시험으로 확인). 그 취소는 디렉토리 모드의 경로 판정(`result`)을 위한 것이라 이제 그 모드에서만 보낸다 (2026-11-17).
- **fzf 가 끊는 콜백에서는 락을 쥐는 git 을 돌리지 않는다** (2026-11-19). fzf 0.75 는 preview·reload·bg-transform 을 끊을 때
  (커서 이동, 모드 전환, 마커 다시 읽기, 피커 종료) 프로세스 그룹째 SIGKILL 을 보낸다(손자 프로세스까지. 시험으로 확인).
  git 은 SIGKILL 에 락을 못 치운다. 그래서
  - 스크립트 맨 위에서 `GIT_OPTIONAL_LOCKS=0`. `git status` 가 stat 캐시를 index 에 다시 쓰느라 도는 내내 쥐던 `index.lock` 을
    아예 잡지 않는다. 전에는 preview·마커 계산(`dirty_count`)이 끊길 때 `.git/worktrees/<n>/index.lock` 이 남았고, 남지 않아도
    피커가 쥔 동안 사용자·에이전트의 `git commit` 이 실패했다. 병렬 마커 계산 자체는 원인이 아니다(워크트리마다 index 가 따로).
  - fetch(와 gh PR 목록)는 정리 작업처럼 `tmux run-shell -b`(`--fetch-job`)로 띄우고, bg-transform 은 상태 `fetched` 만 기다린다.
    피커를 닫으면 기다리던 콜백만 죽고 fetch 는 끝까지 가므로 `refs/remotes/origin/*.lock`·`packed-refs.lock` 이 남지 않는다.

## 워크트리 위치와 만들기

자리와 셋업은 워크트리 도구 `wtr` 의 설정이다 (2026-12-07. `docs/wtr.md` "설정과 파일"). 그 전에는 같은 뜻의
`tmux-dev.worktree.location` · `root` · `name` · `setup` 이었고(기본 자리 `~/.local/share/tmux-dev/worktrees`, 환경변수
`TMUX_WORKTREE_MAIN/PATH/BRANCH`), 이제 읽지 않는다. 이미 있는 워크트리는 옮기지 않는다: 읽기는 위치와 무관하다.

| 키 | 뜻 |
|---|---|
| `wtr.location` | `central`(기본, `~/.local/share/wtr/worktrees/<이름>/<브랜치의 / → ->`) 또는 `sibling`(`<저장소>.worktrees/…`) |
| `wtr.root` / `wtr.name` | central 모음 디렉토리 / 그 안에서의 저장소 이름 (같은 이름의 다른 저장소면 만들 때 거절) |
| `wtr.setup` | 새 워크트리 안에서 한 번 실행할 셸 명령 (`WTR_MAIN` · `WTR_PATH` · `WTR_BRANCH`) |
| `tmux-dev.layout` | 기본 레이아웃(저장소 값 → 전역 값). 레이아웃 설정 화면의 alt-enter 로 저장한다. 이것은 tmux-dev 의 설정이다 |

만드는 것은 `wtr add --porcelain [--base <ref>]` 다. 브랜치가 스택 워크트리에 들어 있으면(어디에도 체크아웃돼 있지 않은데 다른
워크트리가 품고 있다) 새로 만들지 않고 `--in-stack` 으로 그 워크트리를 받아 그 창을 연다. 확인 목록의 미리보기가 그것을 알린다.
만들 경로를 미리 보이는 데는 `wtr add -n -q --new-worktree` 를 쓴다.

베이스는 로컬 기본 브랜치(`origin/HEAD` 가 가리키는 이름, 없으면 main → master), 셸에서는 `--base`. 피커에서는 새 브랜치를
만들 때 확인 목록에서 베이스의 원격 쪽(`origin/main`)을 고를 수 있다 (그 한 번만. 베이스 자체는 그대로다).

## 띄우기

prefix S 와 같다 (session-picker.md "띄우기" 절): `run-shell -b "tmux-dev open worktree '#{client_name}' '#{pane_id}' #{q:pane_current_path}"`
→ 런처가 `new-pane -O -K -B none` 로 가운데에 띄운다. 피커는 패널이라 세션은 그 패널의 세션이다. 창만 고르므로 클라이언트를
옮기지 않는다(`select-window`). 피커 디렉토리와 상관없이 저장소는 세션 디렉토리에서 찾는다.

## 결정 기록 (2026-11-08~09)

1. **W 가 만드는 것은 윈도우다.** 워크트리는 그중 흔한 경우. 모드는 worktree · subdirectory · directory (사용자 정리).
2. **저장소 판정은 세션 디렉토리.** 패널 cwd 기준이던 것을 바꿨다. subdirectory 의 시작점도 같다.
3. **목록 순서**: 열린 창 → 최근 → 진행 중 워크트리 → 끝난 워크트리(merged, 흐리게) → 로컬 브랜치(진행 중 → 끝남) →
   `origin/*`, 묶음 안은 최근 커밋 순. 메인 체크아웃도 워크트리 행이다. 끝난 것이 아래로 가는 것은 마커를 읽은 뒤다
   (2026-11-09: 실제 dotfiles 에서 59행 중 48행이 끝난 에이전트 워크트리라 진행 중인 작업이 묻혔다).
4. **만들기는 먼저 확인한다.** 처음엔 푸터에서 물었고(enter / alt-l / esc), 2026-11-17 부터 겹쳐 뜬 만들기 목록이다(결정 14).
   예전 "후보가 없으면 Enter = 새 브랜치" 는 없앴다 (S 의 "enter 는 열기만, 만들기는 alt-enter" 와 같은 방향).
5. **백업 이름은 날짜 경로 + 충돌 시 -2, -3** (사용자 결정).
6. **머지 판정은 로컬 main 또는 origin/main + 백그라운드 fetch** (사용자 결정). main 동기화 질문은 없앴다.
7. **정리는 피커 안에서, 피커 유지.** 피커가 정리할 창 안에 있으면 다른 패널만 닫는다(modal pane 은 옮길 수 없다).
8. **pane 전환은 맨 마지막에.** 자기 창을 닫는 정리를 먼저 패널 친화적으로 바꾼 뒤 옮겼다.
9. **화면 문구는 영어**, 주석·문서는 한국어.
10. **행 표시 (2026-11-09)**: 마커를 위치 앞으로, 상태는 베이스 기준 하나(merged / new / +N), 업스트림은 미리보기로,
    위치 줄이기(표준 생략, claude:), 브랜치·원격 행에 나이와 제목, `dirty N`, 이름 칸 최대 30.
11. **키 (2026-11-09)**: tab·shift-tab 은 fzf 순정 다중 선택(정리에만), 모드는 alt-m·alt-M(S 도 같이), alt-a 는 merged 모두 선택(alt-s 는 모두 풀기),
    선택이 있을 때 ctrl-x 는 한꺼번에 정리. ctrl-[ 는 Esc 와 같은 바이트라 모드 키로 못 쓴다. 이전 모드·모두 풀기는 처음 alt-M·alt-A(Shift 면 반대)였다가
    사용자 요청으로 손이 편한 alt-n·alt-s 로 (키보드에서 m·a 바로 왼쪽·오른쪽 = 짝).
    이후 사용자 요청으로 alt-a·alt-s 를 ctrl-t 토글 하나로 합쳤다(alt-a 가 누르기 불편. ctrl-a 는 tmux prefix2 이자 fzf 기본이라 제외,
    ctrl-s 는 흐름 제어, ctrl-space 는 macOS 입력 소스 전환과 겹친다).
12. **정리는 고르는 목록으로 (2026-11-09)**: clean up / keep branch. 미머지 2차 확인은 clean up 에만 남긴다(결정 14 에서 없앰). 여러 개를 골랐으면
    같은 목록에 clean up N / keep branches(워크트리만, 브랜치 행은 건너뜀).
13. **빠른 제거 + 진행 표시 (2026-11-09)**: 휴지통(`.trash/`, 워크트리 모음 디렉토리 안)으로 `git worktree move` 한 뒤 백그라운드 삭제,
    정리는 tmux 서버 작업으로 돌리고 피커는 `every` 틱으로 진행을 보인다 (사용자 결정: "둘다").
14. **푸터는 묻지 않는다 (2026-11-17)**: 사용자 요구 "모든 선택이 끝날 때까지는 되돌아올 수 있어야 한다". 겹친 목록 뒤에
    푸터 확인이 오면(정리 → 미머지 확인) esc 가 겹친 목록을 건너뛰어 메인 목록으로 물러났다. 그래서 만들기 확인을 겹친 목록으로
    옮기고(alt-l 은 그 목록의 with layout 행으로 대체), 미머지 2차 확인은 "안전한 행을 맨 위에" 로 바꿨다(사용자: 권장대로).
    상태 `confirm`·`op`, 묻는 동안만 묶던 `focus`, 처리기마다의 "묻는 중인가" 분기가 모두 없어졌다.
    같이 고친 것: 마커 판정(`ctrl-t`, 한꺼번에 정리의 미머지 수)이 표시 칸을 `*merged*` 로 맞춰 경로·제목의 "unmerged" 에도
    걸렸다. 색까지(`${G}merged${R}`) 맞춘다.

15. **표지 대신 패널의 경로 (2026-11-24)**: 윈도우를 `@worktree`·`@dir` 로 찾던 것을 패널의 시작·현재 경로로 바꿨다("윈도우 찾기" 절).
    사용자 질문 "이 표지는 꼭 필요할까? window 나 pane 을 이동하고 break/join 을 하는 환경에서도 유용할까?" 에서 시작했다.
    정한 것: 주인은 현재 경로 먼저·시작 경로로 물러남, 여럿이면 가장 앞 번호의 윈도우, 디렉토리는 정확히 같을 때만, 정리는
    패널 단위·지금 세션(다른 세션의 패널까지 닫는 것은 따로 정한다). `@worktree` 쓰기는 handoff 가 경로로 찾게 된 뒤 같이 뗐다.
16. **레이아웃은 만들기 목록에서 묻지 않는다 (2026-11-29)**: `create with layout…` 행과 목록 안의 `alt-l` 을 없앴다. 결정 14 가
    푸터의 alt-l 선택지를 그 행으로 옮겼던 것을 뒤집는다(결정 14 의 본뜻인 "esc 는 한 단계씩, 푸터는 묻지 않는다" 는 그대로다).
    시작점(#231)이 같은 목록에 들어오면서 한 목록이 두 가지를 묻게 됐다는 사용자 지적에서 시작했다. 레이아웃은 피커의
    설정이 됐다(session-picker.md "레이아웃은 설정이다").
17. **확인은 디스크에 남는지가 정한다 (2026-11-29)**: 만들기 목록을 S·W 공용의 확인 목록으로 바꿨다(`lib/picker.sh`). 결정 4
    "만들기는 먼저 확인한다" 는 "후보가 없으면 Enter = 새 브랜치" 이던 때의 것이고, 그 뒤 alt-enter 가 만들기의 진입이 됐는데도
    워크트리 만들기 전체에 걸려 있었다. 사용자가 다시 세운 규칙: enter 는 고른 것·alt-enter 는 친 것(키는 대상을 정한다),
    디스크에 무언가 남는 동작은 어느 키든 겹친 목록을 한 번 거친다, alt-enter 는 있는 것을 열 때도 무엇이 될지 알리고 확인받는다.
    그래서 워크트리가 있는 이름의 alt-enter 도 목록을 거치게 됐고(`open window` / `back`), 목록에 `back` 행이 생겼다.
    검토했다가 두지 않은 것: 작은 Yes/No 팝업(fzf 는 `--margin` 으로 작게 그릴 수 있지만 뒤에 메인 목록이 비쳐 보이지 않아 얻는
    것이 없다. 같은 틀에 두면 미리보기 자리가 생긴다), alt-enter 는 확인 없이 바로 만들기(친 이름이 이미 있는 브랜치일 때 푸터의
    약속과 결과가 달라진다).
18. **워크트리의 일은 `wtr` 에 맡긴다 (2026-12-07)**: 위치 규칙, 만들기, 목록, 상태, dirty·서브모듈 검사, 휴지통, 보관을 워크트리
    도구 `wtr` 로 옮기고 피커는 그것을 이름으로 부른다(`--porcelain` 만 읽는다. source 하지 않는다). 같은 일이 handoff 와 `wtp` 에도
    따로 구현돼 있었고 기본 자리도 서로 달랐다(`docs/wtr.md` "왜 만드나"). 피커에 남는 것은 화면과 tmux 쪽(윈도우 찾기·열기·패널
    닫기)이다. `wtr` 가 없으면 대신 하지 않고 멈춘다. 같이 없앤 것: `--path`, `--archived`, `--empty-trash`, Claude 훅
    (`--hook-create`·`--hook-remove`. claude-code.md), `tmux-dev.worktree.*` 설정, 행 상태 캐시. 자세히는 "정리", "머지 판정",
    "워크트리 위치와 만들기" 절의 2026-12-07 항목.
19. **이름을 칠 때는 콜백을 띄우지 않는다: 경로 스위치 (2026-12-18)**: prefix S 의 결정 19(session-picker.md)를 W 에 옮겼다.
    worktree 모드는 늘 퍼지라 `change` 콜백이 하던 일이 `first` 와 푸터 문구뿐이었다. 이제 `change` 는
    `first+trigger(f10,f11,f12)` 이고 콜백(`f12`)은 디렉토리 두 모드에서 검색어에 `/` 나 `~` 가 있을 때만 돈다.
    - 키 넷(`lib/worktree-events.sh` 의 "경로 스위치"): `f12` 콜백, `f9` 는 `f12` 를 켠다(`/` `~` `ctrl-y` 가 `trigger` 한다),
      `f10`·`f11` 은 worktree·디렉토리 모드의 키 안내 푸터. 안내 문구가 모드마다 달라 둘이다(fzf 는 바인딩의 액션을 바꿀 수 없다).
      피커의 `start` 와 모드를 바꾸는 `to_mode` 가 지금 모드의 것만 켠다. worktree 모드에서는 `f9` 가 꺼져 있어
      `feature/x` 같은 브랜치 이름의 `/` 로도 콜백이 켜지지 않는다. `ctrl-y` 를 풀지 않고 `f9` 를 두는 까닭: 순정 yank 는 남겨야 한다.
    - `change` 콜백에 기대던 둘을 옮겼다. ctrl-t(검색어가 있으면 지운 뒤 merged 를 고른다): 검색어를 지우는 `change` 가 푸터를
      안내로 바꾸고, 그 뒤에 오는 `result` 가 "selected N merged" 로 덮는다(실제 fzf 로 확인). 정리 뒤 검색어 지우기: `cleanup_tick`
      이 `clear-query` 앞에서 `f10` 을 끄고, 이어서 오는 `load`(마커 목록으로 바꿔 끼우는 `on_marks`)가 다시 켠다. 그래서 결과
      푸터가 남고 다음 키에 안내로 돌아온다. 상태 `after_cleanup` 은 없앴다.
    - 같이 고친 것: 디렉토리 모드에서 경로를 친 채 worktree 모드로 바꾸면 접두 일치가 남아 다음 키까지 목록이 비어 보였다.
      `to_mode` 가 친 글자 그대로의 퍼지 검색(`search:<검색어>`)으로 되돌리고, 반대로 디렉토리 모드로 갈 때는 스위치를 켜고 접두
      일치를 건다. `--on marks` 는 빠른 길로 옮겼다(저장소 문맥이 필요 없다. 이 머신에서 34ms → 13ms, git 2개와 cut 1개가 빠진다).
    - 대가: 푸터의 "alt-enter create branch 'x' from main" 이 없다(S 와 같다). 친 이름은 입력창에 있고, 브랜치와 시작점은
      alt-enter 뒤의 확인 목록이 말한다. 걸리는 행이 없을 때의 enter 는 여전히 그 문구로 안내한다.

## 구현 구조와 시험

- `libexec/executable_tmux-dev-worktree`: `wtr` 를 부르는 곳(`wt_add`, `wt_dir`, `rm_dry`), 후보(`rows_worktree`, `rows_dir`), 화면,
  콜백(`--on …`), 미리보기, 피커, 실행(`apply_decision`, `open_target`), 정리(`clean_items`). 2026-12-07 전에는 저장소·경로 규칙,
  머지 판정, Claude Code 훅도 여기 있었다. 공용은 `lib/picker.sh`, 탐색은 `lib/dirs.sh`,
  레이아웃은 `lib/layout.sh`, 윈도우 찾기(패널의 주인)는 `lib/panes.sh`. 자주 도는 콜백(`change`·`result`·`enter`·`marks`)과 그것이 쓰는 푸터·모드 함수는 `lib/worktree-events.sh`
  (진입 스크립트 머리의 빠른 길이 이것만 읽고 끝낸다. 아래 2026-11-23).
- 콜백은 `--on <이벤트>` 로 같은 스크립트를 다시 부른다. 매번 새 프로세스라 문맥을 다시 갖춰야 하는데, 그 문맥은 세 가지다.
  - **피커가 정해 둔 값** (상태 `session`·`base`·`root`·`mode`): `pick` 이 뜰 때 한 번 쓰고 `picker_ctx` 가 읽는다. bash 내장
    `read` 라 프로세스를 띄우지 않는다. 피커가 떠 있는 동안 바뀌지 않는 것만 둔다. `base` 는 브랜치 이름만 고정하고 그 커밋은
    늘 새로 읽는다.
  - **저장소 문맥** (`repo_try`: `WT_LIST`·`MAIN`. 전에는 `COMMON`·`NAME` 도): git 을 여러 번 띄우고 워크트리 수만큼 느려진다. 워크트리
    목록은 피커가 떠 있는 동안에도 바뀌므로(만들기·정리) 쓸 때마다 새로 읽는다. `in_session_dir` = `picker_ctx` + `repo_try`.
  - **이벤트 값**: fzf 가 주는 환경변수(`FZF_QUERY` 등)와 인자(커서 행).
- **자주 도는 콜백은 가볍게 (2026-11-22).** `change`(키마다)와 `result`(검색마다)는 `picker_ctx` 만 쓰고 저장소 문맥을 만들지
  않는다. 진입 스크립트 머리의 빠른 길(2026-11-23 부터. 그 전에는 `--on` 디스패처의 `case` 한 줄)이 그 목록이고, 거기 없는 콜백은 모두 저장소 문맥까지 만든다(기본이 안전한 쪽).
  - 왜: `change` 는 `transform`(동기)이라 콜백이 도는 동안 fzf 가 다음 키를 받지 않는다. 전에는 모든 콜백이 `tmux
    display-message` + `repo_try` + `default_base` 로 프로세스 8개를 띄워 키마다 약 120ms 가 걸렸다(워크트리 95개. 1개여도
    90ms). 콜백 시간이 키 간격을 넘으면 입력이 쌓인다: 워크트리 61개에서 10타를 62ms 간격으로 치면 마지막 글자가 328ms 뒤에
    떴고(마커 목록이 끝난 뒤), 피커가 뜨자마자 치면(마커 계산·fetch 대기와 겹친다) 약 690ms 뒤였다. 지금은 각각 18ms,
    27ms 다. 남는 약 30ms 는 bash 기동과 스크립트를 읽는 비용이다(prefix S 의 `change`, `--cleanup-tick` 과 같다).
    2026-12-18 부터는 이름을 칠 때 `change` 콜백 자체가 뜨지 않는다(결정 19).
  - 규칙: 이 둘의 콜백은 상태 파일과 fzf 환경변수만 읽는다. git·tmux 를 띄우지 않고, 저장소 변수를 쓰지 않는다(비어 있어서
    `set -u` 로 죽는데, 죽은 콜백은 빈 줄을 낼 뿐이라 화면으로는 알기 어렵다). `result` 의 없는 경로 판정(`classify` 의 git
    한 번, 백그라운드)만 예외다. `test/tmux-dev/run` 이 가짜 git·tmux 를 PATH 앞에 두고 모드 × 검색어마다 확인한다.
  - 같이 고쳐진 것: `-t`·`--base` 로 띄운 피커에서 콜백은 그 값을 받지 못해 푸터·마커·미리보기가 기본 base 로 계산됐다
    (만들기만 `--base` 를 썼다). 이제 콜백·목록·미리보기·정리 작업이 모두 상태의 값을 본다.
  - 버린 안: (1) `change` 를 `bg-transform` 으로: 늦게 끝난 옛 검색어의 결과가 새 푸터를 덮는다(시험으로 확인). 막으려면
    `bg-cancel` 이 필요한데 그것은 fetch 대기도 끊는다(머지 판정 절). (2) worktree 모드에서 `change` 를 푼다: 검색어가 바뀌어도
    fzf 는 커서를 같은 순번에 두므로(시험으로 확인) `first` 가 필요하고, `change` 는 푸터의 일시 메시지를 지우는 일도 한다.
    "치는 동안 alt-enter 가 할 일을 푸터에 보인다"(session-picker.md)도 뒤집어야 한다. (3) `change` 만의 빠른 경로와 base
    캐시: 값의 출처가 둘이 된다.
- **브랜치·워크트리가 많은 저장소에서 입력이 멈추던 것 (2026-11-23).** 로컬 브랜치 1200 · 원격 1500 · 워크트리 40 에서
  잰 값(리눅스 4코어. macOS 는 프로세스 기동이 더 비싸 차이가 더 크다).
  - 목록이 브랜치 수의 제곱으로 느렸다: 행마다 이름 → 커밋을 브랜치 배열 전체 비교로 찾고(원격 1500 × 로컬 1200), 행마다
    `$(trim …)` 서브셸을 띄웠다. 마커 없는 첫 목록이 **11초**였다(그동안 목록이 비어 있다). 지금은 워크트리에 체크아웃된
    브랜치만 작은 표(`wt_branch`)로 찾고, 워크트리 없는 브랜치는 행과 커밋을 같은 인덱스로 두고, 원격 거르기는 awk 해시로,
    잘라내기는 `trim_to`(전역 `TRIM`)로 한다: **0.34초**, 출력은 바이트까지 같다.
  - 마커를 다시 읽을 때마다 브랜치마다 git 이 한두 번 떠서(캐시가 있어도 `rev-list --count`, `reflog`) 코어 수만큼 동시에 몇 초씩
    CPU 를 다 썼다. 그동안 키마다 도는 동기 콜백과 미리보기가 밀려 입력이 멈춘 것처럼 느껴졌다. 이제 (1) 브랜치 상태를
    `~/.cache/tmux-dev/marks/<브랜치 커밋>-<이름>` 에 "<기준 커밋> <상태>" 로 캐시해서, 워크트리 없는 브랜치는 캐시가 맞으면
    fork 하지 않는다(다시 읽기 4.7초 → 0.6초. 남은 것은 워크트리의 dirty). `+N` 만은 머지된 PR 목록이 새로 왔을 수 있어
    `pr_merged` 를 다시 본다. (2) `--list worktree --marks` 는 `renice -n 10` 으로 돈다(자식 git 도 물려받는다).
    (2026-12-07: (1)의 행 캐시는 없어졌다. 상태는 `wtr ls --status` 가 내고 캐시는 `git-merged` 의 것뿐이다. "머지 판정" 절.)
  - 키마다 도는 콜백이 스크립트 전체(1700줄 + lib 넷)를 읽느라 23ms 였다(빈 bash 2ms). `change`·`result`·`enter` 와 그것이 쓰는
    함수를 `lib/worktree-events.sh` 로 옮기고, 진입 스크립트 머리에서 common·picker·events 만 읽은 뒤 바로 처리하고 끝낸다
    (bash 는 읽는 대로 실행하므로 `exit` 뒤는 파싱하지 않는다). `change` 7ms, `enter` 37ms → 8ms(저장소 문맥이 필요 없었다:
    상태만 쓰고 `accept`). 위의 버린 안 (3)과 다른 점: 함수는 한 곳(events)에만 있고 값의 출처도 그대로 상태다.
  - 미리보기에 debounce(`sleep 0.12; …`). fzf 는 커서가 옮겨지면 돌던 미리보기를 끊으므로, 치는 동안에는 미리보기의 git
    (status, log, 머지 판정)이 아예 뜨지 않는다.
- **고친 경쟁 상태**: 목록 마커와 미리보기가 같은 patch-id 집합을 동시에 계산할 때 먼저 끝난 쪽의 `find -delete` 가 다른 쪽
  임시 파일을 지워 `mv` 가 실패(`set -e`)하고 목록이 통째로 비었다. 임시 파일(`<커밋>.<pid>`)은 정리 대상에서 빼고 `mv` 실패도 넘긴다.
- **시험**: 격리 tmux 서버(`tmux -L`) + `script` 가짜 클라이언트(stdin 은 끝나지 않는 파이프) + 임시 bare 원격·저장소 +
  `XDG_*_HOME` 임시 디렉토리. 피커는 창이나 modal 패널에 띄우고 `send-keys` / `capture-pane` 으로 본다. 함정: 다른 클론에서
  만든 커밋 cherry-pick 이 조용히 실패한다 → 같은 저장소에서 `checkout -b tmp origin/main; cherry-pick; push HEAD:main`.
- **자동 확인**: `test/tmux-dev/run` (저장소 맨 위. `home/` 밖이라 배포되지 않는다). tmux·fzf 없이 콜백만 실행해 자주 도는
  콜백의 규칙을 본다. 화면 동작은 위의 격리 서버 시험으로 본다.
  `test/tmux-dev/windows` 는 다른 소켓의 실제 tmux 서버와 버리는 저장소로 윈도우 찾기와 정리가 닫는 패널을 본다
  (fzf 없이 셸 호출과 `--cleanup-job` 으로. 피커 패널이 필요한 항목만 가짜 fzf 로 런처를 돌린다).
  두 테스트 모두 저장소의 `wtr`·`git-merged`·`git-shelf` 를 임시 `bin/` 의 래퍼로 PATH 앞에 둔다(이름으로 부르는 계약 그대로).
  `run` 의 `wtr` 래퍼는 호출을 기록해서, 자주 도는 콜백이 git·tmux 와 함께 `wtr` 도 띄우지 않는지 본다.
