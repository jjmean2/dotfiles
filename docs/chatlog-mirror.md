# chatlog-mirror: 에이전트 대화 기록 원본을 폴더 하나에 복제하는 도구

Claude Code, Cursor (앱), Cursor CLI 가 대화를 두는 파일을 클라우드 드라이브(iCloud Drive, OneDrive, Dropbox) 같은 폴더에 같은 모양으로
복제하는 명령 하나 (macOS 기준, Linux 에서도 돈다). 명령은 `home/dot_jongwan/bin/executable_chatlog-mirror` →
`~/.jongwan/bin/chatlog-mirror`. 사용법의 원본은 man 페이지 (`home/dot_jongwan/share/man/man1/chatlog-mirror.1`, 한국어판
`…/ko.UTF-8/man1/chatlog-mirror.1`), 테스트는 `test/chatlog-mirror/run`. 쓰는 예는
[chatlog-how-to.md](chatlog-how-to.md) 의 "여러 맥의 기록을 한 곳에서 보기".

2026-12-09 에 만들고 같은 날 Cursor CLI 를 더했다. 복제본을 읽는 쪽은 `chatlog` (`docs/chatlog.md`) 의 `--claude` · `--cursor` ·
`--cursor-cli` 이지만, 이 도구는 chatlog 에
기대지 않는다. 복제본은 원본과 같은 모양이라 원본을 읽는 무엇이든 읽는다.

## 왜 만드나

- Claude Code 는 `cleanupPeriodDays` (기본 30일) 가 지난 세션을 지운다. 원본 꼴 그대로 다른 곳에 남겨 두고 싶다.
- `chatlog import` 의 보관소는 정규화한 DB 하나다. 원본 파일 자체를 (다른 맥에서도 읽을 수 있게) 동기화 폴더에 두려면 따로 복사해야 한다.
- 손으로 `rsync` 하면 두 가지가 어렵다: Cursor 가 켜져 있을 때 SQLite 파일(+ `-wal`)을 깨지지 않게 복사하는 것, 그리고 필요 없는
  큰 파일(확장 데이터, 이미지, 캐시)을 빼는 것.

## 정한 것

| 결정 | 근거 |
|---|---|
| 원본(기본 위치든 다른 곳이든)은 읽기만 한다 | 사용자 요구 (chatlog 와 같은 요구) |
| 클라우드 드라이브에 복제하고, 그 복제본을 chatlog 로 읽을 수 있게 | 사용자 요구 |
| 별도 명령, 별도 PR | 사용자 결정 |
| 복제본은 원본과 같은 모양 (`claude/projects/…`, `cursor/User/…`, `cursor-cli/chats/…`) | 구현하며 정함. `chatlog --claude <복제본>/claude/projects --cursor <복제본>/cursor --cursor-cli <복제본>/cursor-cli` 로 그대로 읽힌다 |
| 원본에서 사라진 파일을 복제본에서 지우지 않는다 (`--delete` 없음) | 구현하며 정함. 지워지기 전에 남기는 것이 목적이다 |
| Claude 는 세션 JSONL (`*/*.jsonl`) 만, Cursor 는 `globalStorage/state.vscdb` 와 워크스페이스의 `workspace.json` · `state.vscdb` 만 | 구현하며 정함. chatlog 가 읽는 것이 이것뿐이고, 나머지(서브에이전트 기록, 확장 데이터, 이미지)는 크거나 쓸모가 없다 |
| Cursor CLI (`~/.cursor/chats/<해시>/<UUID>/`) 는 대화마다 `meta.json` 과 `store.db` 만. 서브에이전트 대화(`isSubagent`), 메시지가 없는 대화(`store.db` 없음), `prompt_history.json` 은 빼고, `--cursor-cli <디렉터리>` (기본 `~/.cursor/chats`) 로 고른다 | 사용자 요구로 더하고 (2026-12-09), 고르는 것은 위 줄과 같은 규칙 (chatlog 가 읽는 것만) 으로 구현하며 정함. 옵션 이름은 chatlog 와 같다 |
| 파이썬 표준 라이브러리만 (macOS `/usr/bin/python3` 3.9) | 구현하며 정함. SQLite 백업이 필요하고 chatlog 와 같은 꼴 |
| 스케줄은 깔지 않는다 (cron 줄을 man 페이지에 둔다) | 구현하며 정함. chatlog 와 같다 |

"구현하며 정함" 은 사용자가 따로 답하지 않은 항목이다. 바꾸려면 여기를 고친다.

## 복사하는 법

- **Claude JSONL**: 크기·mtime 이 복제본과 다르면 복사한다. 복사 앞뒤로 원본의 크기·mtime 이 같을 때까지 (다섯 번까지) 다시
  복사하고, 복제본의 mtime 을 원본과 같게 둔다 (chatlog 의 변경 감지가 크기·mtime 이라 복제본에서도 그대로 맞는다).
- **Cursor SQLite** (앱의 `state.vscdb`, CLI 의 `store.db`): 원본을 SQLite 로 열지 않는다 (`mode=ro` 로도 WAL DB 옆에 `-shm` · `-wal` 을 만든다). `state.vscdb` 와
  `-wal` 의 바이트를 임시 디렉터리에 복사하고 (앞뒤 크기·mtime 이 같을 때까지), 그 사본에서 SQLite 백업 API 로 복제본을 쓴 뒤
  `journal_mode=DELETE` 로 바꿔 WAL 없는 파일 하나로 만든다. `-wal` 에만 있던 최근 변경도 들어간다.
- **바뀌었는지**: DB 는 변환한 사본이라 복제본과 견줄 수 없다. 복제본의 `.chatlog-mirror.json` 에 DB 마다 지난번 원본의
  (크기, mtime) 와 (`-wal` 의 크기, mtime) 을 적어 두고, 같고 복제본이 있으면 건너뛴다.
- **쓰기**: 파일마다 같은 디렉터리의 `.<이름>.<pid>.tmp` 에 쓰고 `rename` 한다. 동기화 도구가 반쯤 쓴 파일을 올리지 않고,
  읽는 쪽도 반쯤 쓴 파일을 보지 않는다.
- **안전장치**: 복제본의 위 디렉터리가 없으면 멈춘다 (연결하지 않은 외장 디스크·동기화 폴더를 빈 곳으로 착각해 새로 만들지 않게).
  복제본과 소스가 서로를 담으면 멈춘다.

## 클라우드 드라이브에서

- 위치: iCloud Drive `~/Library/Mobile Documents/com~apple~CloudDocs/`, OneDrive · Dropbox · Google Drive `~/Library/CloudStorage/<이름>/`.
- "다운로드 유지" (iCloud) · "항상 이 장치에 유지" (OneDrive) 로 둔다. 아니면 읽을 때 자리표시자 파일일 수 있다.
- Cursor 대화 DB 는 수백 MB 까지 크고, 바뀔 때마다 통째로 올라간다. 부담되면 돌리는 주기를 늘린다.
- cron 이 그 폴더에 쓰지 못하면 (macOS 의 개인정보 보호) 전체 디스크 접근 권한에 `/usr/sbin/cron` 을 넣는다. 실제 맥에서 확인하지 못했다.
