# decaffeinate: 켜져 있는 caffeinate 를 보고 끄는 도구

켜져 있는 `caffeinate` 를 보여 주고, 각각 누가 띄웠는지 가리고, 고른 것을 끄는 명령 하나 (macOS).
명령은 `home/dot_jongwan/bin/executable_decaffeinate` → `~/.jongwan/bin/decaffeinate`.

2026-12-08 에 설계하고 구현했다. 이 문서가 설계의 명세다. 사용법의 원본은 man 페이지다
(`home/dot_jongwan/share/man/man1/decaffeinate.1`, 한국어판 `…/ko.UTF-8/man1/decaffeinate.1`).

## 왜 만드나

`caffeinate` 는 띄운 곳을 잊기 쉽다. 터미널에서 `&` 로 띄우고 그 터미널을 닫은 것, 에이전트(Claude Code 등)나 스크립트가 띄우고
끄지 않은 것이 남는다. 지금 있는 방법은 둘 다 모자라다.

- `pkill caffeinate` · `killall caffeinate`: 누가 띄운 것이든 모두 끈다.
- `pgrep` + `ps` + `kill`: 누가 띄웠는지 보려면 부모 pid 를 다시 `ps` 로 찾아야 하고, `caffeinate <명령>` 이 감싼 명령은
  따로 봐야 한다.

같은 일을 하는 CLI 는 찾지 못했다. `fkill` 은 범용이라 이름으로 고를 수는 있지만 띄운 쪽을 보여 주지 않는다.

## 정한 것

| 결정 | 근거 |
|---|---|
| 이름은 `decaffeinate` | 사용자 결정 |
| 할 일을 주지 않으면 터미널에서는 고르는 화면(`-i`), 아니면 목록(`-l`) | 사용자 결정 |
| 할 일(`-l`, `-i`, `-k`, `--all`, pid) 과 조건(`--by`, `--tty`, `--older-than`) 을 나누어 조합한다 | 제안을 그대로 받음 |
| `-k` 는 조건이 하나는 있어야 한다. 모두 끄는 것은 `--all` 로만 | 제안을 그대로 받음. 조건을 빠뜨려 모두 꺼지는 일을 막는다 |
| 사용자가 말한 `--user` 는 `--by` 로 한다 | 제안을 그대로 받음. `pkill -u` · `ps -u` 의 user 는 OS 계정이라 헷갈린다 |
| 띄운 쪽은 **직접 부모**만 보고 정한다 (셸이면 `shell`, pid 1 이면 `orphan`, 아니면 부모 이름) | 제안을 그대로 받음 |
| 감싼 명령은 기본으로 끄지 않는다. `--with-target` 이면 끈다. `-w` 대상은 끄지 않는다 | 제안을 그대로 받음. 목적은 잠자기 방지를 푸는 것이다 |
| 시그널은 SIGTERM 하나, `--signal` 은 없다 | 제안을 그대로 받음. caffeinate 는 TERM 으로 단언을 풀고 끝난다 |
| JSON 출력은 없다. 스크립트용은 `-q` (pid 만) | 제안을 그대로 받음. 읽는 곳이 없는 `--json` 을 걷어 낸 흐름(wtr, git-shelf)과 같게 |
| 목록 끝에 caffeinate 말고 잠자기를 막는 프로세스를 알린다 (`pmset -g assertions`) | 제안을 그대로 받음. 진짜 질문은 "왜 안 잠드나" 다 |

"제안을 그대로 받음" 은 사용자가 따로 답하지 않고 진행을 승인한 항목이다. 바꾸려면 여기를 고친다.

설계 때 제안에 없던 것을 구현하며 더한 것:

- `--by tool`: 셸도 고아도 아닌 것 모두. "내가 띄운 것 / 도구가 띄운 것" 이라는 처음 요구를 그대로 옮긴 값이다.
- `--by` 는 여러 번 줄 수 있고, 그중 하나만 맞으면 된다 (`--by claude --by orphan`). 다른 조건끼리는 모두 맞아야 한다.
- 묶은 짧은 옵션 (`-kn`).

## 명령

```
decaffeinate [<조건>] [-l | -i | -k | --all] [-n] [-q] [--with-target]
decaffeinate [-n] [-q] [--with-target] <pid>...
```

| 할 일 | 동작 |
|---|---|
| (없음) | 터미널(표준 입력과 출력이 모두 터미널)이면 `-i`, 아니면 `-l` |
| `-l, --list` | 표. 터미널이면 끝에 요약과 다른 잠자기 방지 프로세스 |
| `-i, --interactive` | 여러 개 골라 끈다. fzf (Tab, Ctrl-A, 미리보기), 없으면 번호 메뉴 (`1 3-4`, `a`) |
| `-k, --kill` | 조건에 맞는 것을 모두 끈다 |
| `--all` | 모두 끈다. 조건을 받지 않는다 |
| `<pid>...` | 이것들을 끈다. 하나라도 caffeinate 가 아니면 아무것도 끄지 않는다 |

