# agent-state: 에이전트 진행 상태를 보이게 하기

Claude Code 를 여러 tmux 윈도우·패널에 띄워 두면 어느 것이 끝났고 어느 것이 나를 기다리는지 돌아다니며 봐야 한다.
agent-state 는 에이전트의 상태를 **훅이 한 번 알리고**, 그것을 **tmux 가 들고 보여 주게** 하는 구조다.

- 만드는 쪽: Claude Code 플러그인 [`claude-plugins/agent-state`](../claude-plugins/agent-state/README.md) (훅 + `bin/agent-state`).
  Cursor CLI 도 이 플러그인을 가져와 같은 훅을 돌린다 (아래 "Cursor CLI 훅 대응", 2026-11-24)
- 받는 쪽: tmux 어댑터 `home/dot_config/tmux/plugins/agent-state` (탭·패널 테두리 표시, 키, 목록과 설치 점검), 터미널 알림.
  상태를 묻고 다루는 일은 tmux 패널 옵션을 읽는다 (2026-12-07 에 정한 방향, 아래 "묻고 다루기")

2026-11-19 에 정한 설계다. 근거가 된 실측은 Claude Code 2.1.327, tmux 3.8 기준 (Ghostty 1.4.0 은 문서만 확인).

## 정한 것과 기본값

| 질문 | 기본값 | 바꾸는 곳 |
|---|---|---|
| 다른 데서 그 패널로 들어오면 `done` 표시를 지울까 | 지운다 (tmux `pane-focus-in`) | `@agent-state-clear-on-focus off` |
| 알림을 언제 보낼까 | 대기·끝남·오류 모두 (`all`) | 플러그인 옵션 `notify_on` (`attention` = 대기·오류만, `off`) |
| 알림을 무엇으로 보낼까 | OSC 9 데스크톱 알림 | 플러그인 옵션 `notify_via` (`osc777`, `bell`) |
| 이름, jw 와 분리 | `agent-state`, 별도 플러그인 | — |

예전 jw 플러그인의 `tmux-bell` 훅(끝나면 벨)은 이것으로 대체한다. 벨은 다시 "일반 프로그램의 벨"(tmux `!` 와 노란 탭)로만 쓰이고,
에이전트 상태는 따로 생긴 아이콘으로 보인다. 예전처럼 벨을 원하면 `notify_via = bell`.

## 원칙

1. **훅은 상태를 알리고, 표현은 받는 쪽이 정한다.** 훅이 하는 일은 이벤트를 공통 상태로 번역 → 기록 → 알림 보내기뿐이다.
   탭 색이나 아이콘은 tmux 설정이 정한다. 그래서 보여 주는 도구가 바뀌어도 훅은 그대로다.
2. **어느 단위도 다른 단위 없이 조용히 동작한다.** 플러그인만 있으면 기록만 쌓이고, tmux 어댑터만 있으면 아무것도 그리지 않는다.
3. **상태가 바뀌는 순간에만 일한다.** 상주 프로세스·주기 작업(폴링, `#()`)이 없어서 에이전트를 몇 개 켜든 늘어나는 상시 비용이 없다.
   도구 호출마다 불리는 훅은 `PostToolUse` 하나이고 상태가 그대로면 셸 내장 명령만으로 끝낸다(실측 평균 7.4 ms, 바뀔 때 32 ms).
   빈틈 없이 맞추는 것보다 이쪽을 앞에 둔다(개인용 도구라서 — 2026-11-19 사용자 결정).
4. **실패는 조용히.** 훅은 늘 exit 0. 에이전트를 붙잡거나 오류를 띄우지 않는다.

```
 [만드는 쪽]                 [쓰는 곳]                          [받는 쪽]
 Claude Code 훅 ──┐               ┌─ ① 레코드 파일 ─────────── 훅 자신 (앞 상태를 기억하는 자리)
 (다른 에이전트) ─┼→ agent-state ─┼─ ② tmux 패널 옵션 ──────┐
 스크립트(emit) ──┘   (번역)      └─ ③ 자기 tty 로 OSC 9;4 ──┴─ tmux: 탭 배지·상태바·패널 테두리·모아 보기·목록, resurrect
                                       + OSC 9 알림              (③ 은 #{pane_pb_state} 로)
```

**묻고 다루는 쪽의 계약은 ② 하나다** (2026-12-07). "지금 어떤 상태인가, 봤다, 바뀌면 알려 달라" 에 답하려면 상태를 들고 살아 있는
곳이 있어야 하고, 여기서는 그것이 tmux 서버다: 패널 옵션은 패널과 함께 사라지고, 들어오면 지우는 훅(`pane-focus-in`)이 있고,
필요하면 `wait-for` 로 깨울 수 있다. 파일로 같은 일을 하려면 주인이 죽은 레코드의 청소, 다시 읽기(폴링), "봤다" 표지의 청소가
따라온다. ① 은 남지만 계약이 아니다: 도구 호출마다 도는 훅이 tmux 를 띄우지 않고(한 번에 약 7 ms) 앞 상태를 읽는 자리이고,
tmux 밖 세션의 알림이 상태가 바뀐 것을 아는 자리다. 다른 터미널 멀티플렉서를 쓰면 그 도구의 에이전트 상태 관리를 쓴다.

②는 훅이 자기 패널(`$TMUX_PANE`)을 알 때만 쓸 수 있다. ③은 패널을 몰라도 된다: 세션의 화면 출력에 섞여 흐르므로, tmux 패널에서 직접 띄운
세션이면 그 패널로, **백그라운드 세션(`claude --bg`)이면 데몬이 지금 붙어 있는 패널로** 간다. tmux 어댑터는 ②가 있으면 ②를, 없으면 ③을 읽는다.

## 계약 (v1)

### 상태 어휘

| 상태 | 뜻 | 사람이 할 일 |
|---|---|---|
| `idle` | 세션은 살아 있고 할 일 없음 | 없음 |
| `running` | 작업 중 | 없음 |
| `waiting` | 사람을 기다림. `reason`: `permission` / `question` / `plan` / `input` | **지금 필요** |
| `done` | 응답을 끝냄 (아직 안 봤을 수 있음) | 확인 |
| `error` | API 오류로 멈춤. `reason`: 오류 종류 | 확인 |
| 레코드 없음 | 에이전트 없음, 또는 정보 없음 | — |

### 레코드 파일

훅이 스스로 읽는 자리다 (앞 상태와 견줘 바뀐 것만 쓴다). 다른 도구가 읽는 계약이 아니며, `agent-state list` 로 들여다볼 수 있다.
tmux 밖에서 띄운 세션과 패널이 없는 백그라운드 세션은 여기에만 있다.

경로: `agent-state dir` 이 알려 준다.

- `$AGENT_STATE_DIR` 가 있으면 그것.
- Linux: `$XDG_RUNTIME_DIR/agent-state` (메모리 tmpfs, 로그아웃하면 사라짐).
- macOS: `getconf DARWIN_USER_TEMP_DIR` 아래 `agent-state` (`/var/folders/…/T/agent-state`). `$TMPDIR` 대신 시스템에 직접 묻는 이유는
  프로세스(샌드박스 등)마다 `$TMPDIR` 가 다를 수 있어서다.

