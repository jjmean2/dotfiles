# wtr: 워크트리 도구

git 워크트리를 찾고, 만들고, 정리하는 명령 하나. 사람(셸), 스크립트(tmux-dev, handoff), 에이전트가 같은 명령을 쓴다.
브랜치 보관은 따로 떼어 낸 `git-shelf` 가 맡는다 (아래 "git-shelf").

2026-12-06 에 설계했다. 이 문서가 명세다. 구현 상태는 맨 아래 "구현 순서" 에 적는다.

## 왜 만드나

워크트리를 다루는 구현이 넷으로 흩어져 있었다.

| 도구 | 하던 일 | 만들던 자리 |
|---|---|---|
| `wtp` (`~/.jongwan/bin`) | 브랜치 조각 → 워크트리 경로, `wcd` | 만들지 않음 |
| `branch-worktree` (jw 플러그인) | 브랜치를 고칠 곳 찾기(스택 인식), 확보 | `~/.local/share/worktree-handoff/worktrees` |
| `tmux-dev worktree` | 만들기, setup, 목록, 상태, 정리, 보관, Claude 훅 | `~/.local/share/tmux-dev/worktrees` |
| `git-merged` | 머지 판정 | — |

같은 일이 여러 번 구현돼 있었다: `git worktree list --porcelain` 파싱 6곳, 베이스 기본값 3곳, 브랜치 → 경로 찾기 3곳,
위치 규칙 2곳(기본 루트가 서로 다름). 스택 처리는 `branch-worktree` 에만 있었고, 보관을 거치는 정리는 tmux-dev 의 피커
안에서만 부를 수 있었다.

도구가 여러 번 다시 설계된 까닭은 세 층이 섞여 있었기 때문이다.

- **사실**: 어떤 워크트리가 있고, 이 브랜치는 어디 있고, 더럽거나 머지됐는가. git 에서 유추하므로 누가 어디에 만들었든 맞다.
- **수명 정책**: 어디에 만들고, 어디서 가르고, 어떻게 지우나. 요구가 바뀔 때마다 바뀌었다.
- **어댑터**: tmux 윈도우, handoff 세션, Claude 훅. 쓰는 도구가 늘 때마다 바뀌었다.

`wtr` 는 앞의 두 층만 담는다. 사실은 고정하고, 정책은 설정으로 두고, 어댑터는 밖에 둔다.

## 정한 것

| 결정 | 근거 |
|---|---|
| 워크트리 기능을 도구 하나(`wtr`)로 모은다 | 사용자 결정 |
| 위치 규칙은 `wtr` 가 만들 때만 적용한다. 조회·검색·이동·정리는 어디 있는 워크트리든 같게 동작한다 | 사용자 결정. Claude 가 스스로 만든 워크트리가 `wtr` 로 만들어질 필요는 없다 |
| tmux-dev 와 handoff 는 `wtr` 를 필수로 의존한다. 없으면 입구에서 알리고 끝내며, 대신 구현하지 않는다 | 사용자 결정 |
| 만들기 명령은 `add` (있으면 그대로 돌려준다) | 사용자 결정 |
| 브랜치 보관은 `git-shelf` 로 떼고 `wtr` 에는 보관 명령을 두지 않는다. 보관 자리의 네임스페이스는 바꿀 수 있다 | 사용자 결정 |
| 검색 범위는 지금 저장소 하나 (`-C` 로 다른 저장소) | 제안을 그대로 받음 |
| `git-merged` 는 그대로 두고 `wtr` 가 명령으로 부른다 (source 하지 않는다) | 제안을 그대로 받음 |
| 기존 구현이 서로 다르던 곳은 아래 "기존 구현과 다른 곳" 표대로 | 제안을 그대로 받음 |
| dirty 를 판정하지 못한 것은 `unchecked` 로 따로 적는다 | 제안을 그대로 받음 |

"제안을 그대로 받음" 은 사용자가 따로 답하지 않고 진행을 승인한 항목이다. 바꾸려면 여기를 고친다.

## 범위

**`wtr` 가 하는 것**: git 저장소 하나의 워크트리와 그 브랜치를 읽고, 워크트리를 만들고, 지운다. git 만 건드린다.

**하지 않는 것**

- tmux, 에이전트 이름, Claude 훅의 JSON 해석. 이것들은 `wtr` 를 부르는 쪽(tmux-dev, jw 플러그인)의 일이다.
- "누가 이 워크트리를 쓰고 있나" 의 판단. tmux 쪽이 패널을 닫은 뒤 `wtr rm` 을 부른다.
- fetch. 원격 갱신은 부르는 쪽이 한다.
- 여러 저장소에 걸친 검색, 방문 빈도 순위. 둘 다 상태 파일이 필요해서 뺐다.

**의존 규칙** (`wtr` 와 그것을 쓰는 도구 모두)

1. 한 방향만. `wtr` 는 자기를 부르는 도구를 모른다.
2. 파일이 아니라 명령의 계약에 의존한다. 이름으로 부르고, 이 문서에 적힌 출력과 종료 코드만 읽는다. source 와 고정 경로를 쓰지 않는다.
3. 없으면 입구에서 한 줄로 실패한다. 물러날 때는 기능을 줄이는 것까지만 하고, 같은 일을 다시 구현하지 않는다.
4. 기계용 출력은 칸과 키를 뒤에만 늘린다.

**세 가지를 가른다**

| 종류 | 규칙 | `wtr` 에서 |
|---|---|---|
| 정체 | 저장하지 않고 매번 유추한다 | `git worktree list`, 경로가 루트 아래인지(managed) |
| 상태 | 순서·취향만 담는다. 지워도 답은 같다 | 없음 (git config 의 설정뿐) |
| 캐시 | 지우면 다시 계산된다 | 없음 (머지 판정의 캐시는 `git-merged` 의 것이다) |

## 다루는 대상

한 줄이 하나의 항목이다. 기본은 워크트리이고, `ls -a` 는 워크트리가 없는 로컬 브랜치와 원격에만 있는 브랜치도 낸다
(피커가 "워크트리로 만들 수 있는 것" 을 한 목록에 보여 주기 때문이다).

