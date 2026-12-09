# chatlog: 에이전트 대화 기록을 모아 두고 찾는 도구

Claude Code 와 Cursor 의 대화 기록을 SQLite 파일 하나에 한 가지 꼴로 복사해 두고, 찾고, 에이전트 CLI 처럼 그려 보는
명령 하나 (macOS 기준, Linux 에서도 돈다). 명령은 `home/dot_jongwan/bin/executable_chatlog` → `~/.jongwan/bin/chatlog`.

2026-12-08 에 설계하고 구현했다. 이 문서가 설계의 명세다. 사용법의 원본은 man 페이지다
(`home/dot_jongwan/share/man/man1/chatlog.1`, 한국어판 `…/ko.UTF-8/man1/chatlog.1`). 테스트는 `test/chatlog/run`.

## 왜 만드나

- Claude Code 는 `cleanupPeriodDays` (기본 30일) 가 지난 세션 파일을 지운다. 지난 대화를 다시 보려면 따로 남겨야 한다.
- Cursor 는 대화를 SQLite 의 key/value 표에 JSON 으로 둔다. 파일을 열어 읽을 수는 있지만 찾기도 읽기도 어렵다.
- 두 에이전트를 오가며 일하면 "그 얘기를 어디서 했더라" 를 한 곳에서 찾고 싶다. 머신을 바꿔도 가져가고 싶다.

## 정한 것

| 결정 | 근거 |
|---|---|
| 기록을 복사·정규화해 DB 에 넣는 것, 에이전트 종류와 프로젝트 경로를 레코드에 적는 것 | 사용자 요구 |
| DB 위치와 소스 위치를 옵션으로 (`--db`, `--claude`, `--cursor`) | 사용자 요구 |
| DB 파일을 다른 컴퓨터로 옮길 수 있게 | 사용자 요구. 저널 모드 DELETE 로 써서 `-wal` 이 남지 않는다. 파일 하나만 복사하면 된다 |
| DB 를 지정해 검색·조회, 대화를 골라 CLI 처럼 그려 보기 | 사용자 요구 (`search`, `ls`, `show`) |
| import 없이 원본 파일에서 바로 검색·렌더 (`--direct`, `--claude`, `--cursor`) | 사용자 요구. 아래 "원본을 바로 읽기" |
| macOS 기준 | 사용자 결정. Cursor 의 기본 위치만 OS 마다 다르다 |
| 이름은 `chatlog`, 하위 명령 `import · ls · search · show · info` | 구현하며 정함 |
| 파이썬 표준 라이브러리만 (macOS `/usr/bin/python3` 3.9 에서 돈다) | 구현하며 정함. JSON 과 SQLite 를 다루는 일이라 셸보다 낫고, 설치할 것이 없다 |
| 기본 DB 는 `$CHATLOG_DB`, 없으면 `~/.local/share/chatlog/chatlog.db` | 구현하며 정함 |
| 원본 레코드도 메시지마다 `raw` 에 남긴다 (`--no-raw` 로 끈다) | 구현하며 정함. 정규화에서 버린 필드가 필요해지면 원본 파일이 지워진 뒤에도 DB 에서 다시 꺼낸다 |
| 전문 검색은 FTS5 `trigram` 토크나이저 | 구현하며 정함. 한국어는 낱말에 조사가 붙어 공백 단위 토큰으로는 잘 맞지 않는다. 세 글자보다 짧은 낱말은 LIKE 로 찾는다. trigram 이 없는 SQLite(3.34 전)는 unicode61, FTS5 가 없으면 LIKE 만 |
| 같은 세션을 다시 가져오면 통째로 바꾼다. 바뀌었는지는 Claude 는 파일 크기·mtime, Cursor 는 `lastUpdatedAt`·말풍선 수로 본다 | 구현하며 정함. 세션 안에서 메시지 단위로 맞추는 것보다 단순하고, 세션 하나는 크지 않다 |
| 소스가 지워져도 DB 의 세션은 지우지 않는다 | 구현하며 정함. 지워지기 전에 남겨 두는 것이 목적이다 |
| Claude 가지는 DB 에 모두 두고, 렌더할 때 버려진 가지를 숨긴다 (`show --branches` 로 보인다) | 사용자 결정 (2026-12-09). 아래 "원본이 바뀔 때" |
| 덮어쓰기로 사라질 내용은 옛 버전으로 보관한다 (이어 붙기만 했으면 보관하지 않는다) | 사용자 승인 (2026-12-09) |
| 원본이 사라진 세션은 표시만 하고 (`[gone]`, `--gone`), 지우는 것은 `rm` 으로 손으로 | 사용자 승인 (2026-12-09) |
| 백업 명령 `backup` 과 `import --backup` (기본은 끔) | 사용자 결정 (2026-12-09). 아래 "백업" |
| JSON 출력은 없다. 스크립트용은 `--porcelain` (탭 구분) 과 DB 를 `sqlite3` 로 직접 묻는 것 | 저장소의 다른 도구(wtr, git-shelf, decaffeinate)와 같게 |

