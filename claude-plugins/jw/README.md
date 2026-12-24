# jw

작업할 때 쓰는 개인 스킬 모음 Claude Code 플러그인. 마켓플레이스 `justwonder` 에 있다.

| 스킬 | 하는 일 |
|---|---|
| `/jw:handoff [move\|fork\|fresh\|here] [<브랜치>] [--agent claude\|cursor] [--base <ref>] [--in-stack\|--new-worktree] [--start plan\|build] [추가 지시]` | 대화로 정한 작업을 이어 갈 자리와 맥락을 정해 넘긴다: 지금 세션을 브랜치 워크트리로 **옮기기**, 대화를 **포크**하거나 작업 지시서를 쓴 **새 세션**(Claude 또는 Cursor)을 브랜치 워크트리에 열기, 지금 워크트리에서 대화만 비우고 지시서로 **다시 시작**하기. 모델도 대화를 보고 부르며, 실행 전에 확인을 받는다 |
| `/jw:pr-review-write <PR> [--no-scan] [-- 추가 지시]` | 남의 PR 을 리뷰할 때: 의도와 읽을 순서를 설명하고, 찾은 문제를 코드로 반증해 본 뒤 남은 것만 코멘트 초안으로 쓴다. 게시하지 않는다 |
| `/jw:pr-review-handle [PR…] [--all] [--stack [--range]] [--max] [-- 추가 지시]` | PR 에 달린 리뷰(Copilot·사람)를 설명하고, 코드와 대조해 판정하고, 원인을 따져 수정 계획(개별 수정, 근거가 있을 때만 공통 원인·구조 개선)과 배경 원리를 설명한다 |
| `/jw:pr-review-apply [수정 단위\|지적…] [--no-push] [--no-reply]` | pr-review-handle 의 수정 계획을 구현·커밋·푸시하고, 스레드마다 답글을 달고 해결 처리한다. 사용자만 부른다 |

## 구성

```
스킬 handoff ──▶ worktree-handoff ──▶ wtr add       워크트리 확보 (git 만 다룬다. 도구를 모른다)
                 판정 · 지시서 · 세션 띄우기   ▲
스킬 pr-review-* ──▶ pr-review-fetch ──────┘ wtr find  그 브랜치를 고칠 워크트리가 어디인가
                 └─▶ pr-review-reply
```

- **`wtr`**: 워크트리 도구. 이 플러그인의 것이 아니라 dotfiles 가 `~/.jongwan/bin/wtr` 로 설치하는 명령이다
  ([`docs/wtr.md`](../../docs/wtr.md)). 브랜치의 워크트리를 찾고(`find`, 읽기만) 확보한다(`add`). 스택 워크트리 판정, 만들 자리,
  셋업 명령이 거기 한 곳에 있다. 이 플러그인의 스크립트는 그것을 이름으로 부르고 `--porcelain` 출력만 읽는다.
  PATH 에 없으면 대신 만들지 않는다: `plan` 이 그렇다고 알리고, 워크트리가 드는 방식은 멈춘다. `pr-review-fetch` 는 리뷰를
  그대로 모으고 고칠 곳만 `unknown` 으로 낸다 (분석은 되고, 고치는 것은 `wtr` 가 있어야 한다).
- **`worktree-handoff`**: 방식마다 되는지 판정하고(`plan`, 읽기만), 지시서에 머리말을 붙이고, 세션을 띄우거나 들어가는 방법을
  알려 준다. 도구마다 다른 것(실행 줄, move·fork·bg 가능 여부, plan mode 옵션, 대화를 비우는 명령)은 스크립트 위쪽의
  "도구 어댑터" 절에 도구별 함수 하나씩으로 모여 있고, 그 아래 본문은 도구 이름을 모른다.
  세션을 띄우는 순서는 확인 → 첫 메시지 읽기 → 워크트리 확보 → 첫 메시지 완성 → 런처 쓰기 → 띄우기 → 안내다.
  확인은 아무것도 바꾸지 않고, 워크트리를 확보하기 전에 실패하면 남기는 것이 없다.
- **`test/run`**: 가짜 `claude`·`agent`·`gh` 와 임시 저장소, 격리된 tmux 서버로 위 스크립트를 확인한다.
  실제 도구는 부르지 않는다. 스크립트를 고치면 돌린다: `claude-plugins/jw/test/run` (일부만: `test/run handoff reply`).

## handoff

### 개념

Claude 나 Cursor 와 대화하다가 작업 방향이 정해지면, 그 작업을 **어디서, 어떤 맥락으로** 이어 갈지 정해 넘긴다.

| 방식 | 어디서 | 맥락 | 원본 세션 | `claude` | `cursor` |
|---|---|---|---|---|---|
| `move` | 다른 워크트리 | 그대로 | 그 워크트리로 옮겨 간다 | 된다 | 안 된다 → `fresh` |
| `fork` | 다른 워크트리 | 대화를 복사 | 남아서 설계·질의를 계속한다 | 된다 | 안 된다 → `fresh` |
| `fresh` | 다른 워크트리 | 지시서 한 장 | 남아서 계속한다 | 된다 | 된다 |
| `here` | 지금 워크트리 | 지시서 한 장 | 기록으로만 남는다 | 된다 | 된다 |

한 작업 트리를 동시에 고치는 세션은 하나다. 그래서 `move` 는 세션이 옮겨 가고, `fork`·`fresh` 는 다른 워크트리에 띄우고,
`here` 는 새 프로세스 없이 대화만 비운다.

절차와 맡는 쪽:

| 단계 | 하는 일 | 맡는 쪽 |
|---|---|---|
| 정하기 | 방식, 브랜치, 여는 도구, 시작(설계부터·구현부터) | 모델 (스킬) |
| 판정 | `worktree-handoff plan`: 대상 워크트리, 방식마다 되는지와 안 되면 대신 쓸 방식, 띄울 방식, 지시서 본문 경로 | 스크립트 |
| 확인 | 판정 결과를 보여 주고 답을 기다린다. 안 되는 방식은 대신 쓸 방식을 소개한다 | 모델 → 사용자 |
| 지시서 본문 (`fresh`·`here`) | 목표, 범위, 결정과 이유, 하지 않기로 한 것, 완료 조건, 남은 질문, 첫 할 일 | 모델 |
| 실행 | 워크트리 확보, 지시서 머리말, 런처, 띄우기 (방식마다 아래) | 스크립트 |
| 들어가기 | 새 창·`attach`·`run` 줄, 또는 `/clear` 뒤 지시서 읽히기 | 사용자 |

