# chatlog: 에이전트 대화 기록을 모아 두고 찾는 도구

Claude Code, Cursor (앱), Cursor CLI 의 대화 기록을 SQLite 파일 하나에 한 가지 꼴로 복사해 두고, 찾고, 에이전트 CLI 처럼 그려 보는
명령 하나 (macOS 기준, Linux 에서도 돈다). 명령은 `home/dot_jongwan/bin/executable_chatlog` → `~/.jongwan/bin/chatlog`.

2026-12-08 에 설계하고 구현했고, 2026-12-09 에 보관소·캐시 구조로 다듬고 Cursor CLI 를 더했다. 이 문서가 설계의 명세다. 사용법의 원본은 man 페이지다
(`home/dot_jongwan/share/man/man1/chatlog.1`, 한국어판 `…/ko.UTF-8/man1/chatlog.1`). 테스트는 `test/chatlog/run`. 쓰임새별 사용 예는 [chatlog-how-to.md](chatlog-how-to.md).

## 왜 만드나

- Claude Code 는 `cleanupPeriodDays` (기본 30일) 가 지난 세션 파일을 지운다. 지난 대화를 다시 보려면 따로 남겨야 한다.
- Cursor 는 대화를 SQLite 의 key/value 표에 JSON 으로 둔다. 파일을 열어 읽을 수는 있지만 찾기도 읽기도 어렵다.
  Cursor CLI 는 앱과 다른 곳에 다른 꼴(대화마다 blob 저장소)로 둔다.
- 두 에이전트를 오가며 일하면 "그 얘기를 어디서 했더라" 를 한 곳에서 찾고 싶다. 머신을 바꿔도 가져가고 싶다.

## 정한 것