```ts
type Entry = {
  kind: "main" | "linked" | "branch" | "remote"
  branch: string | null      // detached 면 null. remote 는 만들어질 로컬 이름
  path: string | null        // branch · remote 는 null
  remote_ref: string | null  // remote 일 때 "origin/feat"
  head: string               // 커밋 SHA
  commit_time: number        // epoch 초
  subject: string
  current: boolean           // 지금 있는 워크트리
  managed: boolean           // wtr 의 루트 아래에 있다
  detached: boolean
  locked: boolean
  missing: boolean           // 등록은 있는데 디렉토리가 없다
  status: Status | null      // --status 일 때만
}
type Status = {
  dirty: number | null       // 커밋 안 된 변경 수 (수정 + 추적 안 하는 새 파일). 워크트리만
  unchecked: boolean         // git status 가 실패해 판정하지 못했다. 이때 dirty 는 null
  state: State | null        // 베이스 브랜치 자신과 detached 는 null
  base: string               // 판정 기준 (예: "origin/main")
  upstream: { ref: string; ahead: number; behind: number; gone: boolean } | null
}
type State =
  | { kind: "merged"; how: "ancestor" | "rebase" | "squash" | "tree" | "pr"; pr: number | null }
  | { kind: "new" }                       // 고유 커밋이 없고 그 브랜치에서 커밋한 적도 없다
  | { kind: "ahead"; commits: number }    // 기준에 없는 커밋 수
type Blocker = {
  reason: "main" | "base" | "dirty" | "submodule" | "unchecked" | "locked" | "detached" | "not-found" | "failed"
  detail: string
  forceable: boolean
}
```

- 싼 칸과 비싼 칸을 가른다. `status` 는 워크트리마다 `git status` 한 번, 그리고 `git merged --porcelain <이름…>` 한 번이 든다.
  요청할 때(`--status`, 또는 상태로 거르는 옵션)만 채운다.
- 판정 기준은 `git-merged` 와 같다: 로컬 베이스가 업스트림보다 뒤처져 있으면 업스트림(`origin/main`)으로 본다.
- `new` 는 `git-merged` 에 없는 구분이다. `git-merged` 가 `ancestor` 라고 한 브랜치 가운데 reflog 에 커밋 기록이 없는 것을
  `wtr` 가 `new` 로 바꾼다 (갓 만든 브랜치가 "merged" 로 보이면 지워도 되는 것처럼 읽힌다). reflog 는 파일
  (`<공용 .git>/logs/refs/heads/<이름>`)을 직접 읽는다: 그런 브랜치마다 git 을 띄우지 않으려는 것이고, 파일이 없으면 `git reflog` 에 묻는다.
- 변경 수는 워크트리마다 `git status` 를 동시에 돌려 센다. 원격에만 있는 항목은 상태를 보지 않는다.
- `git-merged` 가 PATH 에 없으면 상태를 보는 호출은 2 로 끝난다 (대신 계산하지 않는다). 상태를 안 보는 호출은 그대로 된다.

## 명령

```
wtr [-C <디렉토리>] <명령> [옵션] [인자]

읽기    ls · path · find · owner · status · main · info
만들기  add
지우기  rm · gc
셸      init
```

### 공통 규칙

- `-C <디렉토리>`: 그 디렉토리에서 실행한 것처럼 동작한다.
- **대상 인자**: `/`, `./`, `../`, `~` 로 시작하거나 `.` 이면 경로(그 경로를 담는 워크트리), 아니면 브랜치 이름이다.
  조각으로 찾는 검색어는 `ls` 와 `path` 만 받는다.
- **출력은 세 가지**
  - 사람용: stdout 이 터미널일 때. 홈은 `~` 로 줄이고 색은 터미널에서만 쓴다 (`NO_COLOR` 를 따른다).
  - `--porcelain`: 탭으로 나눈 줄. stdout 이 터미널이 아니고 옵션이 없을 때도 이 형식이다 (`git-merged` 와 같은 규칙).
    bash 호출자(피커, handoff)가 쓴다. 값 안의 탭과 줄바꿈은 공백으로 바꾸고, **빈 칸은 `-` 로 쓴다**.
    탭은 셸의 공백 구분자라 `IFS=$'\t' read` 가 이어진 탭을 하나로 합쳐 뒤 칸이 밀리기 때문이다
    (`cut`·`awk` 로는 드러나지 않는다). `키<탭>값` 줄을 내는 명령은 값이 없는 키를 내지 않는다.
    칸과 키는 뒤에만 더해진다. `read` 로 읽을 때는 끝에 버리는 변수를 하나 둔다 (마지막 변수가 남은 칸을 모두 받는다).
  - `--json`: 객체 하나. 에이전트가 쓴다. 키는 snake_case, 계산하지 않은 값은 키를 빼지 않고 `null`.
    경로는 절대 경로, 시각은 epoch 초.
- **종료 코드**: 0 성공 · 1 없음, 또는 막혀서 아무것도 안 함 · 2 잘못된 사용이나 실패 · 130 고르기 취소.
  1 일 때도 응답은 모두 낸다. 2 일 때는 stdout 이 비고 stderr 에 `wtr: <이유>` 한 줄이 나온다.
- 묻지 않는다. 데이터는 stdout, 알림은 stderr.
- 읽기 명령은 `GIT_OPTIONAL_LOCKS=0` 으로 돈다. `git status` 가 index.lock 을 쥐어 다른 git 명령을 막던 문제 때문이다.
- bash 3.2 에서 돈다 (macOS 의 `/bin/bash`).

### `wtr ls [옵션] [검색어…]`

항목 목록.

| 옵션 | 뜻 |
|---|---|
| `--status` | `status` 를 채운다 |
| `-a`, `--all` | 워크트리 없는 로컬 브랜치(`branch`)와 원격에만 있는 브랜치(`remote`)도 낸다 |
| `--merged` | 상태가 merged 인 것만 |
| `--dirty` / `--clean` | 변경이 있는 / 없는 워크트리만 |
| `--missing` | 디렉토리가 사라진 것만 |
| `--managed` | `wtr` 루트 아래의 것만 |
| `--base <ref>` | 상태를 판정할 베이스 (`--status` 를 켠다) |

- 검색어는 브랜치 이름과 워크트리 디렉토리 이름을 본다. 조각이 모두 들어 있어야 하고(순서 무관), 대문자가 있을 때만
  대소문자를 가린다.
- 상태로 거르는 옵션(`--merged`, `--dirty`, `--clean`)과 `--base` 는 `--status` 를 스스로 켠다.
- 순서: 메인 → 워크트리(최근 커밋 순) → 브랜치(최근 커밋 순) → 원격. 최근 사용 순 같은 정렬은 부르는 쪽의 일이다.
- 종료 코드: 목록이 비어도 0.

