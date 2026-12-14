# 레퍼런스

tmux-dev 의 키, 명령줄, 설정, 파일, 화면 표시를 찾아보는 문서다. 사용 절차는 [작업별 안내](how-to.md)를 본다.

- [tmux 키](#tmux-키)
- [키](#키)
  - [공통 키](#공통-키)
  - [prefix S 피커](#prefix-s-피커)
  - [prefix W 피커](#prefix-w-피커)
  - [겹쳐 뜨는 목록](#겹쳐-뜨는-목록)
- [명령줄](#명령줄)
- [설정](#설정)
  - [tmux 사용자 옵션](#tmux-사용자-옵션)
  - [git config](#git-config)
  - [환경 변수](#환경-변수)
- [레이아웃](#레이아웃)
- [파일 위치](#파일-위치)
- [목록 표시](#목록-표시)
- [tmux 객체에 붙이는 옵션](#tmux-객체에-붙이는-옵션)

---

## tmux 키

| 키 | 동작 | 순정 짝 |
|---|---|---|
| `prefix S` | 디렉토리 → 세션 피커 | `prefix s` (세션 목록) |
| `prefix W` | 지금 세션에 윈도우를 여는 피커 | `prefix w` (윈도우 트리) |

키는 [`@tmux-dev-project-key`, `@tmux-dev-worktree-key`](#tmux-사용자-옵션)로 바꾼다. 피커가 떠 있는 동안에는 prefix 를 포함한
모든 키가 피커로 가므로 피커를 겹쳐 띄울 수 없다.

## 키

피커는 fzf 다. 아래에 없는 키(커서 이동, 검색어 편집 등)는 fzf 기본 동작을 따른다. 피커 안에서 `alt-h` 를 누르면 키 안내가 미리보기 자리에 나온다.

### 공통 키

| 키 | 동작 |
|---|---|
| `enter` | 고른 것(커서 항목)을 연다 |
| `alt-enter` | 친 것을 연다. 없으면 만든다 |
| `alt-l` | 레이아웃 설정 화면. 아무것도 열지 않는다 |
| `alt-m` / `alt-n` | 다음 / 이전 모드. 맨 위의 모드 이름을 클릭해도 된다 |
| `alt-p`, `ctrl-/` | 미리보기 위치: 오른쪽 → 아래 → 숨김 |
| `alt-h` | 키 안내 열기 / 닫기 |
| `esc` | 닫기. 겹쳐 뜬 목록에서는 한 단계 뒤로, 확인 중에는 취소 |
| `ctrl-c` | 언제나 닫기 |

### prefix S 피커

| 키 | 동작 |
|---|---|
| `enter` | 커서 항목의 세션으로 (없으면 만든다). 걸리는 항목이 없으면 벨과 안내. 경로를 쳤고 그 경로가 있으면 연다 |
| `alt-enter` | 친 것으로. 이름이면 새 디렉토리(`repository` 모드는 `git init` 까지) → [위치 목록](#겹쳐-뜨는-목록). 경로면 [확인 목록](#겹쳐-뜨는-목록): 없으면 `create <경로>`, 이미 있으면 `open <경로>` |
| `ctrl-]` | 커서 항목의 경로를 검색어에 채운다 |
| 더블클릭 | `enter` 와 같다 |

모드: `repository`(메인 체크아웃만) ↔ `directory`(모든 디렉토리).

### prefix W 피커

| 키 | 모드 | 동작 |
|---|---|---|
| `enter` | 전부 | 커서 항목의 윈도우로. 창은 바로 만든다. 워크트리를 새로 만들어야 하면 확인 목록이 먼저 뜬다 |
| `alt-enter` | `worktree` | 친 이름으로. 늘 확인 목록이 먼저 뜬다: 새 이름이면 새 브랜치 + 워크트리, 이미 있는 브랜치면 그 워크트리, 워크트리가 있으면 그 창 |
| `alt-enter` | `subdirectory`, `directory` | 친 것으로. 이름이면 새 디렉토리 → 위치 목록. 경로면 확인 목록 (`prefix S` 와 같다) |
| `ctrl-x` | `worktree` | 커서 항목 정리. 선택이 있으면 선택 전체 |
| `tab` / `shift-tab` | `worktree` | 선택 / 해제 (정리에만 쓴다) |
| `ctrl-t` | `worktree` | 선택이 없으면 `merged` 항목 모두 선택, 있으면 모두 해제 |
| `ctrl-]` | `subdirectory`, `directory` | 커서 항목의 경로를 검색어에 채운다 |

### 겹쳐 뜨는 목록

어느 목록이든 `esc` 는 그 목록을 띄운 화면으로 한 단계 돌아간다. 실제로 일을 하는 것은 마지막에 고를 때뿐이다.

| 목록 | 여는 키 | `enter` | `alt-enter` | `esc` |
|---|---|---|---|---|
| 레이아웃 설정 | `alt-l` | 이 피커 동안 이 레이아웃을 쓴다 | 기본값으로 저장 (저장소 / 전역) | 돌아가기 |
| 위치 | `alt-enter` | 여기에 만들고 열기 | – | 돌아가기 |
| 확인 | 디스크에 무언가 남는 `enter`(워크트리를 만들어야 하는 행), `worktree` 모드의 `alt-enter`, 경로를 친 `alt-enter` | 고른 행대로 한다 (`back` 은 돌아가기) | – | 돌아가기 |
| 정리 | `ctrl-x` | 고른 방법으로 정리 | – | 돌아가기 |

목록 하나는 한 가지만 묻는다. 레이아웃은 어느 목록에서도 묻지 않는다: 메인 목록의 `alt-l` 로 따로 정한다.

레이아웃 설정 화면의 행:

| 행 | `enter` |
|---|---|
| `default` | 고른 것을 풀고 기본값을 쓴다. 옆에 지금 기본값과 출처(`repository` · `global` · `built-in`)가 나온다 |
| 레이아웃 이름 | 이 피커가 떠 있는 동안 그 레이아웃을 쓴다. 메인 목록의 제목에 `layout: <이름>` 이 붙는다 |

`●` 는 지금 쓰는 것, `default ·` 는 기본값인 레이아웃이다. `alt-enter` 는 커서의 레이아웃을 기본값으로 저장한다. 저장소가 있으면
`this repository` / `global` 가운데 고르고, 없으면 전역에 저장한다. 저장해도 이번에 쓸 레이아웃은 바뀌지 않는다.

확인 목록 (prefix W, `worktree` 모드). 디스크에 무언가 남는 동작은 실행 전에 이 목록을 한 번 거친다. 제목이 상황을 말하고,
미리보기에 디스크에 남는 것(브랜치, 워크트리 경로), 레이아웃, setup 명령이 나온다. 맨 끝 행은 늘 `back` 이다.

| 어떻게 왔나 | 제목 | 행 |
|---|---|---|
| 로컬 브랜치 행의 `enter` | `'x' has no worktree yet` | `create worktree` |
| 원격 브랜치 행의 `enter` | `'x' is only on the remote (origin/x)` | `create x tracking origin/x` |
| missing 행의 `enter` | `the worktree of 'x' is missing` | `recreate worktree` (detached 였으면 `prune the missing worktree`) |
| `alt-enter`, 새 이름 | `new branch 'x'` | `create from origin/main · …`, `create from main` |
| `alt-enter`, 이미 있는 브랜치 | `branch 'x' already exists · no worktree yet` | `create worktree` |
| `alt-enter`, 원격에만 있는 브랜치 | `'x' already exists on the remote (origin/x)` | `create x tracking origin/x` |
| `alt-enter`, 워크트리가 있는 이름 | `'x' already has a worktree` | `open window` (만드는 것이 없다) |

경로를 친 `alt-enter` 의 확인 목록 (prefix S, prefix W 의 `subdirectory`·`directory` 모드):

| 친 경로 | 제목 | 행 |
|---|---|---|
| 없다 | `new repository <경로>` (`repository` 모드) · `new directory <경로>` | `create <경로>` (`repository` 모드는 `· git init`) |
| 있다 | `<경로> already exists` (워크트리면 `· a worktree`) | `open <경로>` (만드는 것이 없다) |
| 파일이거나, 중간 경로가 파일이거나, 쓸 수 없다 | – | 목록이 뜨지 않는다. 푸터에 이유가 나온다 |

이름을 친 `alt-enter` 는 위치 목록이 확인을 겸하므로 확인 목록이 뜨지 않는다.

새 브랜치의 시작점:

| 행 | 새 브랜치가 갈라지는 곳 |
|---|---|
| `create from origin/main · …` | 베이스의 원격 쪽(업스트림, 없으면 `origin/<베이스>`). 그런 원격 브랜치가 있을 때만 나오고, 나오면 첫 행(기본)이다. 뒤에 로컬과의 차이(`same commit as main` · `N ahead of main` · `N behind main`)가 붙는다. 업스트림은 잡지 않는다 |
| `create from main` | 로컬 베이스 브랜치 (원격 쪽이 없으면 첫 행) |

정리 목록의 항목:

| 항목 | 하는 일 |
|---|---|
| `clean up` | 패널 닫기 → 워크트리 제거 → 브랜치 보관 → 브랜치 삭제 |
| `keep branch` | 패널 닫기 → 워크트리 제거. 브랜치는 남긴다 |
| `back` | 아무것도 하지 않는다. 머지 안 된 브랜치만 있는 행에서 맨 위에 온다 |
| `clean up N` / `keep branches` | 선택이 있을 때. 정리할 수 없는 항목은 건너뛰고 이유별 개수를 보여 준다 |

머지 안 된 브랜치가 있으면 다시 묻지 않는 대신 안전한 행(`keep branch`, 없으면 `back`)이 맨 위에 오고 `clean up` 에
`(+N not in main) · branch archived` 가 붙는다. 지우려면 커서를 내려 고른다.

---

## 명령줄

`tmux-dev` 는 `~/.config/tmux/plugins/tmux-dev/bin/tmux-dev` 다.

```
tmux-dev project  [옵션] [디렉토리]
tmux-dev worktree [옵션] [브랜치 | 워크트리 경로 | 디렉토리]
tmux-dev open <project|worktree> <클라이언트> <패널> <디렉토리>
tmux-dev help
```

### tmux-dev project

| 형식 | 동작 |
|---|---|
| `tmux-dev project` | 피커 |
| `tmux-dev project <디렉토리>` | 그 디렉토리의 세션으로. 있는 디렉토리만 받는다. 최근 기록에 남기지 않는다 |
| `--layout <이름>` | 새 세션의 레이아웃 |
| `--layouts` | 레이아웃 목록 출력 |
| `--list [repo\|dir\|loc]` | 후보 목록만 출력 (디버그) |
| `--help` | 도움말 |

### tmux-dev worktree

| 형식 | 동작 |
|---|---|
| `tmux-dev worktree` | 피커 |
| `tmux-dev worktree <브랜치>` | 그 브랜치의 윈도우로. 브랜치·워크트리가 없으면 묻고 만든다 |
| `tmux-dev worktree <워크트리 경로>` | 그 워크트리의 윈도우로 |
| `tmux-dev worktree <디렉토리>` | 그 디렉토리의 윈도우로 (tmux 안에서만) |
| `--base <ref>` | 새 브랜치의 베이스. 기본: 로컬 기본 브랜치. 원격 브랜치(`origin/main`)를 주면 새 브랜치에 업스트림을 잡지 않는다 |
| `--layout <이름>` | 새 윈도우의 레이아웃 |
| `--layouts` | 레이아웃 목록 출력 |
| `-t <세션>` | 윈도우를 만들 세션. 기본: 지금 클라이언트의 세션 |
| `--list [worktree\|subdirectory\|directory] [--marks]` | 후보 목록만 출력 (디버그) |
| `--help` | 도움말 |

tmux 밖에서 실행하면 윈도우를 만들지 않고 워크트리만 만든 뒤 경로를 출력한다.

워크트리를 만들고 지우는 것은 워크트리 도구 `wtr` 가 하고(`~/.jongwan/bin/wtr`. [`docs/wtr.md`](../wtr.md)), 브랜치 보관은
`git shelf` 가 한다. `tmux-dev worktree` 는 그것을 이름으로 부른다: PATH 에 없으면 `wtr is not on PATH` 로 멈춘다.
윈도우와 상관없는 일은 그 명령을 직접 쓴다. 예전의 `--path` · `--archived` · `--hook-create` · `--hook-remove` 는 없어졌다.

| 하려는 것 | 명령 |
|---|---|
| 워크트리가 만들어질 경로 보기 | `wtr add -n <브랜치>` |
| 워크트리·브랜치 목록과 상태 | `wtr ls -a --status` (하나를 자세히: `wtr status <브랜치>`) |
| 창 없이 워크트리만 만들기 / 지우기 | `wtr add <브랜치>` / `wtr rm <브랜치>` |
| 보관한 브랜치 목록 / 되살리기 | `git shelf ls` / `git shelf restore <브랜치>` |

### tmux-dev open

`prefix S`·`prefix W` 가 `run-shell` 로 부르는 내부 런처다. 피커를 modal floating pane 으로 화면 가운데에 띄운다. 직접 부를 일은 없다.

---

## 설정

### tmux 사용자 옵션

tmux.conf 에서 `run-shell .../tmux-dev.tmux` 줄 **앞에** 둔다.

| 옵션 | 기본값 | 뜻 | 적용 시점 |
|---|---|---|---|
| `@tmux-dev-project-key` | `S` | `prefix S` 의 키 | tmux.conf 다시 읽을 때 |
| `@tmux-dev-worktree-key` | `W` | `prefix W` 의 키 | tmux.conf 다시 읽을 때 |
| `@tmux-dev-popup-size` | `85%,75%` | 피커 너비,높이 (`%` 또는 칸) | 키를 누를 때 |
| `@tmux-dev-layout` | `plain` | 기본 레이아웃. git 설정(저장소·전역)에 값이 없을 때 쓴다 | 키를 누를 때 |
| `@tmux-dev-scan-cache` | `off` | `on` 이면 홈 탐색 결과를 캐시해 바로 띄우고, 다음에 쓸 캐시는 뒤에서 새로 쓴다 (prefix S, prefix W 의 디렉토리 모드, 위치 피커) | 키를 누를 때 |
| `@float-style` | `popup-style` 값 | 피커 배경·글자 스타일 (tmux.conf 공용 옵션) | 키를 누를 때 |

### git config

전역(`--global`)과 저장소별 값 모두 된다. 워크트리는 메인 체크아웃과 값을 공유한다.

| 키 | 기본값 | 뜻 |
|---|---|---|
| `tmux-dev.layout` | (없음) | 기본 레이아웃. 저장소 값이 전역(`--global`) 값보다, 전역 값이 tmux 옵션 `@tmux-dev-layout` 보다 앞선다. 피커의 레이아웃 설정 화면이 쓰는 자리다 |
| `tmux-dev.dev` | (없음) | dev 서버 패널에서 실행할 명령 |

워크트리의 자리와 셋업 명령은 tmux-dev 가 아니라 `wtr` 의 설정이다 (`wtr info` 로 본다. 자세히: [`docs/wtr.md`](../wtr.md)의 "설정과 파일").
예전의 `tmux-dev.worktree.*` 는 읽지 않는다. 남아 있으면 `wtr info` 가 알린다.

| 키 | 기본값 | 뜻 |
|---|---|---|
| `wtr.location` | `central` | `central` 또는 `sibling` |
| `wtr.root` | `$XDG_DATA_HOME/wtr/worktrees` | `central` 의 모음 디렉토리 |
| `wtr.name` | 메인 체크아웃의 디렉토리 이름 | 모음 안에서 이 저장소가 쓰는 이름 |
| `wtr.setup` | (없음) | 새 워크트리 안에서 한 번 실행할 셸 명령 |

워크트리 경로 규칙:

| `location` | 경로 |
|---|---|
| `central` | `<root>/<name>/<브랜치의 / 를 - 로>` |
| `sibling` | `<저장소 부모>/<name>.worktrees/<브랜치의 / 를 - 로>` |

`wtr.setup` 이 받는 환경 변수: `WTR_MAIN`, `WTR_PATH`, `WTR_BRANCH`.

규칙은 새로 만들 때만 쓰인다. 이미 있는 워크트리는 어디에 있든(예전 자리 `~/.local/share/tmux-dev/worktrees`, Claude Code 의
`.claude/worktrees`, 손으로 만든 것) 목록에 나오고 열리고 정리된다.

### 환경 변수

주로 시험용이다. 평소에는 바꿀 필요가 없다.

| 변수 | 기본값 | 뜻 |
|---|---|---|
| `TMUX_DEV_LAYOUT` | `plain` | 기본 레이아웃. 런처가 `@tmux-dev-layout` 값으로 채운다 |
| `TMUX_DEV_SCAN_ROOT` | `$HOME` | 디렉토리 탐색 시작점 |
| `TMUX_DEV_IGNORE` | `$XDG_CONFIG_HOME/tmux-dev/ignore` | 탐색 제외 파일 |
| `TMUX_DEV_HISTORY` | `$XDG_STATE_HOME/tmux-dev/history` | `prefix S` 최근 기록 |
| `TMUX_DEV_CACHE` | `$XDG_CACHE_HOME/tmux-dev` | 홈 탐색 결과 캐시 (`@tmux-dev-scan-cache`) |

---

## 레이아웃

| 이름 | 배치 | 포커스 |
|---|---|---|
| `plain` | 셸 하나 **(기본값)** | 셸 |
| `ide` | 왼쪽 셸 / 오른쪽 nvim | 셸 |
| `ide-dev` | 왼쪽 셸 / 오른쪽 위 nvim, 오른쪽 아래 dev 서버 (30%) | 셸 |
| `nvim` | nvim 하나 | nvim |
| `nvim-dev` | 위 nvim / 아래 dev 서버 (25%) | nvim |

```
plain                  ide                    ide-dev                nvim-dev
┌──────────────────┐   ┌─────────┬────────┐   ┌─────────┬────────┐   ┌──────────────────┐
│ shell            │   │ shell   │ nvim   │   │ shell   │ nvim   │   │ nvim             │
│                  │   │         │        │   │         ├────────┤   ├──────────────────┤
│                  │   │         │        │   │         │ dev    │   │ dev server       │
└──────────────────┘   └─────────┴────────┘   └─────────┴────────┘   └──────────────────┘
```

피커의 레이아웃 설정 화면(`alt-l`)과 `tmux-dev project --layouts` 로도 볼 수 있다.

결정 순서 (앞이 이긴다):

| 순서 | 출처 | 범위 |
|---|---|---|
| 1 | 피커의 레이아웃 설정 화면(`alt-l`)에서 고른 것, 명령줄 `--layout` | 이번 한 번 (피커는 떠 있는 동안) |
| 2 | `git config tmux-dev.layout` | 저장소 |
| 3 | `git config --global tmux-dev.layout` | 전역 |
| 4 | tmux 옵션 `@tmux-dev-layout` | 전역 (설정 파일) |
| 5 | `plain` | 내장 |

레이아웃은 창·세션을 **새로 만들 때** 한 번 적용한다. 이미 열린 창으로 갈 때는 적용하지 않는다.

개인 레이아웃은 `~/.config/tmux-dev/layouts.sh` 에서 `layout_<이름>()` 함수와 `layout_register <이름> <설명> <그림>` 으로 추가한다.
([나만의 레이아웃 추가하기](how-to.md#나만의-레이아웃-추가하기))

---

## 파일 위치

XDG 기본 디렉토리를 종류별로 쓴다.

| 종류 | 경로 | 내용 | dotfiles 관리 |
|---|---|---|---|
| 프로그램 | `~/.config/tmux/plugins/tmux-dev/` | 스크립트와 설계 문서 | 함 |
| 설정 | `~/.config/tmux-dev/ignore` | 탐색 제외 패턴 (gitignore 문법) | 처음 한 번만 만든다 |
| 설정 | `~/.config/tmux-dev/layouts.sh` | 개인 레이아웃 | 안 함 |
| 상태 | `~/.local/state/tmux-dev/history` | `prefix S` 로 고른 곳 (최근 순, 500줄) | 안 함 |
| 상태 | `~/.local/state/tmux-dev/windows` | `prefix W` 로 연 디렉토리 | 안 함 |
| 상태 | `~/.local/state/tmux-dev/parents` | 위치 목록으로 무언가를 만든 곳 | 안 함 |
| 데이터 | `~/.local/share/wtr/worktrees/<저장소>/<브랜치>` | 워크트리 (`central`). `wtr` 의 자리다 | 안 함 |
| 캐시 | `~/.cache/git-merged/{merged,index,prs}/` | 머지 판정 결과, main 쪽 patch-id 인덱스(저장소·베이스당 파일 하나), 머지된 GitHub PR 목록(저장소당 파일 하나). `git-merged` 의 것이다. 지워도 다시 계산한다 | 안 함 |
| 캐시 | `~/.cache/tmux-dev/scan/` | 홈 탐색 결과 (`@tmux-dev-scan-cache` 가 `on` 일 때). 지워도 된다 | 안 함 |

저장소 안 소스 위치:

| 경로 | 내용 |
|---|---|
| `home/dot_config/tmux/plugins/tmux-dev/executable_tmux-dev.tmux` | 진입 스크립트 (키 등록) |
| `home/dot_config/tmux/plugins/tmux-dev/bin/executable_tmux-dev` | 명령 진입점 |
| `home/dot_config/tmux/plugins/tmux-dev/libexec/` | 서브커맨드 (`project`, `worktree`, `open`) |
| `home/dot_config/tmux/plugins/tmux-dev/lib/` | 공용 (`common.sh`, `dirs.sh`, `layout.sh`, `picker.sh`), 키마다 도는 콜백: prefix W (`worktree-events.sh`), prefix S (`project-events.sh`) |
| `home/dot_config/tmux-dev/create_ignore` | `ignore` 파일의 초기 내용 |

---

## 목록 표시

### prefix S

| 표시 | 뜻 |
|---|---|
| `●` + 세션 이름 | 열린 세션 |
| `◷` | 피커로 최근 고른 곳 |
| 청록색 이름 | git 브랜치 |

목록 순서: 열린 세션 → 최근 고른 곳 → 홈 탐색 결과. 같은 경로는 한 번만 나온다.

### prefix W

| 표시 | 뜻 |
|---|---|
| `●N` | N 번 윈도우가 열려 있다 |
| `◷` | 최근 연 것 |
| `⌂` | 세션 디렉토리 자신 (`subdirectory` 모드) |
| `merged` | 변경이 베이스 브랜치에 모두 들어 있다. 흐리게 표시된다. 뒤 글자는 판정 방법: 없음 조상(ff·merge commit) · `·r` rebase · `·s` squash(diff patch-id) · `·t` merge-tree · `·p` GitHub PR(`gh` 필요). `·r ·s ·t` 는 흐린 초록(로컬 git 으로 증명), `·p` 는 마젠타(GitHub 정보가 근거) |
| `new` | 브랜치 끝이 베이스 끝과 같다 (아직 커밋이 없다) |
| `+N` | 베이스에 없는 커밋 N개 |
| `dirty N` | 커밋하지 않은 변경 N개 |
| `missing` | 워크트리 디렉토리가 사라졌다 (`enter` 로 정리 후 다시 만든다) |
| `locked` | `git worktree lock` 된 워크트리 |
| `5m 3h 2d 3w 4mo 2y` | 마지막 커밋 이후 시간 |
| `(branch)` | 워크트리 없는 로컬 브랜치 |
| `(remote)` | 원격 브랜치. 같은 이름의 로컬 브랜치가 있으면 숨긴다 |
| `claude:x` | Claude Code 기본 위치(`<메인>/.claude/worktrees/x`)의 워크트리 |

`worktree` 모드 목록 순서: 열린 윈도우 → 최근 연 것 → 진행 중 워크트리 → 끝난 워크트리(`merged`) → 로컬 브랜치 → 원격 브랜치.
각 묶음 안은 최근 커밋 순이다. 브랜치 자신의 업스트림 대비 상태(푸시 안 한 커밋 등)는 미리보기에 나온다.

---

## 세션과 윈도우를 찾는 기준

tmux-dev 는 세션·윈도우에 붙인 표지가 아니라 tmux 가 이미 들고 있는 경로로 찾는다. 그래서 순정 tmux 명령으로 만든
세션·윈도우도 똑같이 잡힌다.

| 찾는 것 | 기준 |
|---|---|
| 디렉토리의 세션 | 시작 경로(`session_path`)가 그 디렉토리인 세션. 여럿이면 가장 최근에 붙었던 것 |
| 워크트리의 윈도우 | 그 워크트리가 주인인 패널이 있는 가장 앞 번호의 윈도우 (지금 세션) |
| 패널의 주인 | 현재 경로(`pane_current_path`)가 이 저장소의 워크트리 안이면 그 워크트리, 아니면 시작 경로(`pane_start_path`)의 워크트리. 겹치면 가장 깊은 워크트리 |
| 디렉토리의 윈도우 | 현재 경로가 정확히 그 디렉토리인 패널이 있는 윈도우, 없으면 시작 경로가 그런 윈도우 |
| 정리가 닫는 패널 | 그 워크트리가 주인인 패널 (지금 세션) |

경로는 심볼릭 링크를 푼 실제 경로로 비교한다. 피커 자신(modal 패널)은 세지 않는다.

### 사용자 옵션 (없앤 표지)

| 옵션 | 대상 | 상태 |
|---|---|---|
| `@tmux-dev-path`, `@worktree`, `@dir` | 세션, 윈도우, 윈도우 | 쓰지도 읽지도 않는다. 떠 있는 서버에 예전 값이 남아 있어도 영향이 없다 (서버를 다시 띄우면 사라진다) |