| 결정 | 근거 |
|---|---|
| 기록을 복사·정규화해 DB 에 넣는 것, 에이전트 종류와 프로젝트 경로를 레코드에 적는 것 | 사용자 요구 |
| DB 위치와 소스 위치를 옵션으로 (`--db`, `--claude`, `--cursor`, `--cursor-cli`) | 사용자 요구 |
| DB 파일을 다른 컴퓨터로 옮길 수 있게 | 사용자 요구. 저널 모드 DELETE 로 써서 `-wal` 이 남지 않는다. 파일 하나만 복사하면 된다 |
| DB 를 지정해 검색·조회, 대화를 골라 CLI 처럼 그려 보기 | 사용자 요구 (`search`, `ls`, `show`) |
| import 없이 원본 파일에서 바로 검색·렌더. 에이전트의 기본 위치뿐 아니라 그 백업 디렉터리에서도 | 사용자 요구 |
| 원본(기본 위치든 복제한 곳이든)은 읽기만 하고 바꾸지 않는다 | 사용자 요구 (2026-12-09). Cursor 도 원본을 SQLite 로 열지 않는다. 아래 "소스 읽기" |
| 보관소(import DB)와 원본 조회를 같은 명령으로, 대상은 옵션으로 고른다: `--db` 는 보관소, `--live` · `--claude` · `--cursor` · `--cursor-cli` 는 원본. 원본 조회는 원본을 따라가는 캐시를 거친다 | 사용자 결정 (2026-12-09, 설계 B1). 아래 "원본을 대상으로 (캐시)" |
| 옵션 정리: `show -a`(숨긴 것 모두)가 `--meta` · `--sidechain` · `--branches` 를 대신, `--versions` · `--version N` → `--history` · `--old N`, `search -s` → `-l`, `rm -n` 없앰, `import` 의 `--host` · `--no-raw` · `--to` · `--keep` 없앰, `ls <낱말>` 과 짧은 id 칸 | UX 점검 뒤 사용자 승인 (2026-12-09) |
| macOS 기준 | 사용자 결정. Cursor 의 기본 위치만 OS 마다 다르다 |
| 이름은 `chatlog`, 하위 명령 `import · ls · search · show · info · rm · backup` | 구현하며 정함 |
| 파이썬 표준 라이브러리만 (macOS `/usr/bin/python3` 3.9 에서 돈다) | 구현하며 정함. JSON 과 SQLite 를 다루는 일이라 셸보다 낫고, 설치할 것이 없다 |
| 기본 DB 는 `$CHATLOG_DB`, 없으면 `~/.local/share/chatlog/chatlog.db` | 구현하며 정함 |
| 원본 레코드도 메시지마다 `raw` 에 남긴다 | 구현하며 정함. 정규화에서 버린 필드가 필요해지면 원본 파일이 지워진 뒤에도 DB 에서 다시 꺼낸다 |
| 전문 검색은 FTS5 `trigram` 토크나이저 | 구현하며 정함. 한국어는 낱말에 조사가 붙어 공백 단위 토큰으로는 잘 맞지 않는다. 세 글자보다 짧은 낱말은 LIKE 로 찾는다. trigram 이 없는 SQLite(3.34 전)는 unicode61, FTS5 가 없으면 LIKE 만 |
| 같은 세션을 다시 가져오면 통째로 바꾼다. 바뀌었는지는 Claude 는 파일 크기·mtime, Cursor 는 `lastUpdatedAt`·말풍선 수로 본다 | 구현하며 정함. 세션 안에서 메시지 단위로 맞추는 것보다 단순하고, 세션 하나는 크지 않다 |
| 소스가 지워져도 DB 의 세션은 지우지 않는다 | 구현하며 정함. 지워지기 전에 남겨 두는 것이 목적이다 |
| Claude 가지는 DB 에 모두 두고, 렌더할 때 버려진 가지를 숨긴다 (`show -a` 로 보인다) | 사용자 결정 (2026-12-09). 아래 "원본이 바뀔 때" |
| 덮어쓰기로 사라질 내용은 옛 버전으로 보관한다 (이어 붙기만 했으면 보관하지 않는다) | 사용자 승인 (2026-12-09) |
| 원본이 사라진 세션은 표시만 하고 (`[gone]`, `--gone`), 지우는 것은 `rm` 으로 손으로 | 사용자 승인 (2026-12-09) |
| 백업 명령 `backup` 과 `import --backup` (기본은 끔) | 사용자 결정 (2026-12-09). 아래 "백업" |
| Cursor CLI 를 에이전트 `cursor-cli` 로 따로 둔다. 소스 옵션 `--cursor-cli <디렉터리>` (기본 `~/.cursor/chats`), `--agent cursor-cli` | 사용자 요구로 읽게 하고 (2026-12-09), 따로 둘지는 구현하며 정함. 앱과 저장 위치·형식이 달라 소스 범위(`source_scope`, 사라짐 판정)를 에이전트·경로 단위로 가르는 지금 구조에 맞고, 목록에서 앱과 CLI 를 가려 볼 수 있다 |
| Cursor CLI 는 `store.db` 의 루트 blob 이 가리키는 메시지 JSON 만 읽는다. protobuf 는 루트의 field 1 (메시지 순서) 말고는 풀지 않는다 | 구현하며 정함. 메시지 JSON 은 AI SDK 꼴이라 뜻이 분명하고, protobuf 는 스키마 없이 필드 번호로만 읽어야 해 판이 바뀌면 조용히 틀린다. 그 값으로 메시지마다의 시각과 추론 글은 잃는다 (아래 "Cursor CLI") |
| Cursor CLI 의 서브에이전트 대화는 읽지 않는다 | 구현하며 정함. Claude 의 `subagents/` 와 같은 규칙 |
| 에이전트가 쓰기 좋게: `show --from` · `--to` · `--around <seq> -C <n>` · `--seq`, `search -w` · `-A` · `-B` · `-C`, 조건 `--session` · `--exclude` · `--kind` · `--tool`, 사용법 스킬 `jw:chatlog` | 사용자 요구 (2026-12-09). 지금 대화를 빼는 것은 부르는 쪽이 한다: `chatlog` 는 지금 세션을 모르고, `--exclude` 는 맞는 세션이 없어도 오류가 아니다 |
| `show` 는 답(assistant 글)의 마크다운을 그린다: 표는 상자 선·칸 안 줄바꿈 (한글은 두 칸), 제목·굵게·기울임·인라인 코드·링크는 글자 모양, 목록은 점, 코드 블록은 그대로. `--markdown auto\|always\|never`, 기본 auto 는 `--color` 처럼 화면일 때만 | 사용자 요구 (2026-12-09): 원문도 받을 수 있게 따로 옵션, 기본은 사용자가 고름 (터미널이면 렌더). 표준 라이브러리만으로 직접 그린다 (glow 같은 외부 도구는 메시지마다 프로세스를 띄워야 하고 없는 머신이 있다). 사용자 글·생각·`search` 는 그리지 않는다. 색이 없으면 표지는 지우지 않는다 |
| `search --sort time\|session` 과 `-r`. 기본 time 은 최근 메시지부터, `-l` 은 가장 최근에 맞은 세션부터 (예전에는 세션 시작 시각). session 은 최근에 시작한 세션부터 세션 안은 대화 순. `-r` 은 세션 안의 대화 순을 뒤집지 않는다 | 사용자 요구 (2026-12-11). `-n` 이 정렬 뒤에 자르므로 순서가 어느 결과를 볼지도 정한다. `-l` 의 기본을 바꾼 것은 오래전에 시작해 최근까지 이어진 세션이 뒤로 밀리지 않게 |
| `search --sort rank`: 점수 = 맞은 정도 × 메시지 종류 × 가까움. 맞은 정도는 `--fts` 면 `bm25()`, 아니면 Python 에서 낱말마다 BM25 꼴. 종류는 사용자 말 1.5 · 답 1.2 · 생각 0.8 · 도구 입력 0.7 · 도구 출력 0.5 · meta 0.3. 가까움은 지금 워크트리 1.5 · 같은 저장소의 다른 워크트리 1.25 (`git worktree list`, 안쪽 워크트리가 이긴다). `-l` 은 점수의 합. 같은 점수는 최근 것부터 | 사용자 요구 (2026-12-11, 관련성 순 + 역할 가중치 + 지금 디렉터리 가까운 것 먼저). 맞은 정도를 FTS5 `bm25()` 로만 하면 trigram 색인에 들지 않는 두 글자 이하 낱말(한국어에 흔하다)은 점수가 없어 Python 에서 센다. `--fts` 는 질의를 낱말로 나눌 수 없어 `bm25()`. 가까움은 거르지 않고 순서만 바꾼다 (거르는 것은 `--project`). 가중치 값은 정해 둔 것일 뿐 맞춰 본 것은 아니다. 한계: `git worktree list` 는 지금 있는 워크트리만 알아서, 지운 워크트리가 저장소 밖(예: `~/.local/share/worktree-handoff/worktrees/...`)에 있었으면 그 세션은 가까움을 받지 못한다 (저장소 안 `.claude/worktrees/` 는 본 저장소 아래라 받는다) |
| `search --collapse`: 세션마다 지금 순서에서 처음 오는 결과 하나와 더 맞은 수. `-n` 은 세션을 센다. `--porcelain` 은 끝 칸에 세션에서 맞은 수. `-l` 과는 함께 못 준다 | 사용자 요구 (2026-12-11, Elasticsearch 의 collapse 처럼). `-l` 은 세션만, 이것은 메시지까지 보여 `-C` 와 함께 쓴다 |
| `search` 는 인자 하나를 낱말 하나로 본다: `'a b'` 는 구절 (예전에는 인자 안의 띄어쓰기도 낱말을 나눴다). 못 찾으면 stderr 에 `hint:` 줄로 다음에 해 볼 것 (대상, `--thinking`, 낱말·조건 수, 구절). 스킬은 정규식·서브에이전트·원본 필드가 필요할 때만 Claude JSONL 을 `grep -o` 로 읽게 하고, 에이전트에게는 작은 `-n`·`-w` 를 권한다 | 사용자 요구 (2026-12-11, chatlog 이 grep 보다 낭비하는 경우 점검). 구절이 낱말로 쪼개지면 grep 보다 넓게 맞는다. 못 찾은 뒤 헤매는 호출을 줄이려고 힌트. 도구의 기본값(50개, 160글자)은 사람용으로 둔다 |
| `show -C` 와 `search -A/-B/-C` 는 보이는 메시지로 센다 (`show` 는 그 옵션대로 숨기는 것을 빼고, `search` 는 생각·meta 를 뺀다). `--from` · `--to` 와 `--around` 의 기준은 seq | 구현하며 정함. "앞뒤 3개" 가 숨긴 메시지에 먹히지 않게. 가지 판정은 자르기 전 세션 전체로 한다 |
| `search --porcelain` 의 글은 맞은 곳 둘레로 자른다 (전에는 앞에서 200 글자). 맥락을 주면 여섯째 칸 `hit`/`context` 를 더한다 | 구현하며 정함. 맥락이 없을 때의 다섯 칸은 그대로 |
| 맞은 곳은 SQLite FTS5 의 `highlight()` 로 표시한다 (LIKE 로 찾은 낱말만 글자 그대로). 칠하는 곳과 자르는 위치가 같은 표시를 따르고, 맥락 메시지는 칠하지도 둘레로 자르지도 않는다 (`--porcelain` 도) | 구현하며 정함. `--fts` 에서도 맞은 곳이 보이게, 연산자·`NOT` 뒤 낱말은 칠하지 않게 |
| `merge`: 다른 보관소를 `--db` 에 합친다 (없으면 만든다). 세션은 (에이전트, 세션 id) 로 맞추고 지우지 않는다. 앞부분 관계로 나중 판을 가리고, 갈라지면 대상의 것을 지금 판으로 두고 다른 것을 옛 버전으로 더한다. 옛 버전은 메시지 내용으로 중복을 가린다. 원본 정보는 대상의 것을 남긴다. 합치기 전에 대상을 백업한다 | 사용자 요구 (2026-12-10): 백업을 이미 있는 보관소에 합치기, 임의의 두 DB 합치기. 규칙은 import 가 바뀐 원본을 다룰 때와 같게 구현하며 정함 |
| 에이전트용 스킬 `jw:chatlog` 를 없앤다 (jw 0.18.0). 위 행들의 스킬 이야기는 그때의 기록이다. 명령과 에이전트를 위해 더한 옵션은 그대로 둔다 | 사용자 결정 (2026-12-21). 같은 질문(지난 세션 찾기)을 스킬대로 찾게 한 서브에이전트와 알아서 찾게 한 서브에이전트를 비교했다. 비용은 비슷했고, 원본이 정리로 지워진 세션을 스킬 쪽은 못 찾고 알아서 찾은 쪽은 다른 곳의 사본으로 찾았다. 스킬이 탐색을 `chatlog` 안으로 묶어 다른 가능성을 상정하지 못하게 했다. 에이전트는 rg·grep 을 이미 잘 쓰므로 명령을 익히는 비용만 남는다. `chatlog` 가 더 직관적이고 탐색 기능이 풍부해지면, 전용 스킬이 아니라 지난 기록이 있는 자리를 알려 주는 도구 지도의 한 칸(Claude·Cursor JSONL, 보관소, kb 노트 사본 등과 나란히)으로 다시 넣는다 |
| JSON 출력은 없다. 스크립트용은 `--porcelain` (탭 구분) 과 DB 를 `sqlite3` 로 직접 묻는 것 | 저장소의 다른 도구(wtr, git-shelf, decaffeinate)와 같게 |