```ts
{ main: string; base: string | null; entries: Entry[] }   // base 는 --status 일 때 판정 기준
```

porcelain: 항목마다 한 줄, 칸 14개 (13 · 14 는 나중에 뒤에 더했다).

| # | 칸 | 값 |
|---|---|---|
| 1 | kind | `main` `linked` `branch` `remote` |
| 2 | path | 없으면 `-` |
| 3 | branch | detached 면 `-` |
| 4 | head | SHA |
| 5 | flags | `current` `detached` `locked` `missing` 을 쉼표로. 없으면 `-` |
| 6 | managed | `1` / `0` |
| 7 | commit_time | epoch 초 |
| 8 | dirty | 수, 판정 못 하면 `?`, 계산 안 했거나 워크트리가 아니면 `-` |
| 9 | state | `merged:<방법>` (PR 이면 `merged:pr:#<번호>`) · `new` · `+<N>` · `-` |
| 10 | upstream | `=` · `+<a>-<b>` · `gone` · `-` |
| 11 | remote_ref | remote 일 때만. 아니면 `-` |
| 12 | subject | 비면 `-` |
| 13 | upstream_ref | 업스트림 ref (`--status` 가 아니어도 낸다). 없으면 `-` |
| 14 | base | 9번 칸(상태)을 판정한 기준 ref. 상태가 없는 줄은 `-` |

사람용 (`wtr ls -a --status`):

```
  BRANCH        STATE          DIRTY  AGE  PATH
 * main                               2h   ~/dev/jwlee/dotfiles
>  tmux-tidy    +1                 3  10m  ~/dev/jwlee/dotfiles/.claude/worktrees/tmux-tidy
   feat/wtr     merged squash         3d   ~/.local/share/wtr/worktrees/dotfiles/feat-wtr
   old/exp      +4 missing            2w   ~/.local/share/wtr/worktrees/dotfiles/old-exp
   fix/typo     merged                5d   (branch)
   feat/remote                        1d   (origin/feat/remote)
base: origin/main
```

앞의 두 칸은 표시다: 첫 칸의 `>` 는 지금 있는 워크트리, 둘째 칸의 `*` 는 메인 (메인에 있으면 `>*`). `--status` 가 없으면 STATE·DIRTY 칸과 마지막 줄이 없다. merged 는 초록,
dirty·missing·판정 못 함(`?`)은 노랑, merged 인 행은 흐리게.

### `wtr path [-i] [검색어…]`

검색어에 맞는 워크트리의 경로. 셸의 `$(…)` 로 받는 명령이라 터미널에서도 꾸미지 않는다.

- 검색 규칙은 `ls` 와 같다. 브랜치 이름이 검색어와 똑같은 것이 있으면 그것 하나만 낸다 (`wtr path main` 이 `main` 만 내도록).
- 맞는 것이 여럿이면 한 줄에 하나씩 모두 낸다. `-i` 면 fzf(없거나 `WTR_PICKER=select` 면 번호 메뉴)로 하나를 고른다.
  하나뿐이면 묻지 않는다. 검색어 없이 `-i` 면 전체에서 고른다. 터미널이 없으면 후보를 stderr 에 보이고 1.
- detached 와 디렉토리가 사라진 워크트리는 뺀다.
- 종료 코드: 0 찾음 · 1 없음 · 130 고르기 취소.

```ts
{ query: string[]; matches: { branch: string; path: string }[] }
```

### `wtr find [--tip <커밋>] <브랜치>`

이 브랜치를 고칠 곳. 읽기만 한다.

- `self`: 브랜치가 체크아웃된 워크트리가 있다 (메인일 수도 있다).
- `stack`: 어디에도 체크아웃돼 있지 않지만, 그 브랜치를 조상으로 품은 워크트리가 있다. 워크트리 하나에서 브랜치를 바꿔 가며
  PR 을 쌓으면 아래 브랜치가 이렇게 된다. 그런 브랜치로 새 워크트리를 만들면 스택 워크트리에서 체크아웃할 수 없고
  `git rebase --update-refs` 도 그 브랜치를 옮기지 않으므로, "그 브랜치를 품은 워크트리" 를 고칠 곳으로 본다.
  기본 브랜치가 체크아웃된 워크트리는 치지 않는다. 여럿이면 지금 있는 워크트리를, 아니면 커밋 차이가 가장 적은 것을 고른다.
  로컬 브랜치 끝으로 먼저 보고, 없으면 `--tip` 으로 준 커밋으로 본다. 그 커밋이 베이스 브랜치에 이미 들어 있으면 스택으로
  치지 않는다 (갓 만든 브랜치나 fast-forward 로 머지된 브랜치는 베이스에서 가른 워크트리가 모두 품는다).
  베이스 브랜치를 정하지 못한 저장소(main·master·origin/HEAD 가 없다)에서는 이 검사를 하지 않는다.
- `none`: 둘 다 없다.
- 종료 코드: 답했으면 0 (`none` 도 답이다).

```ts
{
  branch: string
  kind: "self" | "stack" | "none"
  worktree: string | null
  checkout: string | null          // 거기 체크아웃된 브랜치 (stack 이면 위 브랜치)
  matched: "branch" | "tip" | null // stack 일 때 무엇으로 찾았나
  candidates: string[]             // stack 일 때 그 커밋을 품은 워크트리 전부
  missing: string | null           // 등록돼 있지만 디렉토리가 사라진 워크트리
  main: string
  here: string | null
  create: { path: string; exists: "local" | "remote" | "no"; base: string | null } | null   // self 가 아닐 때
}
```

porcelain: `키<탭>값` 줄. 키는 `branch` `kind` `worktree` `checkout` `matched` `candidate`(후보마다 한 줄) `missing` `main`
`here` `create_path` `create_exists` `create_base`. 값이 없는 키는 내지 않는다.

사람용:

```
feat/low  in a stack worktree
  worktree  ~/.local/share/wtr/worktrees/dotfiles/feat-top  (checked out: feat/top)
  next      wtr add --in-stack feat/low   or   --new-worktree
```

`self` 면 `feat/wtr  ~/…/feat-wtr` 한 줄, `none` 이면 `feat/x  no worktree · would create ~/…/feat-x from main`.

### `wtr owner [<디렉토리>…]`

그 디렉토리를 담는 가장 깊은 워크트리 (메인 체크아웃이 그 아래의 `.claude/worktrees/*` 를 삼키지 않게 가장 깊은 것).
인자가 없으면 현재 디렉토리.

- 종료 코드: 주인이 없는 디렉토리가 하나라도 있으면 1.