`XDG_STATE_HOME` 이 아닌 이유: 재부팅 뒤에 남아야 하는 상태(히스토리·로그)의 자리이고, 에이전트의 지금 상태는 프로세스가 살아 있을 때만
의미가 있다. 쓰기 양은 상태가 바뀔 때 한 번(턴당 2~4번)이라 SSD 수명과 무관하다.

macOS 는 dirhelper 가 매일 03:35 에 3일 넘은 임시 파일을 지운다(`/System/Library/LaunchDaemons/com.apple.bsd.dirhelper.plist`).
그래서 쓰는 쪽은 매번 디렉터리를 만들고, 읽는 쪽은 "레코드 없음 = 정보 없음" 으로 다룬다. tmux 표시는 파일이 아니라 패널 옵션을 읽으므로
영향이 없고, 다음 이벤트에서 파일이 다시 생긴다.

파일 이름 `<agent>-<session>.json`, 내용은 JSON 한 줄. 임시 파일에 쓰고 `mv` 로 바꿔치기한다. 첫 필드는 늘 `state`.

```json
{"v":1,"state":"waiting","reason":"permission","agent":"claude","session":"7dbc…","pid":69058,
 "tmux_pane":"%12","tty":"/dev/ttys012","cwd":"/…/dotfiles","since":1763520000,"transcript":"/…/7dbc….jsonl"}
```

`tty` 는 ③을 낼 터미널이다. tmux 패널이면 그 패널 tty, 아니면 claude 프로세스의 tty 를 세션마다 **한 번만** `ps` 로 찾아 여기 둔다
(`none` = 찾아봤는데 없음). 그 뒤로는 상태가 바뀔 때 `printf` 한 번이다.

`pid` 가 죽어 있으면 낡은 레코드다. `agent-state gc`(세션이 시작할 때도 돈다)가 지운다.

### tmux 패널 옵션

tmux 안이면 **그 에이전트가 떠 있는 패널**의 사용자 옵션에 쓴다. 표시(어댑터), 목록(`agent-state.tmux ls`), 저장과 복원(resurrect)이
모두 이것만 읽는다. 옵션은 뒤에만 는다.

| 옵션 | 값 |
|---|---|
| `@agent_state` | 상태 어휘 |
| `@agent_reason` | 이유 (없으면 빈 값) |
| `@agent_name` | `claude` 등 |
| `@agent_pid` | 패널의 **주인** 프로세스 |
| `@agent_since` | 상태가 바뀐 시각 (epoch 초) |
| `@agent_session` | 에이전트의 대화 ID (tmux 세션이 아니다. Claude 의 `session_id`, Cursor 의 `conversation_id`). 0.4.0 부터. resurrect 가 이어 갈 대화를 여기서 읽는다 |

"봤다" 는 패널에만 있다: `prefix M-A` 와 `pane-focus-in` 은 `@agent_state` 를 `idle` 로 바꿀 뿐 레코드는 그대로 둔다. 그래서
`agent-state list`(레코드)와 tmux 가 다를 수 있고, 맞는 쪽은 tmux 다.

**0.3.0 까지의 훅으로 떠 있는 세션.** 떠 있는 세션은 시작할 때의 플러그인 사본을 계속 부른다고 보고 만들었다 (재 보지는 않았다:
세션의 PATH 에 판 번호가 든 캐시 경로 `…/agent-state/0.3.0/bin` 이 들어 있고 캐시에 옛 판 디렉토리가 남아 있는 것에서 미룬 것이다).
그러면 플러그인을 올려도 다시 띄우기 전까지 `@agent_session` 을 쓰지 않는다. 그래서 `gc` 가 주인이 살아 있는 패널의 `@agent_session` 을
그 패널·그 주인의 레코드와 맞춘다 (비었거나 다르면 쓴다. 상태는 건드리지 않는다). `gc` 는 tmux 안에서 **새 사본으로** 돌아야 한다:

- 올린 뒤 tmux 안에서 에이전트 세션을 하나 새로 띄운다 (`SessionStart` 가 `gc` 를 돈다). 또는
- 설치된 새 사본을 경로로 부른다: `~/.claude/plugins/cache/<마켓>/agent-state/<판>/bin/agent-state gc` (tmux 안에서.
  `agent-state.tmux status` 의 `session-id` 경고가 이 경로를 찍어 준다).

떠 있는 세션 안에서 `agent-state gc` 라고만 치면 그 세션 PATH 의 옛 사본이 돌아 채워지지 않는다. 옛 사본의 세션에서 `/clear` 를 하면
다음 `gc` 까지 예전 대화 ID 가 남고, 옛 사본의 세션이 끝나면 `@agent_session` 만 남는데 다음 `gc` 가 지운다 (그 사이에도 주인 pid 가
없어 저장본에는 들어가지 않는다). 격리한 서버에서 main 의 0.3.0 스크립트를 훅으로 돌려 이 셋을 확인했다 (2026-12-07).

**패널 주인.** 패널 안 Claude 가 Bash 로 띄운 `claude -p` 도 같은 `$TMUX_PANE` 을 물려받는다(실측: 중첩 세션이 같은 패널에서
`SessionStart`…`SessionEnd` 를 낸다). 그래서 패널 옵션과 알림은 `@agent_pid` 가 비었거나, 자기 자신이거나, 죽은 프로세스일 때만 쓴다.
주인은 session id 가 아니라 **claude 프로세스 pid** 다. `/clear` 는 session id 를 바꾸지만 pid 는 그대로이기 때문이다.
훅의 부모 프로세스가 claude 자신이라 `$PPID` 로 얻는다(실측).

### 터미널 진행 표시 (OSC 9;4)

상태를 터미널 표준 진행 표시 이스케이프(ConEmu OSC 9;4)에 실어 자기 tty 에 쓴다. tmux 3.8 은 이것을 패널마다 `#{pane_pb_state}` 로 기억한다.

| 상태 | 이스케이프 | `pane_pb_state` |
|---|---|---|
| running | `ESC ] 9;4;3 BEL` | indeterminate |
| waiting | `ESC ] 9;4;4 BEL` | paused |
| error | `ESC ] 9;4;2 BEL` | error |
| done | `ESC ] 9;4;1;100 BEL` | normal |
| idle, 끝 | `ESC ] 9;4;0 BEL` | hidden |

- 이유(`reason`)는 실리지 않는다. 모아 보기의 이유 칸은 ②가 있는 패널에만 나온다.
- tmux 밖에서 Claude Code 가 스스로 진행 표시를 하는 터미널(Ghostty·iTerm2, `TERM_PROGRAM` 으로 안다)에서는 쓰지 않는다. Claude 의
  `terminalProgressBarEnabled` 와 겹친다. tmux 안과 백그라운드 세션에서는 Claude 가 진행 표시를 내지 않았다(실측).