"구현하며 정함" 은 사용자가 따로 답하지 않은 항목이다. 바꾸려면 여기를 고친다.

## 원본을 대상으로 (캐시)

2026-12-08 에 메모리 DB 로 처음 더했고, 2026-12-09 에 캐시로 바꿨다 (사용자 결정 B1). 요구: 에이전트의 기본 위치뿐 아니라 백업한
디렉터리에서도 찾고 보기, 원본은 읽기만 하기. import DB 는 효율을 위한 색인·캐시로 봐도 된다.

멘탈 모델: **DB 는 두 가지, 명령은 한 벌.**

| | 보관소 (archive) | 캐시 (cache) |
|---|---|---|
| 고르는 법 | `--db <파일>` (기본 `$CHATLOG_DB`, `~/.local/share/chatlog/chatlog.db`) | `--live` (기본 위치), `--claude <디렉터리>` · `--cursor <디렉터리>` · `--cursor-cli <디렉터리>` |
| 채우는 것 | `import` | 조회 명령이 실행마다 원본에 맞춘다 |
| 원본이 고쳐지면 | 옛 버전을 남기고 바꾼다 | 바꾼다 |
| 원본이 사라지면 | 남기고 `[gone]` 표시 | 지운다 |
| `rm` · `backup` · `import` | 된다 | 받지 않는다 (`meta.kind='cache'` 로 가린다) |