```ts
{ results: { dir: string; worktree: string | null; branch: string | null }[] }
```

porcelain: 입력마다 `dir<탭>worktree<탭>branch`. 사람용: 인자가 하나면 워크트리 경로만, 여럿이면 `디렉토리 → 워크트리`.

### `wtr status [--base <ref>] [<대상>]`

항목 하나를 자세히. 인자가 없으면 지금 있는 워크트리. "지워도 되나" 를 묻는 에이전트와 피커가 쓴다 (피커의 미리보기는 행의
상태를 `ls --status` 의 줄에서 읽고, 그 줄이 없을 때만 이것에 묻는다: 한 번 부를 때마다 `git merged` 가 다시 돈다).

- `--base <ref>`: 상태를 판정할 베이스 (`ls --base` 와 같다). 로컬 브랜치를 주면 그 브랜치도 베이스로 친다 (지우지 않는다).
- 종료 코드: 0 · 대상이 없으면 1.

```ts
Entry & {
  status: Status
  changes: { code: string; path: string }[]   // git status 의 두 글자 코드. 50개까지
  changes_truncated: boolean
  removal: { removable: boolean; blockers: Blocker[]; branch_action: "delete" | "keep" | "none" }
}
```

porcelain: `키<탭>값` 줄 (`kind` `path` `branch` `head` `flags` `managed` `commit_time` `dirty` `state` `base` `upstream`
`upstream_ref` `subject`. 값이 없는 키는 내지 않는다) 뒤에 `change<탭>코드<탭>경로`, `blocker<탭>이유<탭>forceable(1/0)<탭>설명`,
`removable<탭>1/0`, `branch_action<탭>값`. `base` 는 판정 기준, `upstream` 은 `ls` 의 10번 칸과 같은 꼴, `upstream_ref` 는 그 ref 다.

`branch_action` 은 지울 때 브랜치가 어떻게 되는지다: `delete` 머지됐거나(`merged`) 커밋한 적이 없다(`new`. 잃을 커밋이 없다) ·
`keep` 베이스에 없는 커밋이 있다(`+N`) · `none` 브랜치가 없거나(detached) 베이스 브랜치다.
막는 이유는 `rm` 이 보는 것과 같다 (아래 `wtr rm` 의 표).

사람용:

```
feat/wtr  ~/.local/share/wtr/worktrees/dotfiles/feat-wtr
  state     merged into origin/main (squash, PR #262)
  upstream  origin/feat/wtr · in sync
  changes   2 uncommitted
              M  src/a.sh
              ?? notes.md
  remove    blocked · dirty: 2 uncommitted changes (--force)
```

### `wtr main`

메인 체크아웃의 경로 한 줄. `--json` 이면 `{ main: string }`.

### `wtr info`

이 저장소에서 `wtr` 가 쓰는 값과 그 출처.

```ts
type Setting = { value: string | null; source: "repo" | "global" | "default" | "env" }   // env 는 WTR_ROOT
{
  main: string; here: string | null; name: string; base: string; root: string   // root 는 이 저장소의 워크트리가 모이는 디렉토리
  settings: { root: Setting; location: Setting; name: Setting; setup: Setting }
}
```

porcelain: `키<탭>값<탭>출처` (출처는 settings 의 키에만). 사람용은 같은 것을 칸 맞춰 보인다.

### `wtr add [옵션] <브랜치>`

그 브랜치의 워크트리를 확보한다. 있으면 그대로 돌려주고(`created: false`), 없으면 만든다. `mkdir -p` 와 같은 뜻이다.

| 옵션 | 뜻 |
|---|---|
| `--base <ref>` | 새 브랜치를 가를 곳. 기본은 베이스 브랜치 |
| `--in-stack` | 스택 워크트리에 들어 있으면 그 워크트리를 쓴다 (체크아웃은 바꾸지 않는다) |
| `--new-worktree` | 스택에 들어 있어도 새로 만든다 (그래서 품은 워크트리를 찾지 않는다: 워크트리마다 git 을 띄우지 않아 빠르다) |
| `--no-setup` | `wtr.setup` 을 돌리지 않는다 |
| `-n`, `--dry-run` | 무엇을 할지만 낸다 |
| `-q` | 경로 한 줄만 낸다 |

- 자리: `<root>/<name>/<브랜치의 / 를 - 로>`. 그 모음 디렉토리에 다른 저장소의 워크트리가 있으면 막고 `wtr.name` 을 정하라고 알린다.
- 브랜치의 출처에 따라: 로컬에 있으면 그대로 · 원격 하나에만 있으면 추적 브랜치를 명시적으로 만든다(`--track -b`) ·
  없으면 베이스에서 새로 가른다. 베이스가 원격 ref 면 업스트림을 잡지 않는다(`--no-track`. 잡히면 `git status` 가 main 을 기준으로 삼는다).
- 디렉토리가 사라진 워크트리는 prune 한 뒤 다시 만든다.
- 만든 뒤 `wtr.setup` 을 그 안에서 한 번 돌린다. 환경 변수 `WTR_MAIN` `WTR_PATH` `WTR_BRANCH`. 실패해도 워크트리는 남고 0 이다.
- bare 저장소는 지원하지 않는다 (2).
- 종료 코드: 0 확보함 · 1 막힘.

```ts
{
  branch: string
  worktree: string | null          // 막혔으면 null
  created: boolean
  source: "existing" | "stack" | "local-branch" | "remote-branch" | "new-branch" | null
  from: string | null              // 새 브랜치를 가른 ref, 또는 추적한 원격 ref
  stack: string | null             // 스택 워크트리를 쓸 때 위 브랜치
  main: string
  setup: "ok" | "failed" | "skipped" | "none"
  blocked: { reason: "stack" | "main-checkout" | "path-exists"; detail: string; candidates: string[] } | null
  dry_run: boolean
}
```

막는 이유: `stack` 스택에 들어 있는데 플래그가 없다, 또는 `--in-stack` 인데 품은 워크트리가 없다 · `main-checkout` 브랜치(또는
그것을 품은 스택)가 메인에 체크아웃돼 있다 · `path-exists` 만들 자리에 다른 것이 있다, 또는 모음 디렉토리가 이름이 같은 다른
저장소의 것이다. `-q` 일 때 막히면 stdout 은 비고 이유가 stderr 에 나온다.

porcelain: `키<탭>값` 줄 (`branch` `worktree` `created` `source` `from` `stack` `main` `setup` `blocked` `detail` `candidate`).