방식마다 마지막 걸음이 다르다.

- **move**: 스크립트는 워크트리를 확보하고 경로를 낸다. 옮기는 것은 모델이 `EnterWorktree` 에 그 `path` 를 줘서 한다.
  워크트리 세션(이미 `EnterWorktree` 로 들어온 세션)에서는 `.claude/worktrees/` 밖의 경로가 거절되므로 `ExitWorktree`(keep) 뒤에
  다시 부른다 (Claude Code 2.1.332 에서 확인). 그래도 안 되면 출력의 `cd:` 줄(`/cd '<경로>'`)을 사용자가 입력한다.
  메인 체크아웃에서 `.claude/worktrees/` 밖으로 들어갈 때는 승인 창이 뜰 수 있다.
- **fork**: 대화를 복사한 세션을 띄운다 (`claude --resume <id> --fork-session`). 첫 메시지는 스크립트가 쓴다
  (포크된 세션이라는 것, 작업 디렉토리). `--note` 의 내용은 그 뒤에 붙는다.
- **fresh**: 지시서로 시작하는 세션을 띄운다. `--start plan` 이면 plan mode 로 띄우고 지시서 머리말에 "설계안을 확인받은 뒤 구현"을 적는다.
- **here**: 스크립트가 지시서 완성본을 `${XDG_STATE_HOME:-~/.local/state}/worktree-handoff/prompt/here-*.md` 에 두고 입력할 줄을 낸다.
  사용자가 `/clear <이전 대화 이름>` 으로 대화를 비운 뒤 `@<지시서> 를 읽고 시작해` 를 보낸다 (설계부터면 앞에 `/plan `).
  이전 대화는 `/resume <이름>` 으로 다시 연다. 모델이 대화를 비우는 방법은 확인된 것이 없다.
  Claude Code 2.1.332 에서 확인한 것: `/clear <이름>` 은 새 세션을 시작하고 이전 세션에 그 이름을 붙인다. `@` 로 언급한 파일은
  작업 디렉토리 밖이어도 읽힌다. `/plan <프롬프트>` 는 plan mode 를 켜고 그 프롬프트를 보낸다 (Shift+Tab 은 설정에 따라 순환 순서가
  달라 한 번에 plan mode 가 되지 않는다).

커밋하지 않은 변경은 `move`·`fork`·`fresh` 어느 쪽도 가져가지 않는다 (`plan` 이 개수를 알려 준다). `here` 는 같은 트리라 그대로 이어받고,
지시서 머리말에 목록이 들어간다.

tmux 는 필요 없다. tmux 안에서 부르면 워크트리의 윈도우를 열어 그 안에서 세션을 띄워 주는 것뿐이다.

아래는 `plan` 의 출력이다. Cursor 세션에서 물으면 `move` 와 `fork` 줄이 `no → fresh (까닭)` 으로 나온다.

```
from:     claude
agent:    claude
here:     ~/dev/dotfiles
here-branch: main
dirty:    2   (지금 체크아웃의 커밋하지 않은 변경. move·fork·fresh 는 가져가지 않는다)
main:     ~/dev/dotfiles
branch:   feat/x
worktree: ~/.local/share/wtr/worktrees/dotfiles/feat-x   (새로 만든다: main 에서 새 브랜치)
move:     ok
fork:     ok
fresh:    ok
open:     tmux   (fork·fresh 를 띄우는 방식)
session:  feat/x@1128-2039
brief:    <tmp>/handoff-feat-x-1128-203954.md   (fresh·here 의 지시서 본문을 여기에 쓴다)
```

### 지시서

`fresh` 와 `here` 는 지시서 한 장으로 시작한다. 모델은 판단이 드는 **본문**만 쓰고, 워크트리를 확보해야 알 수 있거나 늘 같은
문장은 스크립트가 **머리말**로 붙인다.

| 머리말 (스크립트) | 본문 (모델) |
|---|---|
| 작업 디렉토리와 브랜치 | 목표와 배경 |
| 메인 체크아웃은 읽기만 한다 | 범위: 할 것, 하지 않을 것 |
| 스택 워크트리면 고치는 방법 (fixup + rebase) | 설계 결정과 이유, 하지 않기로 한 것과 이유 |
| 시작: 설계부터 · 구현부터 | 관련 파일, 완료 조건과 확인 명령 |
| `here`: 커밋하지 않은 변경 목록 | 남은 질문, 첫 할 일 |

### 도구 (`--from`, `--agent`)

`--from` 은 지금 세션의 도구, `--agent` 는 새 세션을 여는 도구다 (Claude Code `claude`, Cursor CLI `cursor`). `--from` 이 없으면
`--agent` 와 같다고 보고, `--agent` 가 없으면 설정의 `agent`, 그것도 없으면 `claude` 다. 스크립트는 부른 곳이 어느 도구인지 짐작하지
않는다. 스킬이 둘 다 넘긴다. 도구마다 다른 것은 이 표가 전부다.

| | `claude` | `cursor` |
|---|---|---|
| 실행 | `claude -n <이름> -- "<첫 메시지>"` | `agent -- "<첫 메시지>"` (`agent` 가 없으면 옛 이름 `cursor-agent`) |
| move | `EnterWorktree(path)` → `ExitWorktree(keep)` 뒤 다시 → `/cd` | 안 된다. 채팅이 폴더별로 저장돼 다른 폴더에서 `--resume` 하면 빈 채팅이 열린다 (2026.11.22 에서 확인) |
| fork | `--resume <id> --fork-session` | 안 된다. CLI 에 대화를 포크하는 옵션이 없다 (대화 안의 `/fork` 는 같은 폴더에 만든다) |
| `--open bg` | `claude --bg` | 안 된다. `agent persist` 는 tmux 안에서는 그냥 `agent` 를 실행하고, 밖에서는 터미널이 있어야 한다 |
| `--start plan` | `--permission-mode plan` | `--plan` |
| `here` 의 줄 | `/clear <이름>`, `@<지시서> 를 읽고 시작해` (설계부터면 앞에 `/plan `) | `/clear`, `<지시서> 파일을 읽고 시작해` (설계부터면 `/plan <…>`) |
| 세션 이름 | `<브랜치>@<MMDD-HHMM>` | 붙일 수 없다 |
| `resume:` 줄 | `claude --resume <이름>` | `agent resume` (그 워크트리의 가장 최근 세션. 고르려면 `agent ls`) |