"구현하며 정함" 은 사용자가 따로 답하지 않은 항목이다. 바꾸려면 여기를 고친다.

## 원본을 바로 읽기 (DB 없이)

2026-12-08 에 더했다 (사용자 요구: 원본 파일 위치를 정해 import 없이 바로 검색·렌더. 기본 기능은 그대로).

- `ls · search · show · info` 에 `--direct` (기본 위치), `--claude <디렉터리>` · `--cursor <디렉터리>` (준 것만. `--direct` 를 겸한다).
  `import` 의 같은 옵션과 같은 것을 받는다. `--db` 와는 함께 줄 수 없다 (둘 중 무엇을 읽는지 헷갈리지 않게).
- 구현은 원본을 실행마다 메모리 DB(`:memory:`)에 `import` 와 같은 코드로 읽어 넣고, 그 뒤로는 DB 를 읽을 때와 같은 코드로
  조회하고 그린다. 정규화·렌더가 한 벌이라 두 모드의 결과가 같다. 디스크에는 아무것도 남지 않는다.
- 실행마다 다시 읽는 비용을 줄이는 것:
  - 메모리 DB 에는 전문 검색 색인을 만들지 않고 LIKE 로 찾는다 (색인을 만드는 비용이 한 번 찾는 비용보다 크다). `--fts` 일 때만 만든다.
  - `search` 는 낱말을 모두 담지 않은 Claude Code 파일을 파싱하기 전에 건너뛴다 (파일 글자를 소문자로 바꿔 부분 문자열 확인).
    JSON 에서 이스케이프되는 글자(`"` `\` 제어 문자)가 든 낱말은 원본과 모양이 달라 거르는 데 쓰지 않는다.
  - `show <세션 id 앞부분>` 은 그 이름의 Claude Code 파일 하나만 읽는다. Cursor 는 DB 하나에 모여 있어 늘 다 읽는다.
  - fzf 고르기의 미리 보기는 번호 대신 세션 id 를 넘겨, 미리 볼 때마다 파일 하나만 읽게 한다.
- 세션 번호는 읽는 순서(Claude 파일 이름순, 그다음 Cursor)에서 나온다. 원본이 그대로면 실행마다 같지만, 세션이 생기거나
  지워지면 바뀐다. 오래 쓸 이름은 세션 id 앞부분이다.
- 원본 모드는 에이전트가 지운 세션을 볼 수 없다. 남겨 두려면 `import` 를 쓴다.

## 원본이 바뀔 때

2026-12-09 에 더했다. `import` 는 세션마다 서명(`source_sig`: Claude 는 파일 크기·mtime, Cursor 는 `lastUpdatedAt`·말풍선 수)을
견주어 다를 때만 다시 읽고, 다시 읽은 세션은 메시지를 통째로 바꾼다 (세션 번호는 그대로).

| 원본에서 | DB 에서 |
|---|---|
| 대화가 이어졌다 | 통째로 바꾼다. 앞의 메시지가 그대로라 보관하지 않는다 |
| 새 대화 | 더한다 (메시지가 없으면 건너뛴다) |
| 대화가 고쳐졌다 (Cursor 의 메시지 수정·체크포인트 되돌리기) | 적어 둔 메시지가 새 메시지의 앞부분이 아니면 먼저 `session_versions` · `archived_messages` 로 옮기고 바꾼다 |
| 되감기 (Claude) | 원본 파일에 가지가 덧붙는다. 이어 붙은 것이라 보관 없이 바꾸고, 가지는 렌더할 때 가린다 |
| 대화가 지워졌다 | 그대로 둔다. `source_missing_at` 에 사라진 때를 적는다. 원본이 돌아오면 지운다 |

- 앞부분 비교는 메시지의 (역할, 종류, 도구 이름, 글) 로 한다. 파서가 바뀌어 같은 원본에서 글이 달리 나오면 (`--force`)
  버전이 하나 생긴다.
- 옛 버전은 검색 색인에 넣지 않는다 (`show --versions`, `show --version N` 으로만 본다).
- 사라짐 표시는 이번에 import 하는 소스의 범위(`source_path` 가 그 디렉터리 아래이거나 그 Cursor DB)에 든 세션에만 한다.
  소스 디렉터리가 없거나 Cursor DB 를 열지 못했으면 아무것도 표시하지 않는다 (외장 디스크를 빼 둔 것을 지운 것으로 보지 않게).
- 감지하지 못하는 것: Cursor 에서 말풍선 수와 `lastUpdatedAt` 이 그대로인 채 내용만 바뀐 것. `import --force` 로 다시 읽는다.
- `rm` 은 세션과 그 메시지·옛 버전을 지운다. 파일 크기는 `VACUUM` 해야 준다.

### Claude 가지

Claude Code 의 대화는 줄의 순서가 아니라 `uuid` → `parentUuid` 트리다. 되감기(Esc Esc 로 앞 프롬프트로 돌아가 다시 묻기)는
옛 가지를 지우지 않고 같은 부모 아래 새 프롬프트를 덧붙인다. import 는 메시지마다 `uuid` 와 "메시지를 낸 가장 가까운 조상"
(`parent_uuid`) 을 적는다. 그 사이의 attachment · system 줄은 건너뛰고, 압축 경계는 `logicalParentUuid` 로 잇는다.

렌더할 때(`branch_view`): 한 부모 아래 **사용자 프롬프트**가 둘 이상이면 되감기로 본다. 마지막 메시지로 이어지는 프롬프트를
남기고 나머지 프롬프트와 그 자손을 버려진 가지로 숨긴다. 병렬 도구 호출도 트리를 가른다 (도구 결과의 부모가 자기 호출 줄이다.
실제 기록에서 확인했다) — 그 자식은 프롬프트가 아니라서 가지로 보지 않는다. `uuid` 가 없거나 트리가 끊겼으면 가리지 않는다.
되감기의 실제 기록 모양은 확인하지 못했고 테스트는 이 이해대로 만든 것이다.

## DB

```
meta(key, value)                      schema_version, tokenizer, created_at
sessions(id, agent, session_key, host, project_path, title, started_at, ended_at,
         git_branch, model, message_count, source_path, source_sig, imported_at, source_missing_at)
         UNIQUE(agent, session_key)
messages(id, session_id, seq, ts, role, kind, tool_name, text, is_error, sidechain, raw, uuid, parent_uuid)
messages_fts(text)                    FTS5, content=messages. 트리거가 messages 와 맞춘다
session_versions(id, session_id, archived_at, source_sig, title, started_at, ended_at, message_count)
archived_messages(id, version_id, <messages 와 같은 칸>)
```

- `agent`: `claude` | `cursor`. `session_key`: Claude 는 세션 UUID(파일 이름), Cursor 는 composerId (옛 채팅은 `chat:<tabId>`).
- `role`: `user` | `assistant` | `tool`. `kind`: `text` | `thinking` | `tool_use` | `tool_result` | `meta`.
  `tool_use` 의 `text` 는 도구 입력의 JSON 이다.
- 시각은 모두 UTC ISO 8601 (`…Z`). 표시할 때 현지 시간으로 바꾼다.
- `host`: import 한 머신의 짧은 호스트 이름 (`--host` 로 바꾼다). 여러 머신의 기록을 한 DB 에 모을 때 가린다.
- 세션 키가 에이전트 안에서 고유하므로, 다른 머신에서 가져온 세션이 겹치지 않는다.
- 스키마를 바꾸면 `SCHEMA_VERSION` 을 올리고 옛 DB 를 옮기는 코드를 `DB._upgrade` 에 더한다. 옛 DB 는 어느 명령으로 열든
  그 자리에서 올린다. 더 새 스키마의 DB 는 열지 않는다.
- v1 → v2 (2026-12-09): 위 칸과 표를 더하고, Claude 세션의 `source_sig` 를 지운다. 다음 import 가 원본이 남은 세션을 다시 읽어
  `uuid` 를 채운다 (보관 버전은 생기지 않는다). 원본이 없는 세션은 `uuid` 없이 남아 가지를 가리지 않는다.

## 소스 읽기

### Claude Code

`~/.claude/projects/<cwd 의 / 를 - 로 바꾼 이름>/<세션 UUID>.jsonl`. 한 줄이 레코드 하나다.

- `type` 이 `user` · `assistant` 인 줄의 `message.content` (문자열이나 블록 배열) 가 대화다.
  블록 `text` · `thinking` · `tool_use` · `tool_result` 를 메시지 하나씩으로 편다.
- `isMeta` 인 사용자 줄은 `meta` (끼워 넣은 안내, 슬래시 명령 출력). `isSidechain` 인 줄은 `sidechain=1`.
- 제목은 `custom-title` > `ai-title` > `summary` > 첫 사용자 메시지 순.
- 프로젝트는 첫 `cwd`, 브랜치는 마지막 `gitBranch`, 모델은 첫 어시스턴트 메시지의 `model`.
- 같은 메시지 id 의 같은 블록을 거듭 쓴 줄은 한 번만 넣는다.
- `<세션>/subagents/*.jsonl` (서브에이전트 기록) 은 읽지 않는다. 필요해지면 부모 세션의 `sidechain` 메시지로 넣는다.

### Cursor

macOS `~/Library/Application Support/Cursor/User/` (다른 OS `~/.config/Cursor/User/`). 공식 형식이 아니라 Cursor 판에 따라
바뀔 수 있다. 모르는 필드는 건너뛰고 원본은 `raw` 에 남긴다.

- `globalStorage/state.vscdb` 의 `cursorDiskKV` 표
  - `composerData:<composerId>`: 대화 하나. `name`(제목), `createdAt` · `lastUpdatedAt` (밀리초),
    `fullConversationHeadersOnly` (말풍선 id 와 순서). 옛 판은 말풍선을 `conversation` 에 바로 넣었다.
  - `bubbleId:<composerId>:<bubbleId>`: 말풍선 하나. `type` 1 사용자 · 2 어시스턴트, `text` (비면 `richText` 의 Lexical JSON),
    `thinking.text`, `toolFormerData` (`name`, `rawArgs`, `result`, `status`).
- `workspaceStorage/<해시>/`: `workspace.json` 의 `folder` (file URI) 가 프로젝트 경로, 그 `state.vscdb` 의 `ItemTable`
  `composer.composerData` 의 `allComposers[].composerId` 가 그 프로젝트의 대화다. 더 옛 판의 채팅
  (`workbench.panel.aichat.view.aichat.chatdata`) 도 여기서 읽는다.
- Cursor 가 켜져 있으면 DB 가 잠겨 있거나 `-wal` 에 쓰는 중일 수 있다. 그래서 읽기 전에 SQLite 백업 API 로 임시 파일에 복사한다
  (요구의 "복사해서" 가 이것이다. 원본 파일은 건드리지 않는다).
- Cursor CLI (`cursor-agent`, `~/.cursor/chats/`) 는 아직 읽지 않는다.

## 그리기 (`show`)

Claude Code 터미널을 본떴다.

```
── 2026-11-01 19:00 ────────────────────
> rsync 옵션을 알려줘

⏺ Bash(man rsync | head)
  ⎿  line1
     …
     … +4 lines

⏺ `rsync -a` 는 아카이브 모드다.
```

- 사용자 메시지 앞에 시각 줄을 둔다 (분이 바뀔 때만).
- 도구 호출은 `이름(요약)`. 요약은 입력에서 `command`, `file_path`, `target_file`, `pattern`, `url` … 가운데 처음 있는 값.
- 도구 출력은 앞 여섯 줄과 남은 줄 수 (`--full` 이면 모두). 오류는 빨강.
- 생각·meta·sidechain 은 기본으로 숨긴다 (`--thinking`, `--meta`, `--sidechain`).
- 터미널이면 페이저(`$CHATLOG_PAGER`, `$PAGER`, `less -FRX`) 로 낸다. 세션을 주지 않으면 fzf 로 고르고 미리 보기에 같은 그림을 쓴다.

## 정기 실행

도구는 스스로 돌지 않는다. 지워지기 전에 남기려면 하루 한 번쯤 `chatlog import -q --backup` 을 돌린다. 지금은 dotfiles 가 launchd
작업을 깔지 않는다 (필요해지면 `packages.yaml` 의 기능으로 더한다). 손으로 두려면 `crontab -e` 에
`17 * * * * ~/.jongwan/bin/chatlog import -q` 같은 줄을 넣는다.

## 백업

2026-12-09 에 더했다. 원본이 지워진 뒤에는 DB 가 유일한 사본이고, 덮어쓰기는 옛 버전 보관이 막지만 파일을 잃는 것은 막지 못한다.

- `chatlog backup [--to <디렉터리>] [--keep <n>]`: `VACUUM INTO` 로 `<디렉터리>/<DB 이름>-YYYYMMDD-HHMMSS.db` 를 만들고
  `PRAGMA quick_check` 로 점검한다 (실패하면 지우고 종료 코드 1). 기본 디렉터리는 DB 옆 `backups/`.
  - `VACUUM INTO` 는 읽기 트랜잭션 하나로 복사해서 import 가 쓰는 중이어도 깨지지 않은 사본이 나온다. `cp` 는 그렇지 않다.
    지운 세션의 빈 자리도 빠져 사본이 작다.
  - DB 는 읽기 전용으로 열고 `DB` 클래스를 거치지 않는다. 옛 스키마의 DB 를 백업해도 올리지 않는다.
- `--keep <n>` (기본 10, 0 이면 모두): 그 디렉터리에서 `<DB 이름>-<시각>[-n].db` 꼴만 이름순으로 보고 최근 n 개를 남긴다.
  다른 DB 의 백업이나 다른 파일은 건드리지 않으므로 여러 DB 가 한 디렉터리를 같이 써도 된다.
- `import --backup`: DB 가 있으면 열기 전에 백업한다. 여는 것만으로 옛 스키마를 올리므로, 올리기 전 모양이 백업에 남는다.
  기본으로 켜지 않은 것은 import 마다 DB 크기만큼의 사본이 생기기 때문이다 (정기 실행이라면 `--keep` 과 함께 쓴다).
- 동기화 폴더(Dropbox, iCloud Drive)에는 DB 를 직접 두지 말고 `--to` 로 백업을 둔다. 동기화 도구가 쓰는 중인 파일을 보지 않는다.
- 되살리는 명령은 없다: 백업을 `--db` 로 바로 읽거나, 아무것도 DB 를 쓰지 않을 때 DB 자리에 복사한다.

## 다른 컴퓨터로 옮기기

- DB 파일 하나를 복사한다 (`chatlog import` 가 돌고 있지 않을 때). 옮긴 곳에서 `chatlog --db <파일> ...` 이나 `CHATLOG_DB`.
- 옮긴 DB 에 그 머신의 기록을 이어서 넣어도 된다. 세션 키가 겹치지 않고, `host` 로 어느 머신의 것인지 가린다.
- 두 DB 를 합치는 명령은 없다. 한 DB 를 정해 두고 머신마다 그 파일에 import 하거나 (동기화 폴더에 둘 때는 두 머신이 동시에
  쓰지 않게), 다른 머신의 소스 디렉터리를 `--claude` · `--cursor` 로 준다.