사람용:

```
created  feat/wtr → ~/.local/share/wtr/worktrees/dotfiles/feat-wtr
         new branch from origin/main · setup ok
exists   feat/wtr → ~/.local/share/wtr/worktrees/dotfiles/feat-wtr
blocked  feat/low is in the stack worktree ~/…/feat-top (--in-stack or --new-worktree)
```

### `wtr rm [옵션] (<대상>… | --merged)`

워크트리와 그 브랜치를 정리한다. `wtr` 가 만들지 않은 워크트리도 지운다.

| 옵션 | 뜻 |
|---|---|
| `--merged` | 대상 대신, merged 이고 깨끗한 것 전부 |
| `--keep-branch` | 워크트리만 지우고 브랜치는 둔다 |
| `--delete-branch` | 머지 안 된 브랜치도 지운다 (보관은 늘 먼저) |
| `-f`, `--force` | `dirty` `submodule` `unchecked` `locked` `detached` 를 넘어간다 |
| `--defer` | 휴지통으로 옮기기까지만 한다. 실제 삭제는 `wtr gc` |
| `--base <ref>` | 머지됐는지 판정할 베이스 (`ls --base` 와 같다). 로컬 브랜치를 주면 그 브랜치도 베이스로 친다 |
| `-n`, `--dry-run` | 대상마다 될 일과 막는 이유를 낸다 |

- 순서: 검사 → 워크트리 제거(`git worktree remove`) → 보관하고 브랜치 삭제(`git shelf add`).
  `--defer` 면 워크트리를 지우는 대신 같은 부모의 `.trash/` 로 옮기고(`git worktree move`. 같은 파일시스템의 이름 바꾸기라
  바로 끝나고 경로가 곧 빈다) HEAD 를 떼어 둔다. 실제 삭제는 `wtr gc` 가 한다. 못 옮기면(서브모듈, 다른 파일시스템) 바로 지운다.
  피커처럼 결과를 먼저 보여 주려는 호출자가 쓴다.
- 지우는 것은 메인 체크아웃에서 실행한다. 지우려는 워크트리 안에서 불러도 된다.
- 대상을 못 찾으면 `not-found`, git 이 지우기를 거절하면 `failed` 로 막힌 것으로 낸다 (둘 다 `--force` 와 무관하다).
- 브랜치는 기본으로 merged 인 것만 지운다. 아닌 것은 남기고 `kept-branch` 로 알린다.
- 워크트리가 없는 브랜치를 주면 브랜치 단계만 한다. 디렉토리가 사라진 워크트리는 그 등록만 지운다(`pruned`).
- `--merged` 는 워크트리가 없는 머지된 브랜치도 고른다 (피커의 "merged 모두 선택" 과 같다).
- 보관에 실패하면 브랜치를 남기고 `branch_kept: "failed"` 로 알린다. 워크트리는 이미 지웠고 종료 코드는 0 이다.
- 막는 이유

  | 이유 | 뜻 | `--force` |
  |---|---|---|
  | `main` | 메인 체크아웃 | 못 넘는다 |
  | `base` | 베이스 브랜치 | 못 넘는다 |
  | `dirty` | 커밋 안 된 변경 | 넘는다 |
  | `submodule` | 서브모듈에만 있는 변경, 원격에 없는 커밋, stash | 넘는다 |
  | `unchecked` | git 이 실패해 판정하지 못했다 | 넘는다 |
  | `locked` | 잠긴 워크트리 | 넘는다 |
  | `detached` | 브랜치 없이 체크아웃된 워크트리의 HEAD 가 어느 브랜치·태그·보관에도 없다 (보관할 브랜치가 없어 지우면 그 커밋을 가리키는 것이 남지 않는다) | 넘는다 |

- 서브모듈이 든 워크트리는 git 이 강제 없이는 지우지 않는다. 그래서 지우기 전에 서브모듈마다 "거기에만 있어서 함께 사라질 것"
  (커밋 안 된 변경, 어느 원격에서도 닿지 않는 커밋, stash)을 직접 본다.
- `git-shelf` 가 없으면: 브랜치를 지울 수 있는 호출(`--keep-branch` 가 없는 호출)은 아무것도 지우기 전에 2 로 끝난다.
- 대상이 여럿이면 하나가 막혀도 나머지는 계속한다.
- 종료 코드: 0 모두 됨 · 1 막힌 것이 있다.

```ts
{
  dry_run: boolean
  results: {
    target: string
    branch: string | null
    worktree: string | null
    result: "removed" | "kept-branch" | "pruned" | "blocked"   // dry-run 이면 "이렇게 될 것"
    blockers: Blocker[]
    branch_kept: "unmerged" | "requested" | "failed" | null   // failed: 보관하지 못해 지우지 않았다 (워크트리는 지웠다)
    unmerged_commits: number | null
    shelf_ref: string | null
  }[]
  summary: { removed: number; kept_branch: number; pruned: number; blocked: number }
}
```

porcelain: 대상마다 한 줄, 칸 9개. 대상을 하나 끝낼 때마다 그 줄을 낸다 (여럿을 주고 진행을 보일 수 있다).

| # | 칸 | 값 |
|---|---|---|
| 1 | target | 준 그대로 |
| 2 | result | `removed` `kept-branch` `pruned` `blocked` |
| 3 | branch | 없으면 `-` |
| 4 | worktree | 없으면 `-` |
| 5 | shelf_ref | 보관한 ref. 없으면 `-` |
| 6 | reasons | 막은 이유들을 쉼표로. 없으면 `-` |
| 7 | unmerged_commits | 베이스에 없는 커밋 수. 모르거나 없으면 `-` |
| 8 | branch_kept | `unmerged` `requested` `failed`. 브랜치를 지웠거나 없으면 `-` |
| 9 | detail | 막은 이유의 설명(`이유: 설명` 을 `; ` 로 이은 것), 또는 보관하지 못한 까닭. 없으면 `-` |

사람용:

```
removed  feat/wtr   worktree + branch · shelved → refs/archive/2026-12-06/feat/wtr
kept     fix/slow   worktree removed · branch kept (+3 not in origin/main) · --delete-branch
blocked  exp/ui     dirty: 2 uncommitted changes · --force
3 targets: 1 removed, 1 branch kept, 1 blocked
```

### `wtr gc [-n]`

휴지통(`.trash/`)에 남은 워크트리를 지우고, 디렉토리가 사라진 등록을 prune 한다.

```ts
{ dry_run: boolean; trash: string[]; pruned: string[] }
```