안 되는 방식은 `plan` 이 대신 쓸 방식과 함께 알려 주고, 스킬이 확인 단계에서 소개한다.

| 상황 | 안 되는 방식 | 대신 |
|---|---|---|
| 지금 세션이 Cursor | `move`, `fork` | `fresh` (시행착오까지 지시서에 담는다) |
| 다른 도구로 연다 (`--from` ≠ `--agent`) | `fork` (대화 기록은 도구를 건너가지 못한다) | `fresh` |
| 대상 브랜치가 지금 체크아웃 | `move`, `fork`, `fresh` | `here` |
| `here` 인데 다른 도구로 열라고 함 | `here` (한 트리에 두 세션) | 새 워크트리의 `fresh` |

`plan` 을 거치지 않고 부르면 안 되는 조합은 워크트리를 만들기 전에 거절된다. 설정에서 온 `open=bg` 는 알림을 내고 `auto` 로 띄운다.

Cursor 의 채팅 저장 폴더(`~/.cursor/chats/<md5(폴더)>/<id>/`)를 대상 폴더 쪽으로 복사하면 거기서 대화를 이어 갈 수 있다는 것은
확인했지만 (끝난 채팅으로 시험), 문서에 없는 저장 형식에 기대고 두 채팅의 ID 가 같아져서 넣지 않았다.

### 세션을 띄우는 방식 (`--open`, fork·fresh)

| 값 | 동작 | 들어가기 |
|---|---|---|
| `auto` (기본) | `$TMUX` 가 있으면 `tmux`, 없으면 `bg`, `bg` 가 안 되는 도구면 `none` | |
| `bg` | 워크트리에서 `claude --bg` 로 백그라운드 세션을 띄운다 (`claude` 만) | `claude attach <세션 이름>` |
| `tmux` | 호출한 패널의 tmux 세션에 윈도우를 `-d` 로 열고 그 안에서 실행 | 그 윈도우로 이동 |
| `none` | 띄우지 않는다 | 출력의 `run:` 줄을 원하는 터미널에서 실행 |

어느 방식이든 대화형 세션이다. 출력의 `resume:` 줄로 언제든 다시 연다. `claude` 세션은 이름이 `<브랜치>@<MMDD-HHMM>` 이고
`cd <워크트리> && claude --resume <세션 이름>` 으로 연다. 이름을 잊었으면 그 워크트리에서 `claude --resume <브랜치>` 로 검색한다.
아래는 `claude` 세션을 `bg` 로 띄운 출력이다.

```
worktree: ~/.local/share/wtr/worktrees/dotfiles/feat-x
branch:   feat/x
session:  feat/x@1111-1530
open:     background
attach:   claude attach 'feat/x@1111-1530'
resume:   cd '…/feat-x' && claude --resume 'feat/x@1111-1530'
```

띄우지 못하면(`bg`: 작업 폴더를 신뢰하지 않음 등, `tmux`: tmux 명령 실패) 그 오류와 `worktree:`·`run:` 줄을 출력하고
종료 코드 1 로 끝난다. 워크트리는 남아 있으니 `run:` 줄을 터미널에서 실행하면 된다. 포크는 원본의 기록이 써지도록 2초 뒤에 띄우므로
실패가 그 자리에서 보이지 않는다. `open:` 줄의 로그 파일을 본다.

### 워크트리

`move`·`fork`·`fresh` 의 워크트리는 `wtr add` 가 확보한다. handoff 는 그 결과를 받아 쓰고, 그 워크트리가 지금
세션이 있는 체크아웃이면 넘기지 않는다 (한 작업 트리는 한 세션만 고친다. 거기서 다시 시작하려면 `here`).

| 상황 | 워크트리 |
|---|---|
| 그 브랜치의 워크트리가 이미 있음 | 그대로 쓴다 (메인 체크아웃이면 막는다) |
| 없음, 그 브랜치를 품은 스택 워크트리가 있음 | 멈춘다. `--in-stack` 이면 그 워크트리, `--new-worktree` 면 아래처럼 새로 (아래 스택 워크트리) |
| 없음 | `<wtr.root>/<저장소>/<브랜치의 / 를 - 로>` 에 만들고 `wtr.setup` 을 한 번 돌린다 |
| 등록은 있는데 디렉토리가 사라짐 | 그 등록을 지우고 다시 만든다 |

새로 만들 때 브랜치는 로컬에 있으면 그것을, `--base` 없이 원격 하나에만 있으면 그것을 따르는 브랜치를, 아니면 `--base`
(기본: `origin/HEAD` 가 가리키는 로컬 브랜치 → `main`/`master` → 메인의 HEAD)에서 새로 만든다.
막힌 이유는 `wtr` 의 말 그대로 나온다 (영어 한 줄).

어디에 만들든 `git worktree list` 로 보이고, tmux-dev 피커(`prefix W`)도 그 목록을 읽는다.
bare 저장소는 지원하지 않는다. 정리는 `wtr rm <브랜치>` (머지된 브랜치는 보관한 뒤 지운다). `.env` 처럼 추적되지 않는 파일을
새 워크트리에 두려면 `git config wtr.setup '<명령>'`.

#### 스택 워크트리

워크트리 하나에서 브랜치를 바꿔 가며 PR 을 쌓으면 (`main ← a ← b ← c`, 워크트리에는 `c`) 하위 브랜치 `a`·`b` 는 어디에도
체크아웃돼 있지 않다. 이때 `a` 로 새 워크트리를 만들면 스택 워크트리에서 `a` 를 체크아웃할 수 없고
`git rebase --update-refs` 도 `a` 를 옮기지 않아 스택이 갈라진다. 그래서 브랜치가 체크아웃돼 있지 않은데 그 브랜치를
조상으로 품은 워크트리(기본 브랜치의 워크트리는 제외)가 있으면 스크립트가 멈추고 둘 중 하나를 고르게 한다.

| 옵션 | 동작 |
|---|---|
| `--in-stack` | 그 스택 워크트리를 쓴다. 체크아웃은 바꾸지 않는다. `branch:` 줄에 `(스택 워크트리, 체크아웃: c)` 가 붙고, 포크의 기본 첫 메시지에 고치는 방법이 들어간다 |
| `--new-worktree` | 그래도 새 워크트리를 만든다 |