- 같은 스키마, 같은 파서·저장·조회·렌더 코드다. 정책만 `DB.kind` 로 가른다 (`store_session` 의 옛 버전 보관,
  `reconcile_missing` 의 표시/지우기).
- 캐시 위치: `$XDG_CACHE_HOME/chatlog` (없으면 `~/.cache/chatlog`) 의 `src-<해시>.db`. 해시는 소스 목록(`agent:realpath`)을 정렬해
  만든다. 같은 소스면 순서나 끝의 `/` 가 달라도 같은 캐시라 세션 번호가 실행마다 같다.
- 맞추기: Claude 는 파일마다 크기·mtime 이 다를 때만 다시 읽는다. Cursor 는 읽는 파일 전부(`globalStorage/state.vscdb`, `-wal`,
  `workspaceStorage/*/workspace.json` · `state.vscdb`)의 크기·mtime 서명이 그대로면 복사도 파싱도 하지 않는다 (`meta` 에 소스별로 적는다).
  Cursor CLI 는 대화마다 `meta.json` · `store.db` · `-wal` 의 크기·mtime 이 다를 때만 복사해 다시 읽는다.
- 캐시는 버려도 되는 파일이다: 스키마가 다르거나 읽을 수 없으면 지우고 다시 만든다. 30일 동안 쓰지 않은 캐시는 다음에 캐시를 쓸 때 지운다.
  쓸 때마다 mtime 을 만진다.