porcelain: `trash<탭>경로` 와 `pruned<탭>경로` 줄. `wtr` 는 캐시를 두지 않는다.

### `wtr init <zsh|bash> [--cmd <이름>]`

`cd` 까지 하는 셸 함수(기본 이름 `wcd`)와 Tab 완성의 정의를 출력한다. 쓰는 쪽이 `eval "$(wtr init zsh)"` 한다.

- `wcd foo` = `cd "$(wtr path -i foo)"`, `wcd -m` = `cd "$(wtr main)"`, `wcd` = 전체에서 고르기.
- 완성 후보는 `wtr ls --porcelain` 의 3번 칸(브랜치)에서 뽑는다. 브랜치가 없거나(`-`) 5번 칸에 `missing` 이 있는 줄은 뺀다.

## git-shelf

브랜치를 `refs/<네임스페이스>/<날짜>/<브랜치>` 에 보관하고 되살린다. 워크트리와 무관하게 쓴다. `refs/heads` 밖이라 브랜치
목록에는 나오지 않지만 git 이 커밋을 지우지 않고 남긴다.

`git-merged` 와 같은 꼴이다: `~/.jongwan/bin/git-shelf`, man 페이지(`git shelf --help` 가 man 페이지를 연다), `test/git-shelf/run`.
사용법과 JSON 의 모양은 그 명령의 머리말(`git shelf -h`)과 man 페이지가 원본이다. 여기는 설계에서 정한 것만 적는다.

```
git shelf add [--keep] <브랜치>…                    보관하고 브랜치를 지운다. --keep 이면 보관만
git shelf ls [검색어…]                               보관 목록 (최근에 보관한 것부터)
git shelf restore [--keep] [--as <이름>] <이름>      브랜치로 되살리고 그 보관을 지운다. --keep 이면 보관도 남긴다
git shelf drop [-n] (<이름>… | --older-than <일>)    보관을 지운다. -n, --dry-run 이면 지울 것만 낸다
모든 명령에 (명령 앞에 둬도 된다): -N, --namespace <이름> · --porcelain · --json
```

**이름.** 보관 하나의 이름은 `<날짜>/<브랜치>` 다. 같은 날 같은 브랜치를 또 보관하면 날짜에 번호를 붙인다
(`2026-12-07.2/feat/x`). 브랜치 이름에 `-2` 를 붙이지 않는다: `feat-2` 가 "feat 의 두 번째" 인지 "feat-2 라는 브랜치" 인지
가를 수 없다. 같은 날 `feat` 와 `feat/x` 를 보관할 때도 다음 번호 자리에 쓴다 (ref 는 파일이면서 디렉토리일 수 없다).
tmux-dev 가 남긴 `-2` 꼴의 보관은 그 이름의 브랜치로 보이고 `--as` 로 되살린다.
`restore` 와 `drop` 에는 전체 ref · `<날짜>/<브랜치>` · `<브랜치>` 를 준다. `<브랜치>` 만 주면 `restore` 는 가장 최근에 보관한
것을 고르고, `drop` 은 하나뿐일 때만 지운다 (`drop` 은 커밋을 잃을 수 있는 유일한 명령이라 어느 것인지 말하게 한다).

**네임스페이스**는 `git-shelf` 만 안다. `wtr` 에는 이 설정이 없고, `wtr rm` 은 `git shelf add` 를 그대로 부른다.

- 정하는 곳: `--namespace` 옵션 → `git config shelf.namespace` (저장소 → 전역) → 기본 `archive`.
  기본이 `archive` 라 tmux-dev 가 만들어 둔 `refs/archive/*` 가 그대로 보인다.
- git 이 쓰는 자리는 거절한다: `heads` `tags` `remotes` `notes` `stash` `bisect` `replace` `rewritten` `worktree` `original`
  `prefetch` `namespaces` (git 2.x 매뉴얼의 git-worktree, git-notes, git-stash, git-bisect, git-replace, git-rebase,
  git-filter-branch, git-fetch, gitnamespaces 에 나오는 것). `team/attic` 처럼 여러 단계여도 되고, 첫 단계만 본다.
- `ls`, `restore`, `drop` 은 정해진 네임스페이스 하나만 본다. 다른 곳을 보려면 `--namespace`.

```ts
type ShelfEntry = { ref: string; branch: string; date: string; head: string; commit_time: number; subject: string }
type ShelfBlocker = { reason: "checked-out" | "base" | "not-found" | "ambiguous" | "exists" | "failed"; detail: string }

add:     { namespace: string; results: { branch: string; ref: string | null; deleted: boolean; blocked: ShelfBlocker | null }[] }
ls:      { namespace: string; entries: ShelfEntry[] }
restore: { ref: string | null; branch: string | null; head: string | null; blocked: ShelfBlocker | null }
drop:    { namespace: string; dropped: string[]; not_dropped: { name: string; blocked: ShelfBlocker }[]; dry_run: boolean }
```

막는 이유: `checked-out` 워크트리에 체크아웃됐거나 거기서 rebase·bisect 중인 브랜치(`wtr rm` 을 쓴다) · `base` 베이스 브랜치 ·
`not-found` 그런 브랜치나 보관이 없다 · `ambiguous` `drop` 에 준 브랜치 이름의 보관이 여럿이다 · `exists` 되살릴 이름의 브랜치가
이미 있다 · `failed` git 이 거절했다. `--keep` 은 지우지 않으므로 `checked-out` 과 `base` 에 막히지 않는다.
여러 개를 줬을 때 하나가 막혀도 나머지는 한다. 막힌 것은 아무것도 바꾸지 않는다 (브랜치를 못 지우면 방금 쓴 보관을 되돌린다).
종료 코드는 `wtr` 와 같다.

보관 ref 는 기본 refspec 에 들지 않아 push·fetch 되지 않는다. 이 머신에만 남는다.

## 설정과 파일

설정 명령은 두지 않는다. `git config [--global] wtr.<키>` 로 정하고 `wtr info` 로 본다. 저장소별 값과 전역 값이 한 메커니즘이다.

| 키 | 기본값 | 뜻 |
|---|---|---|
| `wtr.root` | `$XDG_DATA_HOME/wtr/worktrees` | 워크트리 모음의 뿌리 |
| `wtr.location` | `central` | `central`: `<root>/<name>/…` · `sibling`: `<저장소 부모>/<name>.worktrees/…` |
| `wtr.name` | 메인 체크아웃의 디렉토리 이름 | 모음 안에서 이 저장소가 쓰는 이름 |
| `wtr.setup` | 없음 | 새 워크트리 안에서 한 번 돌릴 셸 명령 |