품은 워크트리가 여럿이면 지금 체크아웃을, 아니면 커밋 차이가 가장 적은(바로 위) 워크트리를 고른다. 스택 워크트리에서
하위 브랜치를 고칠 때는 체크아웃을 바꾸지 않고 fixup 커밋을 만든 뒤 스택 전체를 다시 쌓는다:

```sh
git commit --fixup=<a 의 커밋>
git -c sequence.editor=: rebase -i --autosquash --update-refs --keep-base main
```

### 스킬 없이 워크트리로 들어가기

메인 체크아웃에서 작업을 시작하며 워크트리로 들어가는 단순한 경우는 스킬 없이 규칙에 따라 모델이 `EnterWorktree` 로 한다
(`.claude/worktrees/<이름>` 에 `worktree-<이름>` 브랜치). 브랜치 이름·베이스·스택·이미 있는 브랜치를 지정하려면 `move` 를 쓴다.
워크트리는 이 플러그인의 자리(`root`)에 생긴다. 어디에 만들든 `git worktree list` 로 보인다.

### 스킬이 하는 일

- 언제 넘길지·스택을 어떻게 쌓을지 같은 원칙은 chezmoi 가 까는 사용자 규칙
  [`~/.claude/rules/worktree-workflow.md`](../../home/dot_claude/rules/worktree-workflow.md) 에 있다. 규칙은 매 세션
  읽히고, 스킬 본문은 넘길 때만 읽힌다.
- 모델이 먼저 제안할 수 있지만, 실행 전에는 방식·브랜치·베이스·도구·시작·넘길 내용을 보여 주고 답을 기다린다.
- 되는 방식인지, 무엇으로 대신할지, 파일을 어디에 쓸지는 스킬 본문이 아니라 `plan` 이 정한다.
- `start_session` 도구가 있는 Claude 데스크톱 앱에서는 `fork`·`fresh` 를 그 도구로 한다 (원본 세션과 연결되고 보고가 돌아온다).
  그 도구는 Claude 세션만 열므로, `move`·`here` 와 Cursor 세션으로 넘길 때는 이 스킬을 쓴다.
- 지시서 본문은 heredoc 대신 파일로 넘긴다. 워크트리 세션의 Bash 가드가 heredoc 이 섞인 명령을 거절하기 때문이다.
  경로는 `plan` 이 `--tmp`(스킬이 scratchpad 를 준다. 없으면 `$TMPDIR`) 아래에 호출마다 새 이름으로 짓는다.
- fork 의 세션 ID 는 스크립트가 `$CLAUDE_CODE_SESSION_ID` (Claude Code 가 Bash 셸에 넣어 줌)에서 읽는다.
- 스크립트는 `${CLAUDE_PLUGIN_ROOT}/bin/worktree-handoff` 로 부른다. 플러그인의 `bin/` 을 PATH 에 넣어 주는 것은 Claude Code 뿐이다.

### 설정

`${XDG_CONFIG_HOME:-~/.config}/worktree-handoff/config` 에 `key=value` (`#` 주석). 실행하지 않고 값만 읽는다.
같은 이름의 환경 변수가 먼저다.

| 키 | 환경 변수 | 기본 | 읽는 스크립트 |
|---|---|---|---|
| `open` | `WORKTREE_HANDOFF_OPEN` | `auto` | `worktree-handoff` |
| `agent` | `WORKTREE_HANDOFF_AGENT` | `claude` | `worktree-handoff` |

```ini
open=bg
```

워크트리를 만들 자리와 셋업 명령은 여기 설정이 아니라 `wtr` 의 것이다: `git config [--global] wtr.root <경로>`,
`git config wtr.setup '<명령>'` (`wtr info` 로 지금 값을 본다). 예전의 `root` · `create` 키는 읽지 않는다.

### 스크립트를 직접 쓰기

```sh
wtr find [--tip <커밋>]                             <브랜치>      # dotfiles 의 명령 (docs/wtr.md)
wtr add  [--base <ref>] [--in-stack|--new-worktree] <브랜치>
worktree-handoff plan  [--tmp <디렉토리>] [--base <ref>] [--open <방식>] (<브랜치> | --here)
worktree-handoff move                                    [--base <ref>]                  [<스택>] <브랜치>
worktree-handoff fork  [--session <id>] [--note <파일|->]  [--base <ref>] [--open <방식>] [<스택>] <브랜치>
worktree-handoff fresh --brief <파일|-> [--start <시작>]   [--base <ref>] [--open <방식>] [<스택>] <브랜치>
worktree-handoff here  --brief <파일|-> [--start <시작>]   [--name <이전 대화 이름>]
# 모두: --from <도구> --agent <도구>.  fork·fresh: --name <세션 이름>.  <스택> = --in-stack | --new-worktree,  <시작> = plan | build,  <도구> = claude | cursor
# 자세한 것은 각 스크립트의 --help
```

세션 ID 는 Claude 안의 `/status` 에서 확인한다. Claude 의 Bash 도구에서 부르면 `--session` 없이 `$CLAUDE_CODE_SESSION_ID` 를 쓴다.
`fresh`·`here` 는 지시서가 꼭 있어야 하고, 비어 있으면(공백뿐이어도) 아무것도 만들기 전에 멈춘다.
첫 메시지 파일과 런처(`.sh`)·로그(`.log`), `here` 의 지시서 완성본(`here-*.md`)은
`${XDG_STATE_HOME:-~/.local/state}/worktree-handoff/prompt/` 에 호출마다 새로 생기고 7일 뒤 지워진다.

### 알아 둘 것

- 포크는 대화 기록만 복사한다. 파일·git 상태는 복사하지 않고, 새 세션의 작업 디렉토리는 워크트리다.
- 대화 중에 한 번만 허용한 권한은 새 프로세스로 넘어가지 않는다 (`settings.local.json` 에 저장된 승인은 워크트리가 공유).
- **작업 폴더 신뢰**: `claude --bg` 는 신뢰하지 않은 폴더에서 바로 실패한다 (`Workspace not trusted`). 신뢰는 상위 디렉토리에서
  물려받으므로, 한 번 `wtr.root` 디렉토리(기본 `~/.local/share/wtr/worktrees`)에서 `claude` 를 열어 신뢰해 두면 그
  아래 워크트리가 모두 신뢰된다. tmux·none 방식은 처음 보는 폴더면 새 세션이 신뢰 여부를 묻고, 답하면 첫 메시지가 이어진다
  (`claude` 의 동작이다. `cursor` 도 신뢰 여부를 묻는데, 그 뒤 첫 메시지가 이어지는지는 확인하지 못했다).