- 훅 출력의 `terminalSequence`(Claude Code 가 대신 내 주는 공식 길)를 먼저 시험했지만 2.1.328 은 OSC 9;4 를 걸러 내고 벨만 내보냈다
  (직접 띄운 세션·백그라운드 세션 모두). 그래서 tty 에 직접 쓴다.
- 다른 프로그램이 낸 OSC 9;4 도 tmux 에서는 에이전트로 보인다. 원치 않으면 `@agent-state-progress off`(②만 읽는다).

## Claude Code 훅 대응

| 훅 | 상태 | 실측으로 확인한 것 |
|---|---|---|
| `SessionStart` (startup·resume·clear) | `idle` + 낡은 레코드 정리 | `/clear` 는 `SessionEnd(clear)` 다음 새 session id 로 온다 |
| `SessionStart` (compact) | 그대로 | `/compact`·자동 압축 때 온다. 작업 도중일 수 있어 초기화하면 안 된다 |
| `UserPromptSubmit` | `running` | |
| `PostToolUse`, `PostToolUseFailure` | `running` | 허락·질문에 답한 뒤 다시 작업 중으로 돌아오는 길. `PreToolUse` 는 걸지 않는다: running 은 `UserPromptSubmit` 이 이미 켰고, 걸면 도구 호출마다 훅이 둘이 된다 |
| `PermissionRequest` | `waiting` (`tool_name` 이 AskUserQuestion → `question`, ExitPlanMode → `plan`, 그 밖 → `permission`) | 창이 뜨는 즉시 온다. 질문 도구도 이 훅으로 온다. auto 모드에서 자동 승인되면 오지 않는다. 승인·거절에는 훅이 없다(아래 공백) |
| `Notification` permission_prompt | `waiting` (이미 waiting 이면 그대로) | 창이 뜨고 약 6초 뒤. 예비로만 쓴다 |
| `Notification` elicitation_dialog·elicitation_url_dialog·agent_needs_input | `waiting` (`input`) | |
| `Stop` | `done` | |
| `StopFailure` | `error` (`reason` = 오류 종류) | |
| `SessionEnd` | 레코드·패널 표시 제거 (clear 면 패널은 다음 SessionStart 가 덮음) | |
| `SubagentStop` | 쓰지 않는다 | `Stop` 뒤에 따로 온다 |

**알려진 공백.** 사람이 허락 창에 답하는 순간에는 훅이 없다. 그래서 세 경우에 표시가 실제보다 늦거나 남는다.

| 경우 | 오는 훅 | 표시 |
|---|---|---|
| 허락 창에서 **승인** | 없음. 승인한 도구가 **끝나야** `PostToolUse` | 그 도구가 도는 동안 `waiting` 이 남는다 (`ping -c 12` 승인 → 16초 동안 waiting, 실측) |
| 허락 창에서 Esc 로 **거절** | 없음 | `waiting` 이 다음 프롬프트까지 남는다 |
| 작업 도중 **중단** (이 설정에서는 Option+q) | 없음 | `running` 이 다음 프롬프트까지 남는다 |

거절·중단 뒤에는 `Stop` 도 `PostToolUseFailure` 도, 2분 넘게 기다려도 `idle_prompt` 도 오지 않았다. 터미널 제목도 바뀌지 않는다.
대화 기록 파일에는 `[Request interrupted by user…]` 가 남지만 내부 형식이라 기대지 않는다. 셋 다 사람이 그 패널에서 직접 하는 일이므로
다음 이벤트(도구 끝, 다음 프롬프트)에서 바로잡히고, tmux 에는 지금 패널의 표시를 지우는 키를 둔다. 승인 직후를 메우는 방법(그 패널에서
나갈 때 `waiting` 을 지우기 등)은 진짜 대기를 놓칠 수 있어 넣지 않았다.

**백그라운드 세션의 공백.** ③은 상태가 바뀌는 순간 그때 붙어 있던 패널에만 간다(실측, `claude attach` 로 붙여 시험).

| 경우 | 표시 |
|---|---|
| 붙어 있는 동안 상태가 바뀜 | 바로 반영 (running → paused → running → normal 확인) |
| 이미 대기·끝남인 세션에 **나중에 붙음** (agent view 에서 들어감) | 다시 오지 않아 다음 상태 변화까지 표시 없음 |
| ← 로 agent view 에 나가거나 다른 세션으로 옮김 | 앞 세션의 표시가 패널에 남음 → `prefix M-A` 로 지운다 |

메우는 방법으로 "세션마다 몇 초마다 다시 보내는 상주 프로세스" 를 검토했지만 에이전트 수만큼 상시 비용이 늘어 넣지 않았다(원칙 3).
패널 쪽에서 지금 어느 세션을 보는지 알아낼 단서도 없다: 붙기 클라이언트는 데몬에만 연결되고(소켓 상대가 데몬), agent view 에서는 프로세스가
`claude agents` 하나로 세션을 갈아 끼우며, `claude agents --json`·데몬의 attach-journal 에도 붙은 클라이언트가 없다(2.1.328 실측).
알림도 같다: 백그라운드 세션은 붙은 쪽이 tmux 인지 모르므로 맨 OSC 와 패스스루로 감싼 것을 둘 다 내지만, 붙은 패널이 없으면 받을 곳이 없다.

**패널과 파일이 어긋날 때.** tmux 쪽의 "봤다" 처리(focus-in 으로 `done` → `idle`, 지우기 키)는 패널만 바꾸고 레코드 파일은 그대로 둔다
(②가 있는 패널은 `@agent_state` 를 idle 로, ③만 있는 패널은 그 패널 tty 에 `9;4;0` 을 써서 진행 표시를 지운다 — `bin/agent-state-ack`).
"봤는지" 는 보는 도구마다 다른 일이라서다. 그래서 `agent-state list` 는 tmux 와 다를 수 있다. 훅은 `UserPromptSubmit` 에서는 같은 상태여도
늘 다시 써서, 손으로 지운 패널도 다음 턴에 바로잡는다.

## Cursor CLI 훅 대응

Cursor CLI(`agent`)는 `~/.claude/plugins/installed_plugins.json` 에 설치된 Claude 플러그인을 가져오고, 그 `hooks/hooks.json` 의 이벤트를
자기 이벤트로 바꿔 **같은 명령 줄**을 부른다. 그래서 따로 설치하는 것 없이 한 플러그인이 두 에이전트를 맡는다.
2026-11-24 에 Cursor CLI 2026.11.22 로 확인했다 (기록용 훅을 격리 tmux 의 `agent` 에 올려 실측, `agent --plugin-dir` 로 고친 플러그인을 올려 끝까지 확인).