- `--db` 와 원본 옵션은 함께 줄 수 없다. `--live` 와 `--claude` · `--cursor` · `--cursor-cli` 도 함께 줄 수 없다 (무엇을 읽는지 헷갈리지 않게).
- fzf 고르기의 미리 보기는 `--db <캐시>` 로 캐시를 바로 읽는다 (미리 볼 때마다 원본에 맞추지 않는다). 캐시를 `--db` 로 읽는 것은 된다.
- `show` 는 캐시에서 그리면 머리말에 어느 원본에서 읽었는지 적고, `info` 는 원본과 캐시 경로를 낸다.
- 메모리 DB 로 하던 때의 `--direct` 와 낱말·세션 id 로 파일을 미리 거르는 것은 없앴다. 캐시를 맞추는 비용은 바뀐 것만큼이다.

## 원본이 바뀔 때

2026-12-09 에 더했다. 보관소의 정책이다 (캐시는 원본을 그대로 따른다). `import` 는 세션마다 서명(`source_sig`: Claude 는 파일 크기·mtime, Cursor 는 `lastUpdatedAt`·말풍선 수)을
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
- 옛 버전은 검색 색인에 넣지 않는다 (`show --history`, `show --old N` 으로만 본다).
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
meta(key, value)                      schema_version, tokenizer, created_at, kind(캐시면 cache), sources,
                                      cursor_source_sig:<User 디렉터리>
sessions(id, agent, session_key, host, project_path, title, started_at, ended_at,
         git_branch, model, message_count, source_path, source_sig, imported_at, source_missing_at)
         UNIQUE(agent, session_key)