- 예전 키(`tmux-dev.worktree.*`)는 읽지 않는다. 남아 있으면 `wtr info` 가 한 줄로 알린다. handoff 의 설정 파일
  (`~/.config/worktree-handoff/config`)에 남은 `root` · `create` 는 그 파일의 주인인 `worktree-handoff` 가 알린다
  (`wtr` 는 자기를 부르는 도구의 파일을 모른다. 그 파일의 `open` · `agent` 는 계속 쓰인다).
- 위치 설정이 틀렸을 때(모르는 `wtr.location`, 상대 경로 `wtr.root`): 만들기와 `info` 는 2 로 끝나고, 읽기(`ls`, `find`)는
  stderr 에 알린 뒤 답한다. 그때 `managed` 는 모두 거짓이고 `find` 는 만들 자리(`create.path`)를 내지 않는다.
- 이미 있는 워크트리는 옮기지 않는다. 읽기가 위치와 무관하므로 옮길 이유가 없다.
- `--status` 는 임시 디렉토리(`$TMPDIR/wtr.XXXXXX`)를 쓰고 끝날 때 지운다. SIGKILL 로 죽어 남은 것은 한 시간 뒤 다음 `--status` 가 치운다.
- 환경 변수 `WTR_ROOT` 는 `wtr.root` 를 덮는다 (테스트용).

| 파일 | 자리 |
|---|---|
| 명령 | `home/dot_jongwan/bin/executable_wtr` → `~/.jongwan/bin/wtr` |
| 셸 연결 | `home/dot_config/shell/rc.d/wtr.sh` (`wcd`) |
| 테스트 | `test/wtr/run` |

## 기존 구현과 다른 곳

네 구현이 서로 다르게 하던 것을 하나로 정했다.

| 경우 | 예전 | `wtr` |
|---|---|---|
| 원격에만 있는 브랜치로 만들기 | tmux-dev 는 명시적 추적, `branch-worktree` 는 git 의 추측에 맡김 | 명시적 추적 |
| 원격 베이스에서 새 브랜치 | tmux-dev 만 업스트림을 잡지 않음 | 잡지 않음 |
| 메인에 체크아웃된 브랜치 | `ensure` 는 거부, tmux-dev 는 엶, `wtp` 는 경로를 냄 | 읽기는 경로를 내고, `add` 는 막는다 |
| 디렉토리가 사라진 워크트리 | tmux-dev 는 prune 후 다시 만듦, `branch-worktree` 는 중단, `wtp` 는 건너뜀 | 읽기는 `missing` 으로 보이고(`path` 는 뺀다), `add` 는 prune 후 다시 만든다 |
| detached 워크트리 | tmux-dev 는 보여 줌, `wtp` 는 뺌 | `ls` 는 보여 주고 `path` 는 뺀다 |
| 같은 이름의 다른 저장소 | tmux-dev 는 검사 후 `name` 설정을 안내, `branch-worktree` 는 중단 | tmux-dev 방식 |
| 스택의 아래 브랜치 | `branch-worktree` 만 처리 | `find`·`add` 가 늘 본다 |
| 베이스에 이미 든 브랜치(갓 만든 것 등) | `branch-worktree` 는 다른 워크트리가 품으면 stack 으로 봄 | 스택으로 치지 않는다 |
| `sibling` 위치, setup 명령 | tmux-dev 만 | 둔다 |
| 만들기 전 y/N 질문 | tmux-dev 의 셸 호출 | 묻지 않는다. `--dry-run` 으로 미리 본다 |
| 머지 안 된 브랜치의 정리 | 피커는 안전한 행을 위에 두고 고르게 함, 훅은 남김 | 기본은 남기고, `--delete-branch` 로 지운다 |

## 기존 파일이 바뀌는 것

| 파일 | 바뀌는 것 |
|---|---|
| `wtp` | 없어진다. `wtr path` 와 `wtr init` 이 대신한다 |
| `branch-worktree` (jw) | 없어진다. `find` → `wtr find`, `ensure` → `wtr add`. 스택 테스트가 `test/wtr/run` 으로 온다. `pr-review-fetch` 도 `wtr find` 를 쓴다 |
| `worktree-handoff` (jw) | `wtr` 를 이름으로 부른다. `create=git\|tmux-dev` 설정과 git 으로 물러나는 길을 없앤다. `plan` 이 `wtr` 가 없으면 알린다 |
| `tmux-dev-worktree` | 위치 규칙, 목록 파싱, 만들기, dirty·서브모듈 검사, 휴지통, 보관, 상태 계산과 캐시를 잃는다. 피커와 tmux 쪽이 남는다. `--path` · `--archived` · `--empty-trash` 와 `tmux-dev.worktree.*` 설정도 없어진다 |
| `tmux-dev worktree --hook-create/remove` | 없어진다. Claude 가 만드는 워크트리는 `wtr` 를 거치지 않아도 된다 (읽기가 위치와 무관하다). 필요해지면 jw 플러그인의 얇은 연결로 둔다 (JSON 을 읽어 `wtr add`·`wtr rm` 을 부른다) |
| `git-merged` | 그대로. tmux-dev 가 source 하지 않게 된다 (`wtr` 가 부르고, 피커는 `--fetch` 만 직접 부른다) |

## 구현 순서

| 조각 | 내용 | 상태 |
|---|---|---|
| 1 | 싼 읽기: `ls` `path` `find` `owner` `main` `info` `init`, 세 출력 형식 | 됨 |
| 2 | `--status`, `wtr status` (`git merged --porcelain <이름…>` 을 부른다. 아래 "상태 칸의 비용") | 됨 |
| 3 | `wtp` 를 걷어 낸다 (`rc.d/wtp.sh` → `rc.d/wtr.sh`, `.chezmoiremove`) | 됨 |
| 4 | `git-shelf` | 됨 (스택의 맨 아래 층) |
| 5 | `add`, `rm`, `gc` | 됨 |
| 6 | handoff · pr-review-fetch 가 `wtr` 를 부른다. `branch-worktree` 를 지운다 (jw 0.14.0) | 됨 |
| 7 | tmux-dev 가 `wtr` 를 부른다: 만들기(`add`) → 정리(`rm --defer`, `gc`) → 목록·상태(`ls`, `status`). `git-merged` 를 source 하지 않는다 | 됨 |