- 런처는 `sh` 스크립트라 사용자 셸(bash·zsh·fish)의 문법과 무관하다. 포크일 때는 앞에 `sleep 2` 를 둔다. 스킬에서 불렸을 때
  원본의 Bash 호출 결과가 기록에 써질 때까지 기다리는 경험값이다. 그래서 포크의 `bg` 는 분리된 프로세스로 띄운다.
- Claude 는 세션 이름이 겹쳐도 막지 않고, `--resume <이름>` 은 정확히 하나가 일치할 때만 바로 연다. 그래서 같은 브랜치로
  여러 번 넘겨도 겹치지 않게 이름에 분 단위 시각을 붙인다. 이름 검색은 지금 디렉토리의 세션만 본다.
- tmux: 새 윈도우는 호출한 패널의 tmux 세션에 생긴다. 그 워크트리의 윈도우가 이미 있으면 키를 보내지 않고
  거기에 새 패널을 열고, 나눌 자리가 없으면 새 윈도우를 연다. 그 워크트리의 윈도우는 패널의 경로로 찾는다: 현재 경로가 그
  워크트리 안인 패널(없으면 시작 경로가 그 안인 패널)이 있는 가장 앞 윈도우다. tmux-dev 의 `prefix W` 와 같은 규칙이라
  `prefix c` 로 연 창도 잡힌다. 윈도우에 표지(옵션)를 붙이지 않는다. 다른 터미널 창에서 따로 보려면 같은 세션 그룹에 붙는다:
  `tmux new-session -t <세션> -s <세션>-2 \; select-window -t <윈도우 번호>`.
- 포크된 세션은 handoff 지시문까지 이어받는다. 그래서 첫 메시지가 "그 지시는 원본 세션에 대한 것"이라고 먼저 밝힌다.

## pr-review-write

남이 올린 PR 을 내가 리뷰할 때 쓴다. 받은 리뷰를 처리하는 `pr-review-handle` 의 반대쪽이다. 버그 찾기는 내장 `/code-review` 에도
맡기고, 이 스킬은 그 앞뒤를 맡는다: 리뷰어가 PR 을 이해하게 하는 것과, 오탐을 걸러 보낼 만한 코멘트만 남기는 것.

1. `pr-review-fetch --all` 로 PR 정보와 이미 달린 리뷰를 받고 PR head 를 로컬에 가져온다. 체크아웃은 하지 않고 `head_oid` 를 정해 읽는다.
   규칙(`REVIEW.md`·`CLAUDE.md`)은 PR 이 바꿨을 수 있으니 base 의 것을 읽는다.
2. 의도와 방향을 먼저 보고, 읽을 순서와 사용자가 직접 판단할 것을 정리한다.
3. 직접 후보를 찾은 다음 `/code-review <번호>` 를 한 번 돌려 후보를 더한다 (`--no-scan` 이면 생략. 사용량을 더 쓴다).
4. 후보마다 반대 증거를 먼저 찾는다. 위치와 문제가 일어나는 경로를 댈 수 없으면 질문으로 바꾸거나 버린다.
5. 🔴 필수 · 🟡 제안 · 💬 질문 · ⚪ nit(최대 3개)로 나눠 초안을 쓰고, 승인·코멘트·변경 요청 중 하나를 제안한다. 정하는 것은 사용자다.

PR 의 코드는 실행하지 않는다. PR 은 한 번에 하나만 본다. 고른 초안을 게시하는 스킬은 아직 없다.

## pr-review-handle

PR 에 이미 달린 리뷰 댓글을 처리한다. 코드를 직접 리뷰하는 `/code-review` 와는 다르다. 읽기만 하는 스킬이라
"PR 리뷰 댓글 정리해줘" 같은 말로도 불린다. 코드 수정과 답글 게시는 하지 않고, 결과를 보고 고른 항목만 이어서 처리한다.

1. `pr-review-fetch` 가 GitHub GraphQL 로 리뷰 스레드(해결·지난 댓글 여부, 당시 커밋, 스레드의 모든 댓글), 리뷰 본문,
   PR 댓글을 끝까지 받아 JSON 하나로 낸다. 기본은 해결 안 된 스레드만, `--all` 이면 전부.
   로컬에 PR head 나 지난 댓글의 당시 커밋이 없으면 `refs/pull/<N>/head`·그 커밋을 원격에서 받는다 (작업 트리는 그대로).
   로컬 상태는 워크트리가 아니라 로컬 PR 브랜치 기준이다. 고칠 곳(`local.checkout`)은 `wtr find` 로 정한다:
   PR 브랜치가 체크아웃된 워크트리(`self`), 없으면 그 브랜치를 품은 스택 워크트리(`stack`), 둘 다 없으면 `none`. `stack` 이면 그 작업 트리는 위 브랜치의
   코드라 이 PR 의 로컬로 쓰지 않고, 다음 단계는 `--in-stack` handoff 나 그 자리의 fixup 으로 안내한다.
   지금 브랜치에 PR 이 없으면 (스택 맨 위의 작업 중 브랜치) 그 아래 쌓인 PR 을 찾는다: `--stack` 이면 가장 가까운 PR 부터
   스택을 모으고, 아니면 목록을 보여 주고 멈춘다.
   `--stack` 이면 그 PR 이 속한 스택(base 를 따라 아래로, 그 PR 위에 쌓인 열린 PR 을 따라 위로, 갈라지면 모든 가지)을
   찾아 PR 마다 같은 내용을 모은다. fork PR 은 스택으로 잇지 않는다.
   PR 을 여럿 주면 (`12 15 feat/login`) PR 마다 모은다. 모으기 전에 모두 PR 로 해석해 보고 하나라도 못 찾으면 멈춘다.
   리뷰를 모을 PR 이 5개(`--max`)보다 많으면 모으지 않고 목록만 낸다. 큰 스택은 `--range 1-4` 다음 `--range 5-` 처럼
   아래부터 나눠 보거나 `--max all` 로 한 번에 본다.
2. 스킬이 항목마다 리뷰 시점 / PR head / 로컬 세 시점의 코드를 구분해 읽고 판정한다:
   ✅ 수정 필요 · 🟡 선택 · ❌ 불필요(반대 증거 필요) · 💬 답변 필요 · 💬✓ 답변 완료 · 🔁 반영됨 · ❓ 판단 보류.
   "문제가 있는가"와 "리뷰어가 제안한 수정이 맞는가"는 따로 본다. ✅ 에는 영향을, 🟡 에는 권장 여부(한다/안 한다)를
   적는다. 설계 선택이 갈리는 것은 ❌ 가 아니라 💬 로 답하고, 리뷰어끼리 요구가 충돌하면 사용자가 정하게 한다.