messages(id, session_id, seq, ts, role, kind, tool_name, text, is_error, sidechain, raw, uuid, parent_uuid)
messages_fts(text)                    FTS5, content=messages. 트리거가 messages 와 맞춘다
session_versions(id, session_id, archived_at, source_sig, title, started_at, ended_at, message_count)
archived_messages(id, version_id, <messages 와 같은 칸>)
```

- `agent`: `claude` | `cursor` | `cursor-cli`. `session_key`: Claude 는 세션 UUID(파일 이름), Cursor 는 composerId
  (옛 채팅은 `chat:<tabId>`), Cursor CLI 는 대화 디렉터리 이름(UUID). `source_path` 는 Cursor CLI 면 대화 디렉터리다.
- `role`: `user` | `assistant` | `tool`. `kind`: `text` | `thinking` | `tool_use` | `tool_result` | `meta`.
  `tool_use` 의 `text` 는 도구 입력의 JSON 이다.
- 시각은 모두 UTC ISO 8601 (`…Z`). 표시할 때 현지 시간으로 바꾼다.
- `host`: import 한 머신의 짧은 호스트 이름. 여러 머신의 기록을 한 DB 에 모을 때 가린다.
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
  `composer.composerData` 의 `allComposers[].composerId` 가 그 프로젝트의 대화다. 새 판은 대화 머리를 전역 DB 의 `composerHeaders` 표로
  옮겼다 (`ItemTable` 의 `composer.composerHeaders.migratedToTable`). 그 `workspaceId` 가 워크스페이스 해시일 것으로 보고 이것으로도
  프로젝트를 찾는다 (추정이다: 실제 DB 에서 본 값은 `empty-window` 뿐이었다. 맞는 디렉터리가 없으면 비워 둔다). 더 옛 판의 채팅
  (`workbench.panel.aichat.view.aichat.chatdata`) 도 여기서 읽는다.
- 원본은 SQLite 로 열지 않는다. `mode=ro` 로 열어도 WAL 모드 DB 옆에 `-shm` · `-wal` 을 만들고 남겨 (복사해 둔 백업 디렉터리에서
  확인했다) 읽기만 한다는 요구를 어기고, 쓸 수 없는 곳에서는 열지도 못한다. `immutable=1` 은 아무것도 만들지 않지만 `-wal` 에만 있는
  최근 변경을 읽지 않는다. 그래서 `state.vscdb` 와 `-wal` 의 바이트를 임시 디렉터리에 복사하고 그 사본을 연다 (SQLite 가 사본의
  `-wal` 을 읽어 들인다). Cursor 가 쓰는 중이면 복사하는 동안 바뀔 수 있어, 앞뒤의 크기·mtime 이 같을 때까지 다섯 번까지 다시
  복사한다 (끝까지 바뀌면 알리고 마지막 사본을 읽는다). 요구의 "복사해서" 가 이것이다.
- 2026-12-09 에 이 맥의 실제 DB (Cursor 앱의 2025-11 대화 셋, 말풍선 739개)로 키와 필드가 위와 맞는지 확인했다. 그 뒤의 앱 판에서 새로
  만든 대화는 확인하지 못했다 (`composerHeaders` 로 옮긴 판에서 만든 대화가 없었다).

### Cursor CLI

`~/.cursor/chats/<워크스페이스 해시>/<대화 UUID>/` (`cursor-agent`). 해시는 cwd 의 md5 다. 공식 형식이 아니다. 2026-12-09 에 실제 대화
일곱 개(서브에이전트 하나)로 확인했다.

- `meta.json`: `cwd`, `title`, `createdAtMs` · `updatedAtMs` (밀리초), `hasConversation`, `isSubagent`. `hasConversation` 이 거짓인
  대화는 `store.db` 가 없다 (건너뛴다). 서브에이전트(`isSubagent`)는 `cwd` 가 없고 store 의 `subagentInfo.parentAgentId` 가 부모다.
  읽지 않는다.
- `store.db`: SQLite (WAL). 표 둘.
  - `meta(key, value)`: 키 `'0'` 의 값이 JSON 의 hex 다. `agentId`, `latestRootBlobId`, `name`, `createdAt`, `lastUsedModel`,
    `blobEncryptionKey` (키라서 `raw` 에도 남기지 않는다).
  - `blobs(id, data)`: 내용 주소 저장소 (`id` = 내용의 sha256 hex). 메시지 blob 은 JSON `{role, content}` (Vercel AI SDK 꼴),
    그 밖의 blob 은 protobuf 다.
  - 루트 blob (`latestRootBlobId`) 은 protobuf 이고, field 1 (되풀이, 32바이트) 이 지금 대화의 메시지 blob id 를 순서대로 담는다.
    다른 field 에는 워크스페이스 URI (9), 브랜치, 시간대 등이 있다. 실제 대화들에서 JSON blob 은 모두 루트에 걸려 있었다.
- 메시지: `role` 이 `system` (시스템 프롬프트, 읽지 않는다), `user`, `assistant`, `tool`. `content` 는 문자열이나 부분 배열이다.
  - `user`: `<timestamp>Friday, Nov 20, 2026, 11:13 AM (UTC+9)</timestamp>` 와 `<user_query>…</user_query>` 로 감싼 부분이 사용자가
    친 것이다 (`text`, 시각은 그 태그에서 로캘을 타지 않게 직접 푼다). 나머지(`<user_info>`, `<system_reminder>`, 첨부한 스킬)는 `meta`.
  - `assistant`: `text`, `reasoning` (실제로는 `text` 가 비고 `signature` 만 있다. 글이 있을 때만 `thinking`), `tool-call`
    (`toolCallId`, `toolName`, `args`).
  - `tool`: `tool-result` (`toolCallId`, `toolName`, `result` 문자열). 한 메시지에서 도구를 여럿 부르면 결과가 모두 그 뒤에 오므로,
    `toolCallId` 로 짝지어 호출 바로 뒤에 둔다 (짝이 없으면 제자리). 실패를 가리는 필드는 보지 못해 `is_error` 는 늘 0 이다.
- 메시지 JSON 에는 시각이 없다. 세션의 처음·마지막은 `meta.json` 의 `createdAtMs` · `updatedAtMs`, 메시지는 사용자 질문의
  `<timestamp>` 만 시각을 갖는다. 화면용 protobuf blob 에 말풍선마다의 시각과 추론 글이 있어 보이지만 스키마가 없어 읽지 않는다.
- 제목은 `meta.json` 의 `title` > store 의 `name` (`New Agent` 는 빼고) > 첫 사용자 질문. 모델은 `lastUsedModel`.
- `store.db` 도 앱처럼 원본을 열지 않고 `-wal` 과 함께 바이트를 복사한 사본을 연다. 실제로 내용이 거의 모두 `-wal` 에 있는 대화가 있었다.
- 루트를 풀지 못하면 (`meta` 행이 없다, 루트 blob 이 없거나 잘렸다) 알리고 그 대화를 건너뛴다. 사라진 것으로 보지 않는다.
- `~/.cursor/projects/<경로>/agent-transcripts/<UUID>/<UUID>.jsonl` 에도 같은 대화의 기록이 있지만 도구 결과와 시각이 없고,
  `.agent-data-cleanup-<날짜>` 로 정리되는 것으로 보여 읽지 않는다. `--resume` 이 쓰는 원본은 `chats/` 다.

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
- 생각·meta·sidechain·버려진 가지는 기본으로 숨긴다. `-a` 는 이것과 도구 출력 전체를 모두 보인다. 따로 켜는 것은
  자주 쓰는 `--thinking` · `--full` 만 남겼다.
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
  기본 위치에 두고 최근 10개를 남긴다 (`--to` · `--keep` 은 `backup` 에만 있다. 다르게 하려면 `backup` 을 따로 돌린다).
  기본으로 켜지 않은 것은 import 마다 DB 크기만큼의 사본이 생기기 때문이다.
- 동기화 폴더(Dropbox, iCloud Drive)에는 DB 를 직접 두지 말고 `--to` 로 백업을 둔다. 동기화 도구가 쓰는 중인 파일을 보지 않는다.
- 되살리는 명령은 없다: 백업을 `--db` 로 바로 읽거나, 아무것도 DB 를 쓰지 않을 때 DB 자리에 복사한다.

## 다른 컴퓨터로 옮기기

- DB 파일 하나를 복사한다 (`chatlog import` 가 돌고 있지 않을 때). 옮긴 곳에서 `chatlog --db <파일> ...` 이나 `CHATLOG_DB`.
- 옮긴 DB 에 그 머신의 기록을 이어서 넣어도 된다. 세션 키가 겹치지 않고, `host` 로 어느 머신의 것인지 가린다.
- 두 DB 를 합치는 명령은 없다. 한 DB 를 정해 두고 머신마다 그 파일에 import 하거나 (동기화 폴더에 둘 때는 두 머신이 동시에
  쓰지 않게), 다른 머신의 소스 디렉터리를 `--claude` · `--cursor` · `--cursor-cli` 로 준다 (import 하거나, import 없이 바로 조회).
- 다른 머신의 기록을 import 하면 `host` 는 import 한 머신의 이름이다 (예전의 `--host` 는 없앴다. 프로젝트 경로로도 대개 가려진다).