조각 1~3 은 다른 도구를 건드리지 않는다.

### 상태 칸의 비용

설계는 "`git merged` 를 한 번 불러 상태 칸을 채운다" 다. 처음 재 보니 브랜치가 많으면 느렸다 (2026-12-06, 이 머신,
브랜치 1,000개짜리 임시 저장소: 조상 666 · 고유 커밋 하나 334): 캐시가 없으면 33초, 있어도 12초. `git-merged` 가 캐시가
있어도 브랜치마다 git 을 한두 번 띄웠기 때문이다 (이름 → 커밋, +N 세기).

세 길을 견줬다: `wtr` 가 상태 캐시를 둔다 · `git-merged` 의 일괄 경로를 고친다 · tmux-dev 처럼 source 한다.
**`git-merged` 를 고쳤다** (PR #263). 원인이 있는 곳을 고치면 모든 호출자가 빨라지고, 새 캐시를 두지 않으며,
"명령의 계약에만 의존한다" 는 규칙도 지킨다. 같은 저장소에서 캐시가 있을 때 `--all` 이 12초 → 0.72초가 됐다
(git 호출 1,350 → 16번).

그래서 `wtr` 는 상태 캐시를 두지 않는다. `--status` 는 볼 브랜치 이름을 모아 `git merged --porcelain <이름…>` 을 한 번
부른다. PR #263 이 없는 `git-merged` 와도 같은 답을 내고, 브랜치가 많을 때 느릴 뿐이다.

끝에서 끝까지 잰 것 (2026-12-07, 같은 임시 저장소, 캐시가 있을 때. 여섯 번 재서 흩어짐이 2% 안쪽이었다):

| 호출 | #263 의 `git-merged` | 예전 `git-merged` |
|---|---|---|
| `wtr ls -a --status` (브랜치 1,001개) | 1.21초 | 12.9초 |
| `wtr ls --status` (워크트리만) | 0.07초 | — |
| `wtr ls -a` (상태 없이) | 0.33초 | — |
| 이 저장소(워크트리 14 · 브랜치 18)의 `wtr ls -a --status` | 0.38초 | 0.58초 |

1.21초 가운데 `git merged` 가 0.72초, 상태 없는 목록이 0.33초이고, 나머지는 `wtr` 가 `new` 를 가르느라 reflog 파일을
읽는 것(이 저장소에서는 666개)과 줄을 맞추는 일이다. (같은 날 먼저 쟀을 때는 1.98초 · 0.45초였다. 차이의 까닭은 따로 확인하지
않았다. 위는 조각 7 을 마친 뒤 다시 잰 값이다.)

**tmux-dev 의 피커가 `wtr` 를 부른 뒤** (조각 7. 2026-12-07, 같은 머신, 캐시가 있을 때 가장 빠른 것). 피커는 마커 없는 목록
(`wtr ls -a`)을 먼저 띄우고 `--status` 로 다시 읽는다. 전에는 피커가 `git-merged` 를 source 하고 행의 상태를 따로 캐시했다.

| 저장소 | 첫 목록 (전 → 후) | 마커 (전 → 후) | 그 안의 `wtr ls -a` / `--status` |
|---|---|---|---|
| 이 저장소 (워크트리 14 · 브랜치 18. #263 의 `git-merged`) | 0.18초 → 0.15초 | 0.38초 → 0.41초 | 0.09초 / 0.38초 |
| 이 저장소 (예전 `git-merged`) | — | → 0.60초 | 0.09초 / 0.58초 |
| 브랜치 1,001개 (#263 의 `git-merged`) | 0.31초 → 0.39초 | 0.73초 → 1.35초 | 0.32초 / 1.21초 |
| 브랜치 1,001개 (예전 `git-merged`) | — | → 13.5초 | — |

마커의 "후" 는 피커 안에서 잰 값이다 (미리보기가 읽을 줄을 상태에 남기는 것까지. 브랜치 1,001개에서 그것이 0.08초다).
브랜치가 아주 많을 때 마커가 0.6초쯤 느려진 것은 피커의 행 캐시가 없어진 값이다. 받아들였다: 캐시는 `git-merged` 한 곳에만 두고,
피커는 첫 목록을 먼저 띄우므로 그동안에도 고를 수 있다. #263 이 없으면 전에는 행 캐시가 가리던 13초가 드러나므로 #263 을 먼저 합친다.

**미리보기.** 처음에는 미리보기가 커서를 옮길 때마다 `wtr status` 를 불렀다. 한 번에 0.3초였고(그 가운데 `git merged` 가 0.18초:
브랜치 하나를 물어도 git 을 서른 번쯤 띄운다), 브랜치 행은 만들 자리를 묻는 `wtr add -n --new-worktree` 가 스택을 찾느라 0.28초를
더 썼다. 그래서 (1) 피커가 마커까지 읽은 `wtr ls --status` 의 줄을 상태에 남기고 미리보기는 그 줄을 읽는다 (13 · 14번 칸은 이것
때문에 더했다. 행의 마커와 미리보기가 늘 같은 답이다), (2) `--new-worktree` 는 스택을 찾지 않는다, (3) `wtr status` 는 대상이
워크트리면 워크트리의 브랜치만 읽는다 (남긴 줄이 없을 때의 길이다).

| 미리보기 한 번 | 조각 7 전 | 후 | 후 (남긴 줄이 없을 때) |
|---|---|---|---|
| 이 저장소, 워크트리 행 | 0.24초 | 0.05초 | 0.33초 |
| 이 저장소, 브랜치 행 | 0.24초 | 0.10초 | 0.37초 |
| 브랜치 1,001개, 브랜치 행 | 0.28초 | 0.10초 | 0.53초 |

## 검증

- `test/wtr/run` 은 임시 저장소에서 돈다 (네트워크 없음, `/bin/bash` 3.2 로도).
- 옮겨 오는 것: `claude-plugins/jw/test/run` 의 스택 사례(아래 브랜치를 품은 워크트리, 로컬 끝이 앞서 `--tip` 으로 찾는 경우,
  지금 체크아웃이 후보일 때), `wtp` 의 검색 규칙.
- 같은 저장소에서 `wtr path` 와 `wtp`, `wtr find` 와 `branch-worktree find` 의 답을 맞대어 본다 (걷어 내기 전까지).
- `--json` 출력은 모두 `jq -e .` 를 통과해야 한다. 제목에 따옴표·역슬래시·탭·한글이 든 커밋으로 본다 (bash 가 jq 없이 JSON 을 쓴다).