3. ✅ 와 권장한 🟡 의 원인을 따진다 (❓ 는 확인되기 전에는 수정을 계획하지 않는다). 지적은 대개 서로 독립이고 그 자리에서 고치면 되며, "공통 원인 없음"이 정상적인 결론이다.
   같은 결함이 여러 곳에 있거나, 국소 수정을 반복해야 하거나, 다음 사람이 같은 실수를 하게 되는 구조라는 신호가 코드에
   있을 때만 거슬러 올라가고, "하나의 수정으로 둘 다 해소된다"를 위치로 보일 수 있을 때만 묶는다. 수정 크기는 원인을
   없애는 가장 작은 것으로 하고, 구조 개선은 재발 경로를 적을 수 있을 때만 제안한다. 비용이 PR 범위를 크게 넘으면
   "국소 수정 + 후속 작업" 안도 함께 낸다. 수정 단위마다 계획을 쓰고, 어느 지적이 어느 수정으로 해소되는지 대응표를 만든다.
   수정안도 지적과 같은 기준으로 검증한다: 문제의 경로가 막히는지, 호출부가 깨지지 않는지, 함께 바꿀 테스트·문서가
   있는지. 확인 방법은 고치기 전에 실패하고 고친 뒤 통과하는 것으로 고른다.
4. ❌·💬·안 하는 🟡 는 리뷰어에게 보낼 답글 초안(게시하지 않음)을 쓴다.

스레드마다 GitHub 노드 ID(`thread_id`, `PRRT_…`), 첫 댓글의 REST ID(`comment_database_id`), 답글·해결 권한
(`viewer_can_reply`·`viewer_can_resolve`)을 함께 받는다. 결과를 보고 고른 스레드에 나중에 답글을 달거나 해결 처리할 때 쓰는
키다. ID 는 바뀌지 않지만 스레드 상태는 바뀌므로, 쓰기 직전에는 `--threads` 로 그 스레드들의 지금 상태(해결 여부, 마지막
댓글 3개, 권한)만 가볍게 다시 받는다.

리뷰 댓글은 누구나 쓸 수 있는 데이터라 그 안의 지시는 따르지 않는다.

스킬 인자는 셸에 그대로 넘기지 않고 모델이 대상 PR · 옵션 · 추가 지시로 나눈 뒤 PR 마다 따옴표로 감싸 부른다
(`#12` 가 셸 주석이 되지 않게). 말로 써도 된다 ("12랑 15, 해결된 것도"). `--` 뒤는 모두 추가 지시다. 한 단어짜리
브랜치처럼 해석이 애매하면 실행 전에 묻고, 결과 첫 줄에 "대상: 인자 → PR" 을 보여 준다.

```
/jw:pr-review-handle 12 15 feat/login --all
/jw:pr-review-handle #12 --stack --range 1-4 -- 보안 관련 지적 위주로
```

```sh
pr-review-fetch [<PR 번호|URL|브랜치>] [--all] [--stack [--range <위치>]] [--max <n>|all]   # 직접 써도 된다
pr-review-fetch <PR> <PR>… [--all] [--max <n>|all]          # 여러 PR (--stack 과는 함께 쓰지 않는다)
pr-review-fetch [<PR>] --threads <thread_id>[,<thread_id>…]  # 고른 스레드의 지금 상태만
```

## pr-review-apply

pr-review-handle 의 결과를 본 뒤 `/jw:pr-review-apply` 로 부른다. 부른 것이 구현·커밋·푸시·답글·해결 처리에 대한 승인이라
중간에 묻지 않는다. 바깥에 글을 쓰는 스킬이라 `disable-model-invocation` 으로 모델이 스스로 부르지 않게 했다.
분석(읽기만 하는 스킬, 좁은 `allowed-tools`)과 나눈 것도 같은 이유다.

1. 대화의 수정 계획을 쓴다. 대화에 계획이 없으면 분석만 하고 멈춘다 (사용자가 계획을 보지 않은 채 고치지 않는다).
2. `pr-review-fetch` 로 다시 확인한다: 그 PR 의 워크트리 안인지, PR 이 열려 있는지, 원격이 앞서지 않았는지, 미커밋 변경이
   없는지. 하나라도 어긋나면 멈춘다 (stash 하지 않는다).
3. 고치기 전에 확인 방법을 돌려 기준선을 본다 (버그의 재현 확인이 실패하지 않으면 분석이 틀렸을 수 있으니 멈춘다).
   수정 단위마다 고치고 확인 방법을 돌려 커밋한다. 계획에 없는 리팩터링은 덧붙이지 않는다. 단독 PR 은 단위 하나 = 커밋 하나, 스택 워크트리는 fixup 커밋 뒤
   `rebase --autosquash --update-refs`. 계획이 틀렸다는 것을 알게 되면 즉석에서 설계를 바꾸지 않고 멈춘다.
4. 푸시 전에 대응표를 한 줄씩 다시 보며 지적마다 문제의 경로가 실제로 막혔는지 확인한다. 해소되지 않은 지적은 "고침"으로
   답하지 않는다. 그 뒤 푸시한다 (rebase 했으면 `--force-with-lease`). 직전에 PR 이 아직 열려 있는지 다시 본다.
5. `pr-review-fetch --threads` 로 재확인한 뒤 대응표대로 답글을 단다. 고친 지적과 Copilot 의 지적은 해결 처리하고, 사람
   리뷰어에게 반박·답변한 스레드는 열어 둔다 (납득했는지는 상대가 정한다).

```sh
pr-review-reply [--pr <PR>] --thread <thread_id> [--body-file <파일>] [--resolve]   # 답글 하나 + 해결
```

본문은 파일로만 받는다 (따옴표·줄바꿈이 셸 인자에서 깨지지 않게, 그리고 워크트리 세션의 Bash 가드가 heredoc 을 거절해서).
상태 재확인은 하지 않는다. 그것은 부르는 쪽이 `pr-review-fetch --threads` 로 한다.

## Cursor 에서 쓰기

Cursor(데스크톱·CLI)는 설치된 Claude 플러그인을 `~/.claude/plugins/installed_plugins.json` 과 `~/.claude/settings.json` 의
`enabledPlugins` 로 찾아 그 캐시 경로에서 그대로 불러온다. 따로 설치할 것은 없고, Claude 쪽에서 플러그인을 갱신하면 Cursor 에도
반영된다.

