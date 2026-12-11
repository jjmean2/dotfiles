# chatlog 쓰임새별 안내

하려는 일이 정해져 있을 때 읽는 문서다. 절마다 따로 읽어도 된다. 옵션의 모든 뜻은 man 페이지
(`chatlog --help`, `chatlog-mirror --help`)에, 왜 그렇게 만들었는지는 [chatlog.md](chatlog.md) ·
[chatlog-mirror.md](chatlog-mirror.md) 에 있다.

출력 예는 가짜 기록(`test/chatlog/run` 의 픽스처)으로 실제로 돌려 얻은 것이다. 색은 뺐다.

- [먼저 알아 둘 것: 보관소와 원본](#먼저-알아-둘-것-보관소와-원본)
- [처음 쓰기: 지금까지의 대화를 모아 두기](#처음-쓰기-지금까지의-대화를-모아-두기)
- [찾기](#찾기)
  - ["그 얘기를 어디서 했더라" — 낱말로 찾기](#그-얘기를-어디서-했더라--낱말로-찾기)
  - [어느 대화였는지만 보기](#어느-대화였는지만-보기)
  - [범위 좁히기: 에이전트, 프로젝트, 기간, 역할](#범위-좁히기-에이전트-프로젝트-기간-역할)
  - [OR · NOT · 구절로 찾기](#or--not--구절로-찾기)
- [목록 보기](#목록-보기)
- [대화 다시 읽기](#대화-다시-읽기)
- [긴 대화의 일부만 읽기](#긴-대화의-일부만-읽기)
- [에이전트가 찾게 하기 (jw:chatlog 스킬)](#에이전트가-찾게-하기-jwchatlog-스킬)
- [import 없이 지금 기록에서 바로 보기](#import-없이-지금-기록에서-바로-보기)
- [백업해 둔 기록·외장 디스크의 기록 보기](#백업해-둔-기록외장-디스크의-기록-보기)
- [지워지기 전에 남기기: 정기 실행](#지워지기-전에-남기기-정기-실행)
- [보관소를 백업하고 되살리기](#보관소를-백업하고-되살리기)
  - [되살리기](#되살리기)
  - [두 보관소 합치기](#두-보관소-합치기)
- [여러 맥의 기록을 한 곳에서 보기 (chatlog-mirror)](#여러-맥의-기록을-한-곳에서-보기-chatlog-mirror)
- [보관소를 다른 컴퓨터로 옮기기](#보관소를-다른-컴퓨터로-옮기기)
- [Cursor 에서 고치거나 되돌린 대화의 옛 모습 보기](#cursor-에서-고치거나-되돌린-대화의-옛-모습-보기)
- [에이전트가 지운 세션 확인하고 정리하기](#에이전트가-지운-세션-확인하고-정리하기)
- [스크립트에서 쓰기](#스크립트에서-쓰기)
- [이상할 때](#이상할-때)

---

## 먼저 알아 둘 것: 보관소와 원본

`chatlog` 의 조회 명령(`ls` · `search` · `show` · `info`)은 둘 가운데 하나를 읽는다.

| 대상 | 고르는 법 | 언제 |
|---|---|---|
| 보관소 | 아무것도 안 주거나 `--db <파일>` | `import` 로 모아 둔 것. 에이전트가 지운 대화도 남아 있다 |
| 원본 | `--live` (기본 위치), `--claude` · `--cursor` · `--cursor-cli <디렉터리>` (그 사본) | import 없이 지금 파일 그대로. 캐시(`~/.cache/chatlog`)를 거친다 |

둘을 함께 줄 수는 없다. 어느 쪽이든 원본 파일은 읽기만 한다.

## 처음 쓰기: 지금까지의 대화를 모아 두기

```sh
chatlog import
```

Claude Code (`~/.claude/projects`), Cursor 앱, Cursor CLI (`~/.cursor/chats`) 의 기본 위치에서 있는 것을 모두 읽어
보관소 `~/.local/share/chatlog/chatlog.db` 에 넣는다. Cursor 가 켜져 있어도 된다.

```
chatlog: claude + rsync 옵션 정리
chatlog: claude + 두 번째 세션 ab
chatlog: cursor + 커서 리팩터링
chatlog: cursor + 옛 채팅
chatlog: 4 new, 0 updated, 0 unchanged, 2 empty skipped → /Users/me/.local/share/chatlog/chatlog.db
```

다시 돌리면 바뀐 세션만 읽는다 (`0 new, 0 updated, 4 unchanged`). 무엇이 들었는지는 `info` 로 본다.

```
$ chatlog info
database   /Users/me/.local/share/chatlog/chatlog.db (0.1 MB)
schema     2, full-text tokenizer trigram
claude     2 sessions, 9 messages, 2026-11-01 19:00 → 2026-11-05 18:00
cursor     2 sessions, 7 messages, 2026-11-04 19:00 → 2026-11-04 19:01
hosts      mac-mini
```

보관소를 다른 곳에 두려면 `--db <파일>` 을 주거나 `CHATLOG_DB` 를 셸 설정에 둔다 (모든 명령이 따른다).

## 찾기

### "그 얘기를 어디서 했더라" — 낱말로 찾기

```
$ chatlog search rsync
#1 @5  2026-11-01 19:00  claude      /Users/me/dev/app  rsync 옵션 정리
    assistant  `rsync -a` 는 아카이브 모드다.
#1 @3  2026-11-01 19:00  claude      /Users/me/dev/app  rsync 옵션 정리
    assistant(Bash)  {"command":"man rsync | head"}
#1 @0  2026-11-01 19:00  claude      /Users/me/dev/app  rsync 옵션 정리
    user  rsync 옵션을 알려줘
```

- `#1` 은 세션 번호(`show 1` 로 연다), `@5` 는 그 세션 안의 메시지 번호다.
- 낱말을 여럿 주면 모두 든 메시지만 찾는다. 대소문자를 가리지 않고, 낱말이 글 어디에 있어도 맞으므로
  `옵션` 으로 `옵션을` 을 찾는다.
- 인자 하나가 낱말 하나다. `chatlog search 아카이브 모드` 는 두 낱말이 한 메시지 어디에든 있으면 맞고,
  `chatlog search '아카이브 모드'` 는 그 구절이 띄어쓰기까지 그대로 있어야 맞는다 (grep 처럼). `아카이브모드` 는 `아카이브 모드` 를 찾지 못한다.
- 못 찾으면 다음에 해 볼 것을 stderr 에 적는다: 보관소면 `--live`, 원본이면 보관소, `--thinking`, 낱말이나 조건 줄이기, 구절이면 낱말로 나누기.
- 도구 입력(명령, 파일 경로)과 도구 출력도 찾는다. 에이전트의 생각은 `--thinking` 을 줘야 찾는다.
- 기본으로 50개까지 낸다. `-n 0` 이면 모두.
- 최근 메시지부터 낸다. 순서를 바꾸는 법은 아래 "결과의 순서".

### 어느 대화였는지만 보기

맞은 메시지가 많으면 `-l` 로 세션별로 묶는다. 끝의 `(3)` 이 맞은 메시지 수다. 가장 최근에 맞은 세션부터 나온다.

```
$ chatlog search -l rsync
    1  aaaa1111  2026-11-01 19:00  claude         7  /Users/me/dev/app  rsync 옵션 정리  (3)
```

### 결과의 순서

`--sort` 가 순서를 정하고, `-n`(기본 50)은 그 순서에서 앞의 것만 남긴다. 그래서 순서는 어느 결과를 볼지도 정한다.

```sh
chatlog search rsync                   # time (기본): 최근 메시지부터
chatlog search -r rsync                # 오래된 것부터: 처음 말한 곳을 찾을 때
chatlog search --sort session rsync    # 최근 세션부터, 세션 안은 대화 순: 세션 하나를 위에서 아래로 읽는다
chatlog search --sort rank 마이그레이션 # 잘 맞은 것부터
chatlog search -l --sort rank retry    # 가장 많이, 잘 맞은 세션부터
chatlog search -l -r migration         # 세션 목록을 오래된 것부터 (세션마다 가장 최근에 맞은 시각으로 센다)
```

`-r` 은 `--sort session` 에서도 세션의 순서만 뒤집는다. 세션 안은 늘 대화 순이다.

`rank` 의 점수는 맞은 정도 × 메시지 종류 × 가까움이다.

- 맞은 정도: 낱말이 많이 나올수록 높지만 갈수록 덜 늘고, 긴 메시지(긴 도구 출력)는 덜 친다 (BM25 꼴).
  `--fts` 면 SQLite 의 `bm25()` 를 쓴다.
- 종류: 정한 것은 대개 내 말과 에이전트의 답에 있다. 사용자 말 1.5, 답 1.2, 생각 0.8, 도구 입력 0.7, 도구 출력 0.5.
- 가까움: 지금 디렉터리의 저장소 이야기가 앞에 온다. 지금 워크트리 1.5, 같은 저장소의 다른 워크트리 1.25, 나머지 1.
  다른 프로젝트를 빼지는 않는다 (빼려면 `--project`). 지워진 워크트리는 git 이 모르므로, 저장소 밖에 있던 것이면
  같은 저장소로 치지 못한다.

맞은 메시지를 모두 읽어 점수를 매기므로 아주 흔한 낱말에서는 느리다.

### 세션마다 하나씩: `--collapse`

한 세션에서 같은 말을 여러 번 했으면 결과가 그 세션으로 다 찬다. `--collapse` 는 세션마다 결과 하나만 남기고
더 맞은 수를 적는다. `-n` 은 세션을 센다. `-l` 은 세션 목록만 내지만, 이것은 메시지를 보이므로 `-w` · `-C` 를 함께 쓴다.

```
$ chatlog search --collapse rsync
#1 @5  2026-11-01 19:00  claude      /Users/me/dev/app  rsync 옵션 정리  (+2 more)
    assistant  `rsync -a` 는 아카이브 모드다.
```

```sh
chatlog search --collapse --sort rank -C 2 retry   # 세션마다 가장 잘 맞은 곳과 그 앞뒤
```

### 범위 좁히기: 에이전트, 프로젝트, 기간, 역할

조건은 `ls` 와 `search` 에 함께 쓴다. 여럿을 주면 모두 맞아야 한다.

```sh
chatlog search --role user 옵션                       # 내가 친 것에서만
chatlog search --role tool 'permission denied'        # 도구 출력에서만 (오류 메시지 찾기)
chatlog search --agent cursor-cli migration           # Cursor CLI 대화에서만 (claude, cursor, cursor-cli)
chatlog search --project dotfiles tmux                # 프로젝트 경로에 dotfiles 가 든 것
chatlog search --since 2026-11-01 --until 2026-11-30 docker   # 11월에 오간 것
chatlog search -l --since 2026-11-01 migration        # 11월 이후 migration 을 말한 대화 목록
```

`--since` · `--until` 의 날짜는 현지 시간이다.

세션과 메시지 종류로도 거른다.

```sh
chatlog search --session 12 retry                     # 12번 세션 안에서만 (여러 번 줄 수 있다)
chatlog search --exclude 12 --exclude aaaa1111 retry  # 이 세션들은 빼고 (번호나 세션 id 앞부분)
chatlog search --kind tool_use rsync                  # 도구 호출에서만 (text, thinking, tool_use, tool_result, meta)
chatlog search --tool bash rsync                      # Bash 도구의 호출과 출력에서만 (대소문자 무시)
```

`--exclude` 는 맞는 세션이 없어도 오류가 아니다. 에이전트가 자기 대화를 늘 빼 두는 데 쓴다 (아래 스킬 절).

### 맞은 곳 둘레 보기: `-w`, `-A` · `-B` · `-C`

`-w <n>` 은 메시지에서 맞은 곳 둘레를 몇 글자 보일지 정한다 (기본 160, `0` 이면 메시지 전체).

```
$ chatlog search -w 30 아카이브
#1 @5  2026-11-01 19:00  claude      /Users/me/dev/app  rsync 옵션 정리
    assistant  `rsync -a` 는 아카이브 모드다.
```

`-A <n>` · `-B <n>` · `-C <n>` 은 grep 처럼 같은 세션에서 뒤 · 앞 · 앞뒤 메시지 n 개를 함께 보인다. 맞은 메시지는 `»`,
겹친 창은 한 덩이로 합치고, 떨어진 덩이 사이에는 `--` 를 둔다. 생각과 끼워 넣은 안내(meta)는 맥락으로 세지 않는다.

```
$ chatlog search -C 1 rsync
#1 @0  2026-11-01 19:00  claude      /Users/me/dev/app  rsync 옵션 정리
» @0     user  rsync 옵션을 알려줘
» @3     assistant(Bash)  {"command":"man rsync | head"}
  @4     tool  line1 line2 line3 line4 line5 line6 line7 line8 line9 line10
» @5     assistant  `rsync -a` 는 아카이브 모드다.
  @6     user  sidechain 질문
```

### OR · NOT · 구절로 찾기

`--fts` 는 낱말을 SQLite 전문 검색 질의로 그대로 넘긴다. 각 항은 세 글자 이상이어야 한다. 칠하는 곳과 자르는 위치도 SQLite 가 맞았다고 표시한 곳을 따른다 (`NOT` 뒤 낱말은 칠하지 않는다).

```sh
chatlog search --fts 'docker NOT compose'
chatlog search --fts 'launchd OR crontab'
chatlog search --fts '"set -euo pipefail"'
```

## 목록 보기

```
$ chatlog ls
    2  bbbb2222  2026-11-05 18:00  claude         2  /Users/me/dev/app  두 번째 세션 ab
    3  comp-1    2026-11-04 19:00  cursor         5  /Users/me/dev/my web  커서 리팩터링
    1  aaaa1111  2026-11-01 19:00  claude         7  /Users/me/dev/app  rsync 옵션 정리
```

칸은 번호, 세션 id 앞부분, 시작 시각, 에이전트, 메시지 수, 프로젝트, 제목이다. 최근 것부터 낸다.

```sh
chatlog ls -n 20                                 # 최근 20개
chatlog ls rsync                                 # 제목이나 프로젝트에 rsync 가 든 것
chatlog ls --agent cursor --project my-app -n 20 # Cursor 앱의 my-app 대화 20개
chatlog ls -r --since 2026-12-01                 # 12월 것을 오래된 것부터
```

`ls <낱말>` 은 제목과 프로젝트만 본다. 대화 내용에서 찾으려면 `search -l`.

## 대화 다시 읽기

```
$ chatlog show 1
rsync 옵션 정리
Claude Code · /Users/me/dev/app · main · claude-test-1
#1  aaaa1111-0000  2026-11-01 19:00 → 19:00  7 messages  @mac-mini

── 2026-11-01 19:00 ────────────────────
> rsync 옵션을 알려줘

⏺ Bash(man rsync | head)
  ⎿  line1
     line2
     line3
     line4
     line5
     line6
     … +4 lines

⏺ `rsync -a` 는 아카이브 모드다.
```

- 세션은 `ls` · `search` 의 번호(`1` 이나 `#1`)나 세션 id 의 앞부분(`aaaa1111`)으로 가리킨다.
- `chatlog show` 만 치면 fzf 로 목록을 열고 미리 보기로 대화를 보여 준다. 고르면 그 대화를 그린다.
- 터미널이면 `less` 로 연다. 그대로 내려면 `--no-pager` (파일로 남길 때: `chatlog show --no-pager 1 > rsync.txt`).

보이는 정도를 바꾸는 옵션:

| 하려는 일 | 옵션 |
|---|---|
| 에이전트의 생각도 보기 | `--thinking` |
| 도구 출력을 끝까지 보기 | `--full` |
| 대화만 (도구 호출·출력 빼기) | `--no-tools` |
| 숨긴 것을 모두 (생각, 끼워 넣은 안내, 서브에이전트, 되감기로 버린 가지, 도구 출력 전체) | `-a` |
| 원본 레코드(JSON)까지 | `--raw` |

답의 마크다운은 터미널에서 그려 보인다. 표는 상자 선으로 잇고 화면이 좁으면 칸 안에서 줄을 바꾸며, 제목·굵게·인라인 코드는 표지(`#`, `**`, `` ` ``)를 지우고 글자 모양으로 바꾼다. 코드 블록은 쓰인 그대로 둔다. 파이프나 파일로 내면 쓰인 그대로 나간다. 터미널에서 원문을 보려면 `--markdown never`, 파일에도 그려 넣으려면 `--markdown always` (너비는 `COLUMNS`).

## 긴 대화의 일부만 읽기

`search` 가 보인 `@seq`(세션 안의 메시지 번호)로 그 둘레만 그린다. `--around <seq>` 는 그 메시지와 앞뒤로 보이는 메시지
`-C <n>` 개씩 (기본 5), `--from` · `--to` 는 seq 범위다 (양끝 포함). `--seq` 는 메시지마다 번호를 왼쪽에 붙인다.

```
$ chatlog show --seq --around 3 -C 1 1
rsync 옵션 정리
Claude Code · /Users/me/dev/app · main · claude-test-1
#1  aaaa1111-0000  2026-11-01 19:00 → 19:00  7 messages  @mac-mini

       ── 2026-11-01 19:00 ────────────────────
@0     > rsync 옵션을 알려줘

@3     ⏺ Bash(man rsync | head)
@4       ⎿  line1
            line2
            line3
            line4
            line5
            line6
            … +4 lines

… 1 later message not in the range
```

- 번호는 숨긴 메시지(생각, meta 등)도 세므로 건너뛴다 (`@1`, `@2` 는 meta 와 생각이다). `-C` 는 보이는 메시지로 센다.
- `--around` 로 가리킨 메시지는 숨기는 것이어도 보이고, 왜 숨기는 것인지 한 줄로 알린다.
- 세션 번호는 대상마다 다르다. `search --live` 로 찾았으면 `show --live` 로 연다.

```sh
chatlog show --from 200 --to 260 --no-tools 42   # 200~260 번 메시지의 대화만
chatlog show --from 400 42                       # 400 번부터 끝까지
```

## 에이전트가 찾게 하기 (jw:chatlog 스킬)

jw 플러그인의 `chatlog` 스킬(`/jw:chatlog`)이 Claude Code 에게 이 도구를 쓰는 순서를 알려 준다. "지난번에 그 얘기 어디서
했지" 같은 질문에 에이전트가 스스로 부른다. 스킬은 읽기 명령(`ls` · `search` · `show` · `info`)만 쓰고, `import` 는 묻고 한다.

에이전트가 따르는 순서는 사람에게도 쓸모가 있다:

```sh
chatlog search --live --exclude "$CLAUDE_CODE_SESSION_ID" -l retry          # 1. 어느 세션인지 (지금 대화는 빼고)
chatlog search --live --session 42 -n 10 -w 200 -C 1 retry                  # 2. 그 세션 안 어디인지
chatlog show --live --seq --around 120 -C 5 42                              # 3. 그 부분만 읽기
```

`$CLAUDE_CODE_SESSION_ID` 는 Claude Code 가 Bash 도구에 넘기는 지금 세션의 id 다 (세션 기록 파일의 이름과 같다).
`chatlog` 자신은 지금 대화가 무엇인지 모른다. 스킬은 이 셸 변수 대신 스킬 본문의 `${CLAUDE_SESSION_ID}` 를 쓴다: Claude Code 가
스킬을 읽힐 때 값으로 바꿔 넣으므로 명령에 값이 그대로 들어간다. 변수가 든 명령은 권한 검사가 미리 확인하지 못해 막힌다.

스킬은 에이전트에게 작은 `-n` · `-w` 로 시작하라고 한다 (기본 50개 · 160글자는 사람이 훑는 값). 정규식, 서브에이전트의 기록,
`chatlog` 이 버린 원본 필드가 필요할 때만 Claude 의 JSONL 을 `grep -rnoE --include='*.jsonl' '.{0,100}<정규식>.{0,100}' <디렉터리>`
로 읽게 한다. 줄 전체를 내는 grep 은 줄마다 도구 출력이 들어 수 MB 가 되기 때문이다.

## import 없이 지금 기록에서 바로 보기

방금 끝낸 대화처럼 아직 import 하지 않은 것을 볼 때는 `--live` 를 붙인다. 에이전트의 기본 위치를 읽는다.

```sh
chatlog search --live rsync
chatlog ls --live -n 10
chatlog show --live            # fzf 로 고르기
```

처음 한 번은 캐시를 만드느라 느리고, 그 뒤로는 바뀐 파일만 다시 읽는다. 보관소와 달리 에이전트가 지운 대화는 보이지 않는다.

## 백업해 둔 기록·외장 디스크의 기록 보기

원본과 같은 모양의 디렉터리면 어디든 `--claude` · `--cursor` · `--cursor-cli` 로 준다. 그 파일은 바꾸지 않는다
(Cursor 의 SQLite 도 사본을 만들어 연다).

```sh
chatlog ls --claude /Volumes/backup/.claude/projects migration
chatlog show --claude /Volumes/backup/.claude/projects 3fa7e2fe
chatlog search --cursor "/Volumes/backup/Library/Application Support/Cursor/User" docker
chatlog search --cursor-cli /Volumes/backup/.cursor/chats docker
```

| 옵션 | 줄 디렉터리 |
|---|---|
| `--claude` | Claude Code 의 `projects` 디렉터리 (프로젝트 하나의 디렉터리나 `.jsonl` 파일 하나도 된다) |
| `--cursor` | Cursor 의 `User` 디렉터리나 그 위 |
| `--cursor-cli` | Cursor CLI 의 `chats` 디렉터리나 그 위 |

`show` 는 머리말에 `from the original files: …` 로 어디서 읽었는지 적는다. 보관소에 넣어 두려면 같은 옵션으로 `import` 한다.

```sh
chatlog import --claude /Volumes/backup/.claude/projects
```

## 지워지기 전에 남기기: 정기 실행

Claude Code 는 30일(`cleanupPeriodDays`)이 지난 세션을 지운다. `chatlog` 는 스스로 돌지 않으므로 cron 에 건다.
`crontab -e` 에:

```
17 * * * * ~/.jongwan/bin/chatlog import -q
```

`-q` 는 잘못된 일이 없으면 아무것도 내지 않는다. import 마다 보관소를 백업해 두려면 `import -q --backup`
(보관소 옆 `backups/` 에 최근 10개). 하루 한 번이면 충분하다.

## 보관소를 백업하고 되살리기

원본이 지워진 대화는 보관소에만 있다. 보관소 파일을 잃지 않게 다른 곳에 사본을 둔다.

```sh
chatlog backup                                              # 보관소 옆 backups/ 에, 최근 10개만
chatlog backup --to ~/Dropbox/chatlog-backups --keep 30     # 동기화 폴더에, 최근 30개
```

```
chatlog: backed up /Users/me/.local/share/chatlog/chatlog.db → /Users/me/.local/share/chatlog/backups/chatlog-20261209-134934.db (0.1 MB)
```

- import 가 도는 중이어도 깨지지 않은 사본이 나온다 (`cp` 는 그렇지 않다).
- 보관소 파일 자체를 Dropbox · iCloud Drive 에 두지 말고, 백업을 `--to` 로 거기에 둔다.

### 되살리기

백업은 그 자체로 보관소다. 되살리지 않고 바로 읽어도 된다.

```sh
chatlog ls --db ~/Dropbox/chatlog-backups/chatlog-20261209-134934.db
```

**백업에만 있는 것을 지금 보관소에 되찾기**: `merge` 로 합친다. 지금 보관소에서 아무것도 지우지 않고, 백업에만 있는 세션과
다른 판을 더한다 (아래 [두 보관소 합치기](#두-보관소-합치기)).

```sh
chatlog merge --dry-run ~/Dropbox/chatlog-backups/chatlog-20261201-090000.db   # 무엇을 더할지 세기만
chatlog merge ~/Dropbox/chatlog-backups/chatlog-20261201-090000.db
```

```
chatlog: backed up /Users/me/.local/share/chatlog/chatlog.db → /Users/me/.local/share/chatlog/backups/chatlog-20261210-003730.db (0.1 MB)
chatlog: /Users/me/Dropbox/chatlog-backups/chatlog-20261201-090000.db: 1 new, 0 extended, 0 diverged and kept as an old version, 0 old versions added, 1 unchanged → /Users/me/.local/share/chatlog/chatlog.db
```

**보관소를 백업한 때로 통째로 되돌리기** (보관소 파일이 망가졌을 때): 보관소 자리에 복사한다.

1. 그동안 `import` 가 돌지 않게 한다 (정기 실행을 걸어 두었으면 그 시간을 피한다).
2. 보관소 옆에 `chatlog.db-journal` 이 있으면 치운다. 쓰다가 끊긴 흔적인데, 남아 있으면 SQLite 가 새로 복사한 파일에
   옛 파일의 되돌리기를 덮어써 망가뜨린다.
3. 지금 보관소는 덮어쓰지 말고 옆으로 옮겨 둔다.

```sh
mv ~/.local/share/chatlog/chatlog.db ~/.local/share/chatlog/chatlog.db.old
cp ~/Dropbox/chatlog-backups/chatlog-20261209-134934.db ~/.local/share/chatlog/chatlog.db
chatlog import      # 백업 뒤의 대화 가운데 원본이 남은 것을 다시 넣는다
```

옛 파일에서 건질 것이 있으면 `chatlog merge ~/.local/share/chatlog/chatlog.db.old` 로 합친다.

### 두 보관소 합치기

`merge` 는 다른 보관소를 `--db` 의 보관소 (기본: 이 맥의 보관소) 에 합친다. 대상이 없으면 새로 만든다.

```sh
chatlog merge /Volumes/usb/chatlog.db                          # 옛 맥의 보관소를 이 맥의 것에
chatlog merge --db both.db mac-mini.db macbook.db             # 두 보관소를 새 파일 하나로
```

세션은 에이전트와 세션 id 로 맞춘다. `#번호` 는 보관소마다 따로라, 합친 뒤에는 번호가 달라질 수 있다. 지우는 일은 없다.

| 합칠 보관소의 세션 | 하는 일 |
|---|---|
| 대상에 없다 | 옛 버전까지 가져온다 |
| 같거나, 대상의 것의 앞부분이다 | 그대로 둔다 |
| 대상의 것이 그 앞부분이다 (그 뒤로 이어졌다) | 그것으로 바꾼다. 잃는 것이 없다. 다만 대상이 그 판을 옛 버전으로 가졌으면 (Cursor 체크포인트처럼 잘라 낸 대화) 그대로 둔다 |
| 그 밖에 다르다 (고쳐지거나 되감겼다) | 옛 버전으로 더하고, 지금 판은 대상의 것을 둔다 |
| 옛 버전 | 같은 메시지가 대상에 없을 때만 더한다 |

- 거듭 합쳐도 더하는 것이 없다. 어느 쪽이 나중 판이어도 결과가 같다 (갈라진 경우 지금 판만 대상의 것).
- 합칠 보관소는 읽기만 한다. 옛 모양이면 임시 사본을 올려 읽는다.
- 합치기 전에 대상을 `backups/` 로 백업한다. 이때는 오래된 백업을 지우지 않는다 (합칠 파일이 거기 있을 수 있다). 쌓이면 `chatlog backup --keep <n>` 으로 정리한다.
  `--dry-run` 은 백업도 바꾸기도 하지 않고 수만 센다.
- 잘라 낸 대화를 가리는 것은 대상에 그 옛 버전이 있을 때뿐이다. 잘라 낸 뒤에 새로 만든 보관소에 그 전 백업을 합치면 긴 판이 지금 판이 된다.
- 디스크: 합칠 보관소마다 임시 사본을 하나씩, 대상의 백업을 하나 만든다 (`--dry-run` 은 대상의 사본). 250MB 보관소면 잠깐 500MB 쯤 더 쓴다.
- 세션을 어디서 읽었는지와 원본이 사라졌는지는 대상의 것을 남긴다. 이 맥의 `import` 가 원본과 맞출 때 쓰는 값이다.

## 여러 맥의 기록을 한 곳에서 보기 (chatlog-mirror)

`chatlog-mirror` 는 이 맥의 원본 파일을 클라우드 드라이브 같은 폴더에 같은 모양으로 복제한다. 다른 맥에서는 그 폴더를 원본처럼 읽는다.

1. 기록을 내보낼 맥마다 복제한다. 맥마다 폴더를 따로 둔다 (같은 폴더면 같은 이름의 파일을 서로 덮어쓴다).

   ```sh
   export CHATLOG_MIRROR="$HOME/Library/Mobile Documents/com~apple~CloudDocs/chatlog-mirror/mac-mini"
   chatlog-mirror -n        # 무엇을 복사할지 먼저 보기
   chatlog-mirror
   ```

   ```
   chatlog-mirror: copied claude -Users-me-dev-app/aaaa1111-0000.jsonl
   chatlog-mirror: claude: 3 copied, 0 unchanged session files
   chatlog-mirror: copied cursor chats
   chatlog-mirror: cursor: chats copied, workspaces 1 copied, 0 unchanged
   ```

   복제본 위의 디렉터리(`…/chatlog-mirror`)는 미리 있어야 한다 (연결하지 않은 드라이브에 새로 만들지 않으려고). 바뀐 것만 복사하고,
   원본에서 지워진 파일도 복제본에서는 지우지 않는다. 정기적으로 돌리려면 crontab 에
   `23 * * * * ~/.jongwan/bin/chatlog-mirror -q` 를 넣는다 (`CHATLOG_MIRROR` 대신 경로를 인자로 적는다. cron 은 셸 설정을 읽지 않는다).

2. 다른 맥에서 복제본을 읽는다.

   ```sh
   m="$HOME/Library/Mobile Documents/com~apple~CloudDocs/chatlog-mirror/mac-mini"
   chatlog ls --claude "$m/claude/projects" --cursor "$m/cursor" --cursor-cli "$m/cursor-cli"
   chatlog search --claude "$m/claude/projects" --cursor "$m/cursor" --cursor-cli "$m/cursor-cli" docker
   ```

3. 그 맥의 보관소에 모아 두려면 같은 옵션으로 import 한다. 그 뒤로는 옵션 없이 이 맥의 것과 함께 찾는다.

   ```sh
   chatlog import --claude "$m/claude/projects" --cursor "$m/cursor" --cursor-cli "$m/cursor-cli"
   ```

   이렇게 가져온 세션의 `host` 칸은 import 한 맥의 이름이다. 어느 맥의 대화인지는 프로젝트 경로로 가린다.

클라우드 드라이브의 폴더는 "다운로드 유지"(iCloud) · "항상 이 장치에 유지"(OneDrive) 로 둔다. 아니면 읽을 때 자리표시자 파일일 수 있다.

## 보관소를 다른 컴퓨터로 옮기기

보관소는 파일 하나다. import 가 돌지 않을 때 복사하면 된다.

```sh
cp ~/.local/share/chatlog/chatlog.db /Volumes/usb/                 # 옛 맥에서
cp /Volumes/usb/chatlog.db ~/.local/share/chatlog/chatlog.db       # 새 맥에서
chatlog import                                                     # 새 맥의 기록을 이어서 넣는다
```

옮기지 않고 그 파일을 바로 읽어도 된다: `chatlog ls --db /Volumes/usb/chatlog.db`. 새 맥에 이미 보관소가 있으면 복사하지 말고
합친다: `chatlog merge /Volumes/usb/chatlog.db` ([두 보관소 합치기](#두-보관소-합치기)).

## Cursor 에서 고치거나 되돌린 대화의 옛 모습 보기

Cursor 에서 앞 메시지를 고치거나 체크포인트로 되돌리면 뒤의 대화가 사라진다. 보관소는 다시 import 할 때 사라질 내용을 옛 버전으로 남긴다.
`ls` 는 그런 세션에 `[1 old]` 같은 표시를 붙인다.

```sh
chatlog show --history 42       # 옛 버전 목록
chatlog show --old 1 42         # 옛 버전 1 을 그린다
```

옛 버전은 `search` 로 찾지 못한다. Claude Code 에서 되감기(Esc Esc)한 대화는 옛 버전이 아니라 같은 세션 안의 가지로 남는다.
`show -a` 로 버려진 가지까지 본다.

## 에이전트가 지운 세션 확인하고 정리하기

원본이 사라진 세션은 보관소에 남고, import 가 표시를 붙인다.

```
$ chatlog import
chatlog: 0 new, 0 updated, 1 unchanged, 1 empty skipped, 1 gone from the source → …/chatlog.db
$ chatlog ls --gone
    2  bbbb2222  2026-11-05 18:00  claude         2  /Users/me/dev/app  두 번째 세션 ab  [gone]
```

지우는 것은 손으로만 한다. 먼저 무엇이 지워질지 본다.

```sh
chatlog rm --gone --dry-run     # 보이기만
chatlog rm --gone               # 묻고 지운다
chatlog rm 2 5                  # 골라서 지운다
sqlite3 ~/.local/share/chatlog/chatlog.db VACUUM   # 파일 크기를 줄이려면
```

외장 디스크를 빼 두었거나 디렉터리가 없을 때는 사라진 것으로 표시하지 않는다.

## 스크립트에서 쓰기

`--porcelain` 은 색 없는 탭 구분 줄을 낸다. 시각은 UTC ISO 8601 이다.

```
$ chatlog ls --porcelain
2	claude	bbbb2222-0000	2026-11-05T09:00:00.000Z	2026-11-05T09:00:01.000Z	mac-mini	/Users/me/dev/app	2	두 번째 세션 ab		0
```

칸: 번호, 에이전트, 세션 id, 시작, 끝, 호스트, 프로젝트, 메시지 수, 제목, 원본이 사라진 때, 옛 버전 수.
`search --porcelain` 은 세션 번호, 메시지 번호, 시각, 역할, 한 줄로 편 글이다 (글은 `-w` 대로 자른다. 기본 200 글자).
`-A` · `-B` · `-C` 를 주면 여섯째 칸이 `hit` 나 `context` 이고, 줄은 세션별로 묶여 나온다 (세션마다 처음 나온 결과의 순서).

```
$ chatlog search --porcelain -B 1 아카이브
1	4	2026-11-01T10:00:03.000Z	tool	line1 line2 line3 line4 line5 line6 line7 line8 line9 line10	context
1	5	2026-11-01T10:00:04.000Z	assistant	`rsync -a` 는 아카이브 모드다.	hit
```

```sh
# 프로젝트별 세션 수
chatlog ls --porcelain | cut -f7 | sort | uniq -c | sort -rn
# 12월 대화를 세션 번호로 하나씩 텍스트 파일로 남기기
chatlog ls --porcelain --since 2026-12-01 | cut -f1 | while read -r n; do chatlog show --no-pager --color never "$n" > "chat-$n.txt"; done
```

더 자유로운 질문은 보관소를 `sqlite3` 로 바로 묻는다 (표: `sessions`, `messages`. 자세한 칸은 [chatlog.md](chatlog.md) 의 "DB").

```sh
sqlite3 ~/.local/share/chatlog/chatlog.db 'select agent, count(*) from sessions group by 1'
sqlite3 ~/.local/share/chatlog/chatlog.db \
  "select tool_name, count(*) from messages where kind = 'tool_use' group by 1 order by 2 desc limit 10"
```

## 이상할 때

| 증상 | 할 일 |
|---|---|
| Cursor 에서 고친 대화가 보관소에 반영되지 않는다 | 말풍선 수와 수정 시각이 그대로면 바뀐 것을 모른다. `chatlog import --force` |
| `--live` · `--claude` 결과가 이상하다, chatlog 를 고친 뒤 옛 결과가 나온다 | 캐시는 원본이 그대로면 다시 읽지 않는다. `rm -r ~/.cache/chatlog` 뒤 다시 (지워도 되는 파일이다) |
| `--db names an archive; … Give one or the other` | 보관소(`--db`)와 원본 옵션을 함께 줬다. 하나만 준다 |
| `chatlog-mirror: … does not exist (is the drive mounted?)` | 복제본 위 디렉터리가 없다. 클라우드 드라이브·외장 디스크가 연결됐는지 보고, 처음이면 그 디렉터리를 만든다 |
| 무엇을 읽고 있는지 모르겠다 | `chatlog info` (원본을 읽으면 `--live` 등을 같이 줘서 원본과 캐시 경로를 본다) |