| 조건 | 의미 |
|---|---|
| `--by <누가>` | `shell`, `orphan`, `tool`, 또는 부모 이름 (대소문자 무시) |
| `--tty <tty>` | 띄운 터미널. `/dev/` 는 떼고 본다. `.` 은 지금 터미널 |
| `--older-than <시간>` | 그보다 오래 켜진 것. `90s`, `30m`, `1h30m`, `2d`. 숫자만이면 초 |

| 옵션 | 의미 |
|---|---|
| `-n, --dry-run` | 끌 것을 보여 주기만. 끌 때만 (목록에 주면 2) |
| `-q, --quiet` | 목록: pid 만. 끌 때: 출력 없이 |
| `--with-target` | 감싼 명령(자식)도 끈다. 끌 때만 |

종료 코드: 0 성공, 1 맞는 것 없음 · 끄지 못한 것 있음 (`pkill` 과 같다), 2 사용법 오류 · macOS 아님, 130 취소.
이미 끝나 있던 것은 끈 것으로 친다.

## 판정

**자료**: `ps -A -o pid=,ppid=,tty=,etime=,args=` 와 `ps -A -o pid=,ucomm=` 두 번. 이름(`ucomm`)이 `caffeinate` 인 것이 대상이다.
부모 이름, 감싼 명령(자식), `-w` 대상의 이름을 같은 표에서 찾으므로 `pgrep` 은 쓰지 않는다.
두 호출 사이에 프로세스가 생기고 사라질 수 있어 줄 순서를 믿지 않고 pid 로 잇는다.

**띄운 쪽(BY)**: 직접 부모가 pid 1 이면 `orphan`, 셸(`sh bash zsh fish dash ksh mksh tcsh csh nu xonsh elvish pwsh`)이면 `shell`,
아니면 그 이름. 부모를 찾지 못하면 `unknown`. 계보 전체는 고르는 화면의 미리보기에만 나온다.
조상까지 올라가 판정하지 않는 까닭: 터미널에서 띄운 Claude Code 가 띄운 caffeinate 는 `claude` 로 보여야
"에이전트가 남긴 것" 을 가릴 수 있다.

**막는 것(PREVENTS)**: 인자를 caffeinate 의 getopt(`disumt:w:`)대로 읽는다. 처음 나온 옵션 아닌 말에서 멈추고 그 뒤가 감싼 명령이다.
`-d` display, `-i` idle, `-s` system, `-m` disk, `-u` user. 단언 플래그가 없으면 idle (caffeinate 의 기본).

**대상(TARGET)**: 감싼 명령과 그 자식 pid, `-w` 의 pid 와 이름 (없으면 `gone`), `-t` 의 남은 시간.

**다른 잠자기 방지**: `pmset -g assertions` 의 `pid N(이름): … Prevent…` 줄에서 이름을 모은다 (`NoIdleSleep`, `NoDisplaySleep`
옛 이름도). caffeinate 자신과 `UserIsActive` 같은 다른 종류는 뺀다.

## 테스트

`test/decaffeinate/run`. macOS 가 아니어도 돈다.

- `ps` · `uname` · `pmset` · `tty` · `fzf` 를 PATH 앞의 가짜로 바꾼다. 가짜 `ps` 는 `-A` 호출에 표 파일을 내고,
  그 밖의 호출(끄지 못했을 때 아직 있는지 보는 `ps -p`)은 진짜 `ps` 에 넘긴다.
- 표의 caffeinate 와 감싼 명령의 pid 는 테스트가 띄운 진짜 `sleep` 이다. 그래서 무엇이 꺼졌는지를 진짜 프로세스로 본다.
  `sleep` 은 두 번 fork 해 init 밑에 붙인다 (좀비로 남으면 `kill -0` 이 살아 있다고 답한다).
- 고르는 화면은 `python3` 로 만든 가상 터미널 안에서 돌리고, 번호 메뉴의 답은 그 터미널에 친다. `script(1)` 은 macOS 판과
  Linux 판의 옵션과 입력 처리가 달라 쓰지 않는다.
- 옵션이 짧은 사용법 두 벌과 man 페이지 두 벌에 모두 있는지, 두 man 판의 절 수가 같은지 본다.

## 확인하지 못한 것

구현과 테스트는 Linux 컨테이너에서 했다. macOS 에서 직접 보지 못한 것:

- macOS `ps` 의 `ucomm` · `tty` · `etime` 출력 모양 (테스트의 가짜 표는 문서에 적힌 형식을 따랐다)
- `pmset -g assertions` 의 실제 줄 모양 (macOS 버전마다 단언 이름이 조금씩 다르다)
- fzf 의 머리말이 표의 칸과 맞게 정렬되는지
- `/bin/bash` 3.2 에서 도는지 (3.2 에 없는 기능은 쓰지 않았지만 돌려 보지는 않았다)