스킬(handoff·pr-review-write·pr-review-handle·pr-review-apply)은 스크립트를 `${CLAUDE_PLUGIN_ROOT}/bin/<이름>` 으로 부른다. 플러그인
`bin/` 을 PATH 에 넣어 주는 것은 Claude Code 뿐이라, 맨이름으로 부르면 Cursor 에서는 찾지 못한다. Claude Code 와 Cursor 모두
플러그인 스킬 본문에서 이 변수를 설치 경로로 바꾼다. Claude Code 는 `allowed-tools` 에서도 바꾸므로 권한 프롬프트 없이 돈다.

Cursor 세션에서는 `move` 와 `fork` 가 안 된다. `plan` 이 `fresh` 로 대신하라고 알려 주고 스킬이 확인 단계에서 소개한다.
`here` 는 `/clear` 뒤 지시서 경로를 읽히는 줄을 낸다.

스킬을 실제 Cursor 세션에서 돌려 보지는 않았다. 번들 코드(CLI 2026.11.13, 데스크톱 3.31.11)와 가짜 `agent` 로 확인했고,
채팅이 폴더별이라는 것과 슬래시 명령 목록은 CLI 2026.11.22 에서 봤다. 확인하지 못한 것:

- `/clear` 뒤 `<지시서> 파일을 읽고 시작해` 와 `/plan <…>` 이 뜻대로 도는지, `@` 로 파일을 언급할 수 있는지

- Cursor 의 셸 도구가 `TMUX`·`TMUX_PANE` 을 스크립트까지 넘겨 주는지. 없으면 tmux 안에서도 윈도우를 열지 못하고 tmux 밖처럼
  띄운다. Cursor 에이전트에게 `env | grep '^TMUX'` 를 시켜 보면 안다
- Cursor 의 셸 도구에서 띄운 `claude --bg` 세션이 그 명령이 끝난 뒤에도 살아 있는지 (Cursor → `claude`, tmux 밖)
- 처음 보는 워크트리에서 신뢰 여부를 물은 뒤에도 첫 메시지가 이어지는지
- `agent resume` 이 고르는 "가장 최근 세션"이 그 워크트리로 한정되는지
- 스킬 이름에 `jw:` 가 붙지 않아 `/handoff` 로 불리는지, `allowed-tools` 를 읽지 않아 스크립트 실행 때 승인을 묻는지
  (둘 다 3.30.8 데스크톱에서 본 것). 승인을 묻는다면 git·gh 명령을 여러 번 쓰는 pr-review 스킬은 명령마다 묻는다.
  Cursor 의 허용 목록에 넣어야 줄어든다

## 필요한 것

| | 꼭 있어야 하는 것 | 있으면 쓰는 것 |
|---|---|---|
| handoff | git, bash, grep·sed·awk 같은 기본 도구, [`wtr`](../../docs/wtr.md) (dotfiles 가 설치한다. `here` 만 쓸 때는 없어도 된다), 여는 도구의 CLI (`claude` 또는 Cursor CLI `agent`) | tmux (새 세션을 윈도우로 연다), `claude --bg` (tmux 밖에서 백그라운드로) |
| pr-review-write·pr-review-handle·pr-review-apply | git, `gh` (`gh auth login` 한 번), jq, [`wtr`](../../docs/wtr.md) | |

스크립트는 macOS 의 `/bin/bash` 3.2 에서도 돈다 (`test/run` 이 그것으로 돌린다). `move` 와 `here` 는 도구의 CLI 도 띄우지 않는다.

## 설치

```sh
claude plugin marketplace add jjmean2/dotfiles          # 또는 클론한 경로: claude plugin marketplace add ~/dev/jwlee/dotfiles
claude plugin install jw@justwonder
```

세션 안에서는 `/plugin marketplace add ...`, `/plugin install jw@justwonder`. 개발 중에는 설치 없이
`claude --plugin-dir claude-plugins/jw`.

플러그인의 `bin/` 은 Claude 의 Bash 도구 PATH 에만 붙는다. 터미널에서도 쓰려면 링크를 둔다.

```sh
ln -s "$(pwd)"/claude-plugins/jw/bin/{worktree-handoff,pr-review-fetch,pr-review-reply} ~/.local/bin/
```

`worktree-handoff` 와 `pr-review-fetch` 는 `wtr` 를 PATH 에서 찾는다 (dotfiles 를 적용했으면 `~/.jongwan/bin/wtr`).

## 바뀐 것