| hooks.json 의 이벤트 | Cursor 가 부르는 때 | 상태 |
|---|---|---|
| `SessionStart` | `sessionStart` | `idle` + 낡은 레코드 정리 |
| `UserPromptSubmit` | `beforeSubmitPrompt` | `running` |
| `PostToolUse` | `postToolUse` | `running` (레코드가 있는 세션만) |
| `Stop` | `stop` | `status` 가 `completed` → `done`, `aborted` → `idle`, `error` → `error` |
| `SessionEnd` | `sessionEnd` | 레코드·패널 표시 제거 |
| `PermissionRequest`, `Notification` | 부르지 않는다 (Cursor 에 없는 이벤트) | — |
| `PostToolUseFailure`, `StopFailure` | 부르지 않는다 (Cursor 가 모르는 이름이라 건너뛴다) | — |

Claude 와 달라서 스크립트가 따로 다루는 것:

- **누가 불렀나.** 명령 줄이 같으므로 입력으로 가린다: Cursor 의 입력에만 `cursor_version` 이 있다.
- **이벤트 이름.** 입력의 `hook_event_name` 은 Cursor 이름(`beforeSubmitPrompt`)이다. 그래서 hooks.json 이 명령 끝에 자기 이벤트 이름을
  붙여 넘긴다(`hook claude Stop`). 스크립트는 Cursor 의 이름을 몰라도 된다.
- **필드 순서.** Cursor 는 공통 필드(`session_id` 등)를 `tool_input` 같은 이벤트별 필드 **뒤**에 붙인다. `jget` 은 맨 처음 나온 키를
  고르므로 세션은 늘 첫 필드인 `conversation_id`(= `session_id`)로 읽고, 작업 폴더와 대화 기록은 환경 변수
  (`CURSOR_PROJECT_DIR`, `CURSOR_TRANSCRIPT_PATH`)로 얻는다. 입력의 최상위 `cwd` 는 빈 문자열이다.
- **패널 주인.** Cursor 는 훅을 셸(`/bin/zsh -c …`)을 거쳐 띄운다. `$PPID` 는 훅과 함께 사라지는 그 셸이고 그 부모가 `agent` 다.
  부모가 셸이면 한 단계 위를 주인으로 삼는다. `ps` 는 세션마다 한 번(`sessionStart`)이고 그 뒤로는 레코드의 `pid` 를 쓴다.
- **중단.** 사람이 턴을 중단하면 `stop` 이 `aborted` 와 `error` 로 거의 동시에 **두 번** 온다(순서는 그때그때 다르다).
  `error` 쪽은 0.5초 기다렸다가 그 사이 `idle` 이 됐으면 넘어간다. 고치기 전에는 중단할 때마다 "Stopped" 알림이 나갔다.
  Claude 에는 중단을 알리는 훅이 없지만(위 공백) Cursor 는 이것으로 `running` 이 남지 않는다.
- **서브에이전트.** Task 로 띄운 서브에이전트의 도구 호출은 자기 `conversation_id` 로 `postToolUse` 만 온다(시작·끝 훅은 없다).
  받으면 지울 길 없는 `running` 레코드가 남으므로, 레코드가 없는 세션의 `PostToolUse` 는 넘어간다.
- **새 채팅.** `/clear`(새 채팅)에는 훅이 없다. 다음 프롬프트가 새 `conversation_id` 로 올 뿐이고, 끝날 때의 `sessionEnd` 는 지금 채팅이
  아니라 **처음** 채팅의 id 로 온다. `agent` 프로세스 하나가 보는 채팅은 하나이므로 프롬프트·시작·끝에서 같은 주인(pid)의 다른
  `cursor-*` 레코드를 지운다. 패널 표시는 주인 pid 로 묶여 있어 채팅이 바뀌어도 이어진다.
- **훅은 입력 칸을 막지 않는다.** `stop` 훅을 6초 걸리게 해도 중단 뒤 입력 칸은 0.15초 만에 돌아왔다(위 0.5초 대기가 보이지 않는다).
- **알림.** Cursor 는 스스로 터미널 알림을 보낸다: 승인 대기 `OSC 777 ; notify ; Cursor ; Approve command: …`, 끝남 `… ; Cursor is waiting for you`
  (tmux 안에서는 패스스루로 감싼다). 겹치지 않게 Cursor 세션에서는 `error` 만 알린다.
- **옵션.** Claude 의 플러그인 옵션(`CLAUDE_PLUGIN_OPTION_*`)은 Cursor 에 없다. `AGENT_STATE_NOTIFY_ON`·`AGENT_STATE_NOTIFY_VIA` 환경 변수를
  `agent` 를 띄우는 셸에 두면 훅까지 간다(`agent` 의 환경을 물려받는다).

**Cursor 에서의 공백.**

| 경우 | 표시 |
|---|---|
| 승인 창이 떠 있는 동안 | `running` 그대로. Cursor 에는 승인 대기를 알리는 훅이 없다(`preToolUse`·`beforeShellExecution` 은 자동 승인되는 명령에도 와서 가릴 수 없다). Cursor 자신의 알림에 기댄다 |
| 진짜 오류로 멈춤 (`stop` 의 `status: error` 만 옴) | `error` 로 가도록 했지만 재현해 보지는 못했다 |
| tmux 밖 | 확인하지 않았다. Claude 와 같은 규칙(Ghostty·iTerm2 에서는 진행 표시를 내지 않음)을 그대로 쓴다 |
| Cursor 데스크톱 앱 | tmux 패널도 자기 tty 도 없어 레코드 파일만 남는다 (확인하지 않았다) |

## 알림

`waiting`·`done`·`error` 로 **바뀔 때만** 보낸다(같은 상태가 다시 와도 한 번). 주인이 아닌 중첩 세션은 보내지 않는다.

| `notify_via` | 바이트 | 받는 터미널 |
|---|---|---|
| `osc9` (기본) | `ESC ] 9 ; Claude · dotfiles: Needs permission: Bash BEL` | iTerm2, Ghostty, WezTerm, Windows Terminal |
| `osc777` | `ESC ] 777 ; notify ; Claude · dotfiles ; Finished BEL` | Ghostty, urxvt, foot |
| `bell` | `BEL` | 모든 터미널. tmux 는 `!` 플래그 |

터미널 이스케이프라서 터미널 종류도, ssh 너머인지도 가리지 않는다. 쓰는 곳은 ③과 같은 tty(레코드의 `tty`)다.
훅의 stdout 은 Claude Code 가 가져가서 화면에 닿지 않는다.

tmux 는 패널이 낸 맨 OSC 9·777 을 바깥으로 넘기지 않고 버린다(실측). 그래서 tmux 패널에서는 OSC 를 DCS 패스스루(`ESC P tmux; … ESC \`,
안쪽 ESC 는 두 번)로 감싼다. 백그라운드 세션은 맨 것과 감싼 것을 둘 다 낸다(tmux 에 붙었으면 감싼 것이, tmux 밖 터미널에 붙었으면 맨 것이 간다). tmux 의 `allow-passthrough` 에 따라 (격리 서버 실측):

| allow-passthrough | 보이는 패널 | 안 보이는 패널 |
|---|---|---|
| `off` (기본) | 버림 | 버림 |
| `on` | 전달 | **버림** |
| `all` | 전달 | 전달 |

뒤쪽 윈도우의 에이전트가 알리게 하려면 `all` 이어야 한다. `all` 은 패널 안 프로그램이 보이지 않을 때도 바깥 터미널에 이스케이프를 보낼 수
있게 넓히는 설정이다(이 머신의 패널은 내가 띄운 프로그램뿐이라 받아들인다).

Ghostty 쪽(실제 알림 배너가 뜨는지, 창에 포커스가 있을 때도 뜨는지)은 이 저장소에서 자동으로 확인하지 못했다. 손으로 확인하는 법:
tmux 안 아무 패널에서 `printf '\ePtmux;\e\e]9;agent-state test\a\e\\'`.

## tmux 표시

### 배지

패널의 상태는 어댑터가 만드는 식 `@agent_st` 다: 패널 옵션 `@agent_state` 가 있으면 그것, 없으면 `#{pane_pb_state}` 를 상태로 바꾼 것
(indeterminate → running, paused → waiting, error → error, normal → done). 아래 모든 표시와 키가 이 식을 쓴다.

패널 옵션은 패널마다 있으므로 **탭(윈도우 포맷)에서는 `#{P:…}` 로 그 윈도우의 모든 패널을 훑는다.** 그냥 `#{@agent_state}` 를 쓰면
활성 패널 값만 읽혀 다른 패널의 Claude 를 놓친다(실측). 패널을 닫거나 다른 윈도우로 빼도(`break-pane`) 옵션이 패널을 따라가므로
따로 맞출 것이 없다. `#{P:a,b}` 의 쉼표는 "활성 패널용 포맷" 구분자라 구분자로는 공백을 쓴다.

- 탭: 가장 급한 상태 하나. 우선순위 `waiting` > `error` > `done` > `running`. 대기가 둘 이상이면 개수를 붙인다(`◆2`).
  보고 있는 윈도우의 탭에도 나온다(tmux 의 벨 `!` 는 보고 있는 윈도우에는 붙지 않는다 — `bell-action any` 로도. 실측).
- 탭 바탕: 대기·오류가 있는 **비활성** 탭은 바탕 전체를 노랑·빨강으로 칠한다(벨 탭과 같은 강도). 보고 있는 탭은 "여기" 를 보여 주는
  원래 색 그대로 두고 아이콘만 색으로. 칠한 탭에서는 아이콘·플래그에 색을 입히지 않는다(바탕과 같은 색이라 묻혀서).
  어댑터는 주의 단계만 낸다(`@agent_tab_alert`: 대기 = `attn`, 오류 = `err`). 칠하는 것은 tmux.conf 의 기본 층(`window-status-style`)이고
  색은 팔레트의 `@c_attn`·`@c_err` 다. `@agent-state-tab-paint off` 로 끈다.
- 상태바 요약(`status-right`, 시각 앞): **모든 세션**을 통틀어 상태별 개수 `◆2 ✘1 ✔1 ⋯3`(0 인 것은 뺀다). `#{S:#{W:#{P:…}}}` 로 훑는다.
  탭에는 지금 세션의 윈도우만 보이므로, 다른 세션(다른 프로젝트)의 에이전트가 기다리는 것은 여기서 보인다.
- 패널 테두리(`pane-border-format`): 그 패널의 상태. 윈도우 안에서 어느 패널인지 보인다.

다시 그리기: 뒤쪽 윈도우의 패널 옵션만 바뀌어도 tmux 는 상태줄을 곧바로 다시 그린다(220칸 클라이언트로 실측, 0.6초 안에 노란 바탕 출력).
시험할 때 주의: `script` 로 붙인 클라이언트는 기본 80칸이라 긴 status-right 가 탭 목록을 밀어내 탭 글자가 안 보인다 — `stty cols 220` 으로 넓힌다.

| 상태 | 아이콘 (기본) | 색 (기본) |
|---|---|---|
| running | `⋯` | 파랑 `#3b9eff` |
| waiting | `◆` | 호박색 노랑 `#ffc400` (탭 바탕으로도 칠한다) |
| done | `✔` | 초록 `#22e06b` |
| error | `✘` | 빨강 `#ff3d5a` (탭 바탕으로도 칠한다) |

기본 색은 어두운 상태바에서 튀도록 채도를 높였다. 처음엔 테마(Catppuccin Mocha)의 파스텔 색을 썼는데 눈에 덜 띄었다(2026-11-20).
값은 tmux.conf 팔레트의 신호색(`@c_run` `@c_attn` `@c_ok` `@c_err`)에 있고, 어댑터는 그 참조를 조각에 넣는다. 그래서 팔레트를 바꾸면
아이콘 색도 따라간다. 팔레트가 없는 설정에서는 위 표의 값을 직접 쓴다.
running 도 처음엔 색이 없었다. 빈 값으로 설정하면 그 상태는 색을 바꾸지 않는다.

아이콘·색은 `@agent-state-icon-<상태>`, `@agent-state-color-<상태>` 로 바꾼다. 탭 바탕을 칠하는 색은 기본 층의 팔레트가 정하므로
아이콘 색만 바꿔도 바탕은 따라오지 않는다.

### 기본 층과 확장 슬롯

tmux.conf 의 상태바·탭·패널 테두리(4~6번 섹션)는 이 어댑터를 모르는 "기본 층" 이고, 어댑터는 그 위에 덧붙는 "확장" 이다
(2026-11-22. 그 전에는 기본 층의 포맷 다섯 곳이 `#{E:@agent_badge}` 처럼 어댑터의 조각을 이름으로 불렀고, 끄는 방법이 없었다).
기본 층은 확장이 채울 자리(슬롯)를 비워 두고 포맷에서 펼친다. 계약의 원본은 tmux.conf 4번 섹션의 "확장 슬롯" 이다.

| 슬롯 | 어댑터가 넣는 것 | 내용 |
|---|---|---|
| `@slot_tab` | `#{E:@agent_badge}` | 탭 이름 뒤의 상태 아이콘 |
| `@slot_tab_alert` | `#{E:@agent_tab_alert}` | 탭의 주의 단계 `attn` / `err` / 빈 값. 칠하는 것은 기본 층 |
| `@slot_right` | `#{E:@agent_summary}` | 상태바 오른쪽의 전체 요약 |
| `@slot_pane` | `#{E:@agent_pane_badge}` | 패널 테두리 제목 앞의 상태 아이콘 |

- 슬롯에는 조각의 **참조**만 넣고 내용은 어댑터의 옵션(`@agent_*`)에 둔다. 끌 때는 옵션만 비우면 되고, 남은 참조는 빈 값으로 펼쳐진다.
- tmux.conf 는 읽힐 때마다 슬롯을 비우고 어댑터는 그 뒤(7번 섹션, `tmux.local.conf` 다음)에 읽힌다. 어댑터는 이미 들어 있는 참조를
  다시 넣지 않는다. 그래서 `prefix R` 을 여러 번 눌러도, 스크립트만 다시 돌려도 쌓이지 않는다.
- 기본 층이 어댑터에 알려 주는 것은 둘이다: 팔레트(`@c_*`)와 `@tab_filled`(그 탭의 바탕이 밝은 색으로 칠해졌는가. 벨 탭, 주의가 올라온
  비활성 탭). 어댑터는 칠해진 탭에서는 아이콘에 색을 입히지 않는다. 둘 다 없는 설정에서는 자기 색을 쓰고 늘 색을 입힌다.
- `tmux.local.conf` 보다 뒤에 읽히므로, 거기 적은 `@agent-state-*` 가 처음 읽을 때부터 먹는다.

끄기: `~/.config/tmux/plugins/agent-state/agent-state.tmux off`. 조각을 비우고 키(`prefix a`·`M-a`·`M-A`)와 `pane-focus-in[43]` 훅을 푼다.
스위치 `@agent-state-enable` 을 적어 두므로 `prefix R` 뒤에도 꺼진 채로 남는다(서버를 새로 띄우면 다시 켜진다). 켜기는 `… on`.
한 머신에서 늘 끄려면 `tmux.local.conf` 에 `set -g @agent-state-enable off`.

격리 서버(`tmux -L`, 임시 HOME 에 푼 실제 tmux.conf)에서 확인한 것 (2026-11-22, tmux 3.8, 가짜 `@agent_state` 를 넣은 같은 장면):

- 슬롯으로 옮기기 전과 뒤의 화면이 색까지 같다 (일곱 장면).
- 끈 화면 = `run-shell` 줄을 뺀 설정으로 띄운 화면. 키 3 → 0, 훅 1 → 0.
- 끄고 설정을 두 번 다시 읽어도 꺼져 있다. 켠 채로 두 번 다시 읽고 스크립트를 한 번 더 돌려도 슬롯에 참조가 하나씩만 있다.
- `tmux.local.conf` 의 `@agent-state-enable off`, 아이콘·키 옵션이 처음 읽을 때부터 먹는다.

### 모아 보기 (`prefix a`)

tmux 기본 `choose-tree` 를 floating pane 에 띄운다(tmux man 의 `new-pane -E; choose-tree -hk` 꼴, 크기·스타일은 `@float-*` 를 따른다).

- `-f`: 에이전트가 있는 패널만. 상태(`#{E:@agent_st}`, `idle` 포함)가 있거나, 상태는 없어도 전면 명령(`#{pane_current_command}`)이
  `@agent-state-agent-cmds` 정규식에 맞는 패널이다(기본: 버전 숫자 꼴인 Claude Code, `claude` `codex` `cursor-agent` `gemini` `opencode` `aider`).
  그런 패널이 없는 윈도우·세션은 트리에서 빠진다. 목적은 상태와 상관없이 에이전트 패널이 어디 있는지 한눈에 보는 것.
- `-F`: 패널 줄 = `◆ waiting (permission)  /경로`, 윈도우·세션 줄 = 이름. 아이콘과 상태 글자는 상태바와 같은 색(`@agent-state-color-*`)에 굵게다.
- 모아 보기에만 있는 두 줄 (탭·상태바·테두리에는 내지 않는다. 새로 기록하는 값도 없다 — 그릴 때 포맷으로만 가린다):

  | 표시 | 뜻 | 색 |
  |---|---|---|
  | `○ idle` | 레코드(②)가 `idle` — 세션은 있고 할 일 없음. `done` 을 들어와서 지운 패널도 여기 | `@c_sub` |
  | `◌ unknown` | 상태는 없는데 에이전트 명령이 떠 있다 — 플러그인 없는 세션, 첫 훅 전, ③만 있던 패널을 지운 뒤 | `@c_dim` |

  아이콘 `@agent-state-icon-{idle,unknown}`, 색 `@agent-state-color-{idle,unknown}`. 비어 있는 원(○)과 점선 원(◌)으로
  "알지만 한가함" 과 "모름" 을 가르고, 흐린 색이라 주의가 필요한 줄보다 눈에 덜 띈다.
  한계: Cursor CLI 는 명령이 `node` 라 포맷만으로는 못 잡는다(플러그인이 있으면 SessionStart 에서 `idle` 이 되므로 보통은 문제없다).
  `choose-tree` 도 줄을 `format_draw()` 로 그려서 `#[fg=…]` 가 먹는다(tmux `mode-tree.c`). 커서가 있는 줄은 선택 색이 이겨 색이 빠진다.
- 한 번만 뜬다: modal floating pane(`new-pane -O`, 창마다 하나)으로 띄우고, 활성 패널이 modal 이면(`if -F '#{pane_modal_flag}'`) 아무것도 안 한다.
  `prefix s`·`w` 는 지금 패널에 모드를 열어 tmux 가 같은 모드를 다시 열지 않지만(`window_pane_set_mode`), 이건 누를 때마다 새 패널을
  만들어서 처음 판(non-modal)은 목록 안에서 `prefix a` 를 다시 누르면 패널이 쌓였다(2026-11-20). modal 이어도 같은 윈도우의 다른 패널로 간다(시험).
- 아래쪽 미리보기, 숫자키 바로 고르기, Enter 로 이동(다른 세션이어도), `C-s` 찾기, `q` 닫기. 고르면 floating pane 은 닫힌다(`-k`).
- 한계: 정렬은 tmux 가 번호·이름·활동 시각만 지원해 "대기 먼저" 는 안 된다. 그건 `prefix M-a`(바로 가기) 몫이다.

키 `prefix C-a` 는 쓰지 않는다. 이미 "C-a 글자를 패널로 보내기"(`send-prefix -2`)다.

### 끄기와 키

- `done` 은 다른 데서 그 패널로 **들어올 때** 지운다(`pane-focus-in` 훅, `idle` 로). 이미 보고 있는 패널에서 끝났으면 다음 프롬프트까지 남는다.
  "봤다" 가 아니라 "들어왔다/답했다" 기준이다. 다른 앱에서 터미널 창으로 돌아올 때도 tmux 가 focus-in 을 받으므로(`focus-events on`)
  그때도 지워질 것으로 보지만 실제로는 확인하지 않았다.
- `waiting` 은 들어와도 지우지 않는다. 다음 훅(`PostToolUse`·`UserPromptSubmit`)이 와야 바뀐다. 승인한 도구가 오래 돌면 그동안 남는다(위 공백).
- `prefix a`: 모아 보기 (위).
- `prefix M-a`: 나를 기다리는 다음 패널로 바로 간다(waiting → error → done 순, 오래된 것부터, 지금 패널 제외). 세션이 달라도 간다.
  대기가 둘 이상이면 대기끼리 오가고, 대기를 다 풀어야 끝남·오류로 간다(가장 급한 것부터라서).
- `prefix M-A`: 지금 패널의 표시를 지운다(②는 `idle` 로, ③은 진행 표시를 hidden 으로). 위 "알려진 공백"·백그라운드 세션의 남은 표시용.
- 키는 `@agent-state-tree-key`, `@agent-state-jump-key`, `@agent-state-clear-key` 로 바꾸고, 빈 값이면 묶지 않는다.
  (2026-11-19 첫 판은 `prefix a` = 바로 가기, `prefix M-a` = 지우기였다. 모아 보기를 넣으며 한 칸씩 밀었다.)

## 설치와 제거

| 단위 | 설치 | 제거 |
|---|---|---|
| Claude 플러그인 | `claude plugin marketplace update justwonder` → `claude plugin install agent-state@justwonder` | `claude plugin uninstall agent-state@justwonder` |
| tmux 어댑터 | chezmoi 가 배포. tmux.conf 7번 섹션의 `run-shell …/agent-state.tmux` 한 줄 | 지금 서버에서: `agent-state.tmux off`. 아예 빼려면 그 한 줄을 지운다 (다른 곳은 고칠 것이 없다) |

tmux 어댑터는 모든 머신에 둔다. 플러그인이 없는 머신에서는 패널 옵션이 비어 아무것도 그리지 않으므로 머신별 기능 스위치를 두지 않는다
(설정은 모든 머신에 같게, 갈리는 것은 깔았을 때 무언가 일어나는 것뿐 — [`docs/machines.md`](machines.md)). Claude 의 `settings.json` 은 chezmoi 가 관리하지 않으므로 플러그인 설치는 머신마다 한 번 손으로 한다.

## 다른 에이전트 붙이기

Cursor CLI 는 위처럼 Claude 플러그인을 가져오므로 따로 붙일 것이 없다. 그런 길이 없는 에이전트는:

`agent-state emit <상태> --agent <이름> [--session S] [--reason R] [--pid P]` 가 일반 입구다. 예: Codex 의 `notify` 설정(턴이 끝날 때
프로그램을 부른다)에 `agent-state emit done --agent codex` 를 건다. 상태 어휘와 패널 옵션이 같으면 tmux 표시는 그대로 동작한다.

에이전트마다 다른 사실(실행 파일 이름, tmux 에 보이는 명령 이름, 대화를 이어 가는 명령)은 한 곳에 모으지 않고 쓰는 도구가 각자
들고 있다 (2026-12-07: 두 줄짜리 사실을 나누려고 도구 사이에 의존을 만들지 않는다). 에이전트를 더할 때 볼 곳:

| 곳 | 들고 있는 것 |
|---|---|
| `claude-plugins/agent-state/bin/agent-state` | 훅 입력의 번역 (`hook_claude` · `hook_cursor`), 알림에 쓰는 이름 |
| tmux 어댑터의 `@agent-state-agent-cmds` | 상태가 없어도 에이전트로 볼 패널 명령 (모아 보기의 "정보 없음", `status` 의 `no-hook`) |
| `tmux.conf` 의 `@pane_cmd` · `S-Enter` | 탭에 보일 명령 이름, 줄바꿈 키를 넘길 패널 |
| `plugins/resurrect/bin/resurrect` (tmux) | 대화를 이어 가는 명령 (`claude --resume <id>`, `agent --resume="<id>"`) |
| `claude-plugins/jw/bin/worktree-handoff` | 새 세션을 띄우는 명령과 옵션 |

## 검증 방법

- 이벤트 순서: 기록만 하는 훅 플러그인을 `claude --plugin-dir` 로 올려 격리 tmux 서버(`tmux -L <이름> -f /dev/null`)의 패널에서
  진짜 Claude 를 띄우고 `send-keys` 로 조작했다. 중단 키는 사용자 설정이 Option+q 라 `M-q`, vim 입력 모드에서는 Esc 가 모드 전환에 먹힌다.
- 번역: `claude-plugins/agent-state/test/run` 이 가짜 훅 입력(Claude, 그리고 Cursor 에서 기록한 입력)을 넣고 레코드를 확인한다.
- tmux 쪽: `test/agent-state/run` 이 격리 서버에서 훅이 쓴 패널 옵션, `gc` 의 대화 ID 맞추기, resurrect 의 `agent` 줄, 어댑터의
  `ls` · `status` · 진입 스크립트를 확인한다 (`AS_TEST_SH=/bin/dash` 로 다른 셸에서도).
- Cursor: 기록용 훅을 임시 작업 폴더의 `.cursor/hooks.json`·`.claude/settings.json` 에 걸고, 고친 플러그인은 `agent --plugin-dir <경로>` 로 올린다.
  `AGENT_STATE_DIR` 를 임시 디렉터리로 주면 실제 레코드와 섞이지 않는다. 터미널로 나간 이스케이프는 `tmux pipe-pane` 으로 받아 본다.
  `/quit` 은 입력 칸이 비어 있고 메뉴에 `/quit  Exit` 가 뜬 것을 확인한 뒤 Enter (아니면 프롬프트로 나간다).
- 단위: 같은 격리 서버에서 가짜 훅 입력을 `bin/agent-state hook claude` 에 넣고 패널 옵션·파일·클라이언트 출력을 본다.
  클라이언트는 `script -q -F <로그> tmux attach` 로 붙인다(`-F` 가 없으면 출력이 늦게 써져 패스스루가 안 온 것처럼 보인다).

## 묻고 다루기 (2026-12-07)

tmux 확장을 영역별 명령으로 정리하는 일의 넷째 묶음이다 (첫째는 워크트리 도구 `wtr`, [`wtr.md`](wtr.md)). 상태를 **만드는** 쪽은
이미 명령 하나(`agent-state hook` · `emit`)였고, 비어 있던 것은 **묻고 다루는** 쪽이다.

### 방향: tmux 가 상태를 든다

처음 안은 플러그인의 `agent-state` 에 레코드를 읽는 명령(`ls` · `get` · `wait` · `ack` · `next`)을 더하는 것이었다. 그 길은 서버 없이
서버가 하는 일을 흉내 내야 했다: 기다리려면 레코드를 다시 읽어야 하고(폴링), "봤다" 를 여러 도구가 같이 보려면 표지 파일과 그 청소가
필요하고, 주인이 죽은 레코드도 누군가 지워야 한다. herdr 0.9.5 와 Rex 1.0.1 은 상태를 쥔 자기 서버가 있어 이 셋이 저절로 풀린다
(둘의 명령은 `--help` 와 herdr 의 스킬 글로 읽었다).

여기서는 tmux 서버가 그 자리다. 지금의 표시·바로 가기·지우기가 이미 패널 옵션만 읽고 있었고, 레코드를 읽던 곳은 `list`, 훅 자신,
resurrect 뿐이었다. 그래서 (사용자 결정):

- 묻고 다루는 쪽은 tmux 패널 옵션만 읽는다. 레코드는 훅의 메모로 내려간다 (위 "원칙" 의 그림).
- 폴링은 어디에도 두지 않는다. 기다리기(`wait`)는 만들지 않았다. 필요해지면 훅이 이미 하는 `tmux set` 호출에 `wait-for -S` 를 묶는다
  (아래 "후속 후보").
- "봤다" 는 지금처럼 패널에만 둔다.
- 다른 멀티플렉서(Rex 등)에 맞춘 출력은 넣지 않는다. 그 도구를 쓰면 그 도구의 상태 관리를 쓴다.
- 에이전트마다 다른 사실은 도구가 각자 들고 있다 (위 "다른 에이전트 붙이기").

### 명령

| 하는 일 | 명령 | 어디 |
|---|---|---|
| 상태를 쓴다 | `agent-state hook claude <이벤트>` · `agent-state emit <상태> …` | 플러그인 |
| 낡은 것을 치운다 | `agent-state gc` (세션이 시작할 때도 돈다) | 플러그인 |
| 레코드를 들여다본다 | `agent-state list [--json]` · `agent-state dir` | 플러그인 |
| 목록 | `agent-state.tmux ls [--state <상태>]… [--porcelain]` · `prefix : agent-ls` | 어댑터 |
| 설치 점검 | `agent-state.tmux status` · `prefix : agent-status` | 어댑터 |
| 모아 보기 · 다음 것으로 · 봤다 | `prefix a` · `prefix M-a` · `prefix M-A` (들어오면 저절로) | 어댑터 |
| 켜고 끄기 | `agent-state.tmux on` · `off` | 어댑터 |

어댑터의 명령은 설치된 자리의 경로로 부른다 (`~/.config/tmux/plugins/agent-state/agent-state.tmux ls`). tmux 안에서는 별칭이 있다.
플러그인의 `agent-state` 는 Claude 세션 안에서만 PATH 에 있고, 셸에 따로 걸지 않는다 (훅이 부르는 것이 전부이므로).

**`ls`.** 패널 옵션을 tmux 에 한 번 묻는다. 읽기만 하고, 주인 프로세스가 죽은 패널은 건너뛴다. 순서는 `prefix M-a` 와 같다
(waiting → error → done → running → idle, 같은 상태끼리는 오래된 것부터).

```
STATE    AGENT    REASON      AGE   PANE               PATH
waiting  claude   permission  6m    dotfiles:2.0       ~/dev/jwlee/dotfiles
done     cursor   -           2h    api:1.1            ~/dev/api
running  claude   -           30s   dotfiles:0.0       ~/dev/jwlee/dotfiles/.claude/worktrees/x
```

`--porcelain` 은 탭으로 나눈 열 칸이고 빈 칸은 `-` 다. 칸은 뒤에만 는다: 패널 ID · 상태 · 이유 · 에이전트 · 상태가 바뀐 시각 ·
주인 pid · 대화 ID · 자리(세션:창.패널) · 패널의 지금 경로 · 출처. 출처는 `hook`(훅이 쓴 패널 옵션)이거나 `progress`(진행 표시에서
읽은 것: 백그라운드 세션이 붙어 있는 패널. 어댑터가 켜져 있을 때만 나오고, 상태만 있다. 에이전트가 아닌 프로그램의 진행 표시일 수도 있다).
`--json` 은 두지 않았다 (읽을 곳이 생기면 그때 모양을 정한다).

**`status`.** 훅 → 패널 옵션 → 어댑터 → 터미널로 이어지는 고리를 한 화면에 낸다. 줄마다 `ok` · `missing`(끊겼다) · `warn`(일부가
빠진다) · `info`(참고, 판정할 수 없음)가 붙고, `missing` · `warn` 이 하나라도 있으면 종료 코드 1 이다.

| 묶음 | 보는 것 |
|---|---|
| Claude Code plugin | 설치 기록에 있는가와 판, 훅 파일, 설치된 훅이 `@agent_session` 을 쓰는가, 설정에서 켜져 있는가 |
| Cursor CLI | `agent` 가 있는가 (참고) |
| tmux | 서버, 어댑터가 읽혔는가, 슬롯 등록, `allow-passthrough`, `#{pane_pb_state}` 가 있는가 |
| panes | 상태별 개수. 대화 ID 가 없는 패널(옛 사본의 훅) · 주인이 죽었는데 남은 표시 · 에이전트 명령이 떠 있는데 상태가 없는 패널(훅이 오지 않는다) |

Claude 의 설치 기록(`~/.claude/plugins/installed_plugins.json`)은 문서로 약속된 형식이 아니라서, 읽지 못하면 `missing` 이 아니라
`info` 로 낸다. 실제 훅이 최근에 왔는지는 보지 않는다 (한동안 쓰지 않은 머신에서 거짓 경고가 된다).

### 쓰는 쪽에서 바뀐 것 (플러그인 0.4.0)

- 훅이 패널에 `@agent_session` 을 쓴다. `gc` 가 옛 사본으로 떠 있는 세션의 것을 레코드에서 맞춘다 (위 "tmux 패널 옵션").
- resurrect(`plugins/resurrect/bin/resurrect`. 그때는 `scripts/resurrect`)는 레코드 파일과 그 자리를 정하는 규칙을 읽지 않고 패널 옵션만 읽는다 ([`resurrect-restore.md`](resurrect-restore.md)).
  macOS 가 사흘 지난 레코드 파일을 지워도 저장본에서 빠지지 않게 됐다.

**적용 순서.** 플러그인을 먼저 올리고(0.4.0), tmux 안에서 에이전트 세션을 하나 새로 띄운 뒤에(그때 `gc` 가 돈다. 위 "tmux 패널 옵션"
의 끝) dotfiles 를 적용한다 (`chezmoi apply`). 거꾸로 하면 `@agent_session` 이 채워지기 전의 저장본에 `agent` 줄이 빠진다 (그 저장본으로 복원하면 에이전트가
이어지지 않는다). `agent-state.tmux status` 의 `session-id` 줄이 지금 어느 쪽인지 보여 준다.

### 빠른 길

도구 호출마다 뜨는 훅의 비용은 그대로다: running 인 레코드에 `PostToolUse` 200번 평균이 고치기 전 7.8~7.9 ms, 뒤 7.9 ms 다
(이 머신에서 번갈아 세 번. `env` 와 `printf` 를 띄우는 시간 포함). 상태가 바뀔 때의 `tmux set` 은 옵션 하나가 늘었지만 같은 호출 한 번이다.

## 후속 후보

- tmux 가 받은 OSC 9;4 를 바깥 Ghostty 로도 넘기기(`terminal-features` 의 `progressbar`) — Ghostty 탭에도 진행 표시가 생긴다. 시험 안 함.
- tmux-dev S·W 피커에 세션·윈도우별 상태 열.
- 기다리기 (`wait`): 스크립트나 에이전트가 다른 에이전트의 상태를 기다리는 명령. 쓸 곳이 생기면 `tmux wait-for` 로 만든다 (폴링 없이).
  격리한 tmux 3.8 에서 본 것 (2026-12-07): 훅의 `tmux set …` 에 `\; wait-for -S <채널>` 을 묶어도 걸리는 시간이 같다 (7.5 ms 대 7.2 ms),
  신호 한 번에 기다리는 쪽이 모두 깬다, 기다리는 쪽이 없을 때 보낸 신호는 남아서 다음 `wait-for` 가 바로 돌아온다 (그래서 깬 뒤
  패널 옵션을 다시 보고 아니면 다시 기다려야 한다).
- 중단(공백)을 대화 기록으로 감지하는 감시자 — 내부 형식에 기대므로 보류.