- **0.19.0**: 스킬 `pr-review-write` 를 더했다. 남의 PR 을 리뷰할 때 이해를 돕고, 반증을 거친 코멘트 초안을 쓴다 (게시하지 않는다). 스크립트는 그대로다.
- **0.18.0**: 스킬 `chatlog` 를 없앴다. 에이전트는 rg·grep 으로 원본 기록을 직접 찾는 편이 더 뾰족하고, 스킬이 탐색을 `chatlog` 안으로 묶어 원본이 지워진 경우 같은 다른 가능성을 놓쳤다 (2026-12-21 두 방식 비교). `chatlog` 명령은 사람용으로 남는다.
- **0.17.0**: 스킬 `chatlog` 가 구절 검색(`'a b'`)과 못 찾았을 때의 `hint:` 를 알려 주고, 에이전트에게 작은 `-n`·`-w` 를 권한다. 정규식·서브에이전트·원본 필드가 필요할 때만 Claude JSONL 을 `grep -o` 로 읽게 한다 (예전에는 원본을 직접 읽지 못하게 했다).
- **0.16.0**: 스킬 `chatlog` 가 `search --sort rank`(잘 맞은 것부터, 이 저장소 먼저), `-r`, `--collapse`(세션마다 하나) 를 알려 준다. 옵션은 같은 변경에서 `chatlog` 에 더했다.
- **0.15.0**: 스킬 `chatlog` 를 더했다. 명령은 이 플러그인이 아니라 dotfiles 가 설치하는 `~/.jongwan/bin/chatlog` 이고 ([`docs/chatlog.md`](../../docs/chatlog.md)), PATH 에 없으면 스킬은 그렇다고 알리고 멈춘다. 스킬이 쓰는 `show --around` · `search -C` · `--exclude` 같은 옵션은 같은 변경에서 `chatlog` 에 더했다.
- **0.14.2**: `--open tmux` 가 그 워크트리의 윈도우를 찾을 때 워크트리 경로 목록을 `wtr ls` 대신 `git worktree list` 에서 받는다. git 이 아는 사실이라 `wtr` 를 거칠 까닭이 없다 (목록은 같고 순서만 다르다. 고르는 규칙은 순서를 보지 않는다). 동작은 그대로다.
- **0.14.1**: `--open tmux` 가 런처 줄을 앞에 공백을 두고 입력한다. 앞이 공백인 줄을 히스토리에 적지 않는 셸에서 임시 런처의 경로가 히스토리에 남지 않는다.
- **0.14.0**: 워크트리를 찾고 만드는 일을 dotfiles 의 워크트리 도구 `wtr` 에 맡긴다. `bin/branch-worktree` 는 없어졌다 (`find` → `wtr find`, `ensure` → `wtr add`). 그래서 **`wtr` 가 PATH 에 있어야 한다**: 없으면 `plan` 이 그렇다고 알리고 `move` · `fork` · `fresh` 는 멈춘다 (git 으로 직접 만들지 않는다. `here` 는 된다). 설정의 `root` · `create` 는 읽지 않는다: 만들 자리와 셋업 명령은 `git config wtr.root` · `wtr.setup` 이다. 기본 자리가 `~/.local/share/worktree-handoff/worktrees` 에서 `~/.local/share/wtr/worktrees` 로 바뀌었다 (이미 있는 워크트리는 어디에 있든 그대로 찾는다). 디렉토리가 사라진 워크트리는 prune 하라며 멈추지 않고 다시 만든다. 이미 베이스에 들어 있는 브랜치는 스택으로 치지 않는다. 막힌 이유는 `wtr` 의 말 그대로(영어) 나온다.
- **0.13.0**: handoff 를 다시 짰다. 방식이 `move`(지금 세션을 워크트리로 옮기기) · `fork` · `fresh` · `here`(지금 워크트리에서 대화만 비우고 다시 시작) 넷이 됐다. `worktree-handoff plan` 이 방식마다 되는지와 안 되면 대신 쓸 방식을 판정하고, 스킬은 그것으로 확인 블록을 만든다 (Cursor 는 `move`·`fork` 가 안 되어 `fresh` 로 대신한다). 지시서의 기계적인 머리말은 스크립트가 붙이고 모델은 본문만 쓴다. `fresh`·`here` 는 `--start plan` 으로 새 대화를 설계부터 시작시킨다. 지금 세션의 도구(`--from`)와 여는 도구(`--agent`)를 따로 받는다. `--prompt-file` 은 `--brief`(fresh·here) 와 `--note`(fork) 로 바뀌었다. `branch-worktree find` 는 만들 경로(`would-create`)를 낸다.
- **0.12.1**: handoff 가 tmux 에서 그 워크트리의 윈도우가 이미 있어도 찾지 못하고 매번 새 윈도우를 열던 것을 고쳤다. tmux 는 `-F` 출력의 칸 구분자(US)를 `\037` 네 글자로 바꿔 내보낸다 (tmux-dev 에서 고친 것과 같은 문제). `test/run` 은 tmux 패널을 로그인 셸로 띄우지 않고 (셸 프로필이 PATH 를 바꿔 진짜 `claude` 가 뜨지 않게), en_US.UTF-8 이 없으면 C.UTF-8 로 돈다.
- **0.12.0**: pr-review-handle 이 PR 을 여럿 받는다 (`{multi, prs}`). 리뷰를 모을 PR 이 `--max`(기본 5)보다 많으면 모으지 않고 목록만 낸다 (종료 코드 3). `--stack --range` 로 스택 일부만 본다. PR 인자의 `#12` 는 `12` 로 본다. 스킬은 `$ARGUMENTS` 를 명령에 그대로 붙이지 않고 대상 · 옵션 · 추가 지시로 나눠 따옴표로 감싸 부른다 (전에는 `#12` 가 셸 주석이 되어 조용히 지금 브랜치의 PR 을 봤다).
- **0.11.2**: handoff 가 만든 윈도우에 옵션 `@worktree` 를 붙이지 않는다. 0.11.1 부터 읽는 곳이 없다 (tmux-dev 도 같이 뗐다).
- **0.11.1**: handoff 가 tmux 에서 그 워크트리의 윈도우를 옵션 `@worktree` 가 아니라 패널의 경로로 찾는다 (위 "tmux"). 표지 없이 연 창도 찾고, 패널이 옮겨 가 낡은 표지는 따라가지 않는다.
- **0.11.0**: 워크트리를 찾고 만드는 일을 `bin/branch-worktree` 로 떼었다. `worktree-handoff` 는 세션 띄우기만 하고 `pr-review-fetch` 도 같은 판정을 쓴다. `worktree-handoff path` 는 `branch-worktree ensure` 가 대신하고, `pr-review-fetch` 의 `local` 에서 `uncommitted_changes` 는 `worktree_dirty` 로 합쳤다. `test/run` 으로 스크립트를 확인한다 (위 "구성").
- **0.10.0**: handoff 가 Cursor CLI 세션도 열게 했다. Claude 와 Cursor 어느 쪽에서 부르든 돌고, 어느 도구로 열지는 확인 단계에서 고른다 (위 "세션을 여는 도구"). 세 스킬 모두 Cursor 에서도 스크립트를 찾도록 `bin/` 경로로 부른다 (위 "Cursor 에서 쓰기").
- **0.9.0**: pr-review-handle 이 지적마다 따로 수정안을 내는 대신 원인을 따진 수정 계획(공통 원인은 근거가 있을 때만 묶음)을 내고, 그 계획을 구현하고 답글·해결까지 하는 `pr-review-apply` 와 `bin/pr-review-reply` 를 더했다 (위 "pr-review-apply").
- **0.8.0**: `handoff-fresh`·`handoff-move` 를 `handoff` 하나로 합치고 모델도 부를 수 있게 했다 (위 "스킬이 하는 일"). 그 전까지는 세 스킬 모두 `/jw:…` 로만 불렀고, 합치면서 `disable-model-invocation` 을 뺐다.
- **0.7.0**: 끝남·허락 대기 때 벨을 울리던 `hooks/tmux-bell` 을 뺐다. 그 일은 별도 플러그인 [`agent-state`](../agent-state/README.md)가 맡는다(상태 배지 + 데스크톱 알림. 벨을 원하면 그 플러그인의 `notify_via = bell`).
