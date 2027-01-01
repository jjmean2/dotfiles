# 저장소 규칙

이 저장소에 파일을 더하거나 옮길 때 따르는 규칙이다. 머신마다 무엇을 까는지는 [`machines.md`](machines.md),
개발 도구를 어느 범위에 둘지는 [`tool-scope.md`](tool-scope.md) 에 따로 있다.

## 플랫폼 전용 파일

`.zshrc` → `.zshrc.darwin` / `.zshrc.linux` 처럼 이름에 OS 토큰을 붙이면,
`home/.chezmoiignore` 가 다른 OS 의 파일을 설치하지 않는다. 기본 파일이 런타임에 해당 OS 파일과
`.local` 파일을 찾아 불러온다. 실행할 내용이 없는 플랫폼 파일은 만들지 않는다.

## 머신별 기능

머신마다 설치 여부가 다른 것은 `packages.yaml` 의 `packages.features.<이름>` 에 블록 하나
(기본값 `tier`, 패키지 묶음, 꺼진 머신에서 뺄 설정 경로)로 선언한다. 머신의 `chezmoi.toml` 에는 등급(`minimal`)과
기본값과 다르게 둘 스위치만 적는다. 지금 있는 기능: `ide`, `dev`, `credentials`, `karabiner`. 켜지는 규칙과 기능을
더하는 방법은 [`machines.md`](machines.md) 한 곳에 있다. 공용 설정 파일 안에서 선택 도구를 부르는 부분은
템플릿이 아니라 실행 시점의 `command -v` 확인으로 처리한다. 기능을 꺼도 설치된 앱과 이미 배포된 설정 파일은 지우지 않는다
(관리만 멈춘다). 필요하면 `brew uninstall --cask <이름>` 과 설정 디렉터리 삭제를 손으로 한다.

## 도구의 범위

다른 머신에서도 똑같이 필요한 도구만 dotfiles 에 넣는다. 한 머신에서만 쓰면 머신 전용 파일
(`mise use -g` → `~/.config/mise/config.toml`, `~/.config/nvim/lua/plugins/local-*.lua`), 한 프로젝트에서만 쓰면
그 프로젝트의 `mise.local.toml` + `.lazy.lua` (`.git/info/exclude` 로 무시) 에 둔다. 범위별 절차와 예시는
[`tool-scope.md`](tool-scope.md).

## 로컬 오버라이드

`*.local` 파일은 gitignore 대상이며 chezmoi 가 관리하지 않는다. 머신별 설정은 여기에 둔다.

## 셸 설정

`home/dot_config/shell/` → `~/.config/shell/`.

`profile.sh`(로그인)와 `rc.sh`(대화형)는 다른 것이 기대는
뼈대만 순서대로 갖는다 (기본 PATH → brew → mise, 프롬프트·키·완성 시스템). 나머지는 파일 하나에 하나씩 둔다.

| 디렉터리 | 내용 | 읽히는 때 |
|---|---|---|
| `profile.d/<도구>.sh` | 도구 하나의 환경 (PATH 한 줄, 환경변수) | 로그인 셸. brew·mise 뒤, 개인 도구 PATH 앞 |
| `rc.d/<도구>.sh` | 도구 하나의 대화형 초기화 (fzf, zoxide 등) | 대화형 셸. 프롬프트와 완성 시스템이 준비된 뒤 |
| `plugins.zsh` | zsh 플러그인. 서로 순서가 있어 파일 하나에 순서대로 적는다 ([`zsh-plugins.md`](zsh-plugins.md)) | zsh 대화형 셸. `rc.d/` 다음 |
| `terminal/<터미널>.<셸>` | 터미널 하나의 셸 통합 (iTerm2, 그리고 tmux·nvim `:terminal` 이 함께 쓰는 `osc133.zsh` / `osc133.bash`) | 대화형 셸. 맨 나중 |
| `functions.d/` | 함수 모음 | 대화형 셸. 프롬프트보다 앞 |

각 파일은 자기 조건(도구가 깔렸는지, 그 터미널 안인지)을 스스로 확인하므로 없는 머신에서는 아무 일도 하지 않는다.
확장자가 셸을 가린다 (`.sh` 는 zsh·bash 모두, `.zsh` / `.bash` 는 그 셸만). zsh 완성을 등록하는 스크립트(`compdef` 를
부르는 것)는 `profile.d` 가 아니라 `rc.d/` 에 둔다. 완성 시스템보다 먼저 읽히면 스스로 compinit 을 돌리는
것이 있다 (bun 의 `_bun`. `rc.d/bun.zsh` 머리말). 이 머신에만 필요한 것은 같은 디렉터리에
관리 밖 파일 `<이름>.local.sh` 로 둔다. 이름에 `.local.` 이 든 파일은 그 디렉터리의 관리 파일을 다 읽은 뒤에 읽히므로,
도구 파일이 만든 변수를 쓸 수 있고 PATH·키 바인딩·alias 에서 항상 이긴다.
그 안에서는 이름순으로 읽히고, 조각끼리는 순서에 기대지 않는 것이 원칙이다.
PATH 는 나중에 읽힌 것이 이기므로 같은 이름의 명령을 내놓는 도구끼리만 숫자 접두로 먼저 세운다 (지금은
`profile.d/10-swiftly.sh` 하나: swiftly 의 clang 이 llvm 의 것을 가리지 않게). 맨 끝이어야 하는 것(SDKMAN)은
디렉터리가 아니라 `rc.sh` 끝에 둔다. 읽는 규칙은 `load-dir.sh` 머리말.

## 초기값만 제공하는 파일

`create_` 접두사(빈 파일은 `create_empty_`). 대상에 파일이 없을 때만 만들고 이후에는 건드리지 않는다.
(예: `git config --global` 이 기록하는 `~/.config/git/config`)

## 개인 도구

`home/dot_jongwan/bin/` → `~/.jongwan/bin/`. 저장소 밖에서 넣은 도구와 섞여 있어도 chezmoi 는 관리하는 파일만 건드린다.

가끔, 특수한 상황에서만 쓰는 스크립트(폰트 검사, 깨진 바이트 복원 등)는 PATH 밖의 도구 상자
`home/dot_jongwan/toolbox/` → `~/.jongwan/toolbox/` 에 두고 셸 함수 `tb` 로 찾아 쓴다 (`shell/functions.d/tb.sh`).
더하는 규칙(이름의 분야 접두, `# tb:` 설명 줄, 파일 안의 의존성)은 그 디렉터리의 `README.md`.

man 페이지는 `home/dot_jongwan/share/man/man1/` → `~/.jongwan/share/man/man1/`. `man` 이 PATH 의 `X/bin` 마다 `X/share/man` 을
찾으므로 MANPATH 설정이 없어도 된다. `git-<이름>` 도구는 man 페이지가 있어야 `git <이름> --help` 가 된다 (git 이 `--help` 를
명령에 넘기지 않고 man 페이지를 연다. `-h` 와 다른 인자 뒤의 `--help` 는 넘긴다).

도움말은 `git help` 의 꼴이다: `-h` 는 짧은 사용법, `--help` 는 man 페이지. 둘 다 영어판과 한국어판이 있다
(man 은 `man1/<이름>.1` 과 `ko.UTF-8/man1/<이름>.1`). 명령은 `LC_ALL` → `LC_MESSAGES` → `LANG` 가운데 처음 값이 있는 것이
`ko` 로 시작하면 한국어를 내고, man 페이지는 그 판의 파일을 `man` 에 넘긴다. git 이 가로채는 `git <이름> --help` 와 직접 부른
`man <이름>` 은 `man` 의 규칙(macOS: `LANG`, 없으면 `LC_CTYPE`)을 따르고, macOS 의 `man` 은 `ko_*` 로캘에서 `ko.UTF-8` 을 찾는다.
번역은 도움말만이고 알림과 출력은 영어다. 이 꼴인 도구: `wtr`, `git-shelf`, `git-merged`, `decaffeinate`, `chatlog`, `chatlog-mirror`, `figma-url`.

`impact-docs` 는 여기 있지 않고 Claude Code 플러그인 `lean-agent` 의 `bin/` 에 있다 (스킬도 부르고, 플러그인을 저장소로 떼어 낼 때
같이 간다). `home/dot_jongwan/bin/symlink_impact-docs.tmpl` 이 그 파일로 심볼릭 링크만 건다.

테스트는 `test/<이름>/run`, 플러그인의 것은 `claude-plugins/<이름>/test/run` 이다. `test/all` 이 모두 돌리고 요약한다 (일부만:
`test/all wtr`). `test/lint` 는 셸 문법과 shellcheck 의 error 를 본다. PR 과 main 에서는 GitHub Actions 가 둘 다 macOS 에서 돌린다
(`.github/workflows/ci.yml`). 화면과 키 동작은 보지 못하므로 손으로 확인한다.

`git-shelf` 는 브랜치를 `refs/archive/<날짜>/<브랜치>` 에 보관하고 되살리는 명령이다 (`git shelf add | ls | restore | drop`.
man 페이지와 `test/git-shelf/run` 이 있다). 다른 도구는 이것을 이름으로 부르고 `--porcelain` 출력만 읽는다.

`git-merged` 도 이름으로 불린다: `wtr` 가 `git merged --porcelain <이름…>` 을, tmux-dev 의 워크트리 피커가 `git merged --fetch` 를
부른다. source 해서 함수로 쓰는 꼴은 쓰는 곳이 없어 없앴다 (2026-12-07 까지 tmux-dev 의 피커가 그렇게 썼다).
테스트는 `test/git-merged/run`.

`wtr` 는 워크트리 도구다 (`docs/wtr.md`. `test/wtr/run`). tmux-dev 의 워크트리 피커와 jw 플러그인의 handoff 가 이름으로 부르고
`--porcelain` 출력만 읽는다 (JSON 출력은 읽는 곳이 없어 없앴다). 없으면 대신 하지 않고 멈춘다.

`decaffeinate` 는 켜져 있는 `caffeinate` 를 보여 주고 골라 끄는 macOS 전용 명령이다 (`docs/decaffeinate.md`. `test/decaffeinate/run`).
다른 OS 에도 배포되지만 `-h` · `--help` 만 되고 나머지는 알리고 멈춘다.

`chatlog` 는 Claude Code · Cursor 의 대화 기록을 SQLite 파일 하나에 모아 두고 찾고 그려 보는 명령이다 (`docs/chatlog.md`.
`test/chatlog/run`). 파이썬 표준 라이브러리만 쓰고 macOS 의 `/usr/bin/python3` (3.9) 에서 돈다.

`chatlog-mirror` 는 Claude Code · Cursor 의 대화 기록 원본을 폴더 하나(클라우드 드라이브 등)에 같은 모양으로 복제하는 명령이다
(`docs/chatlog-mirror.md`. `test/chatlog-mirror/run`). 파이썬 표준 라이브러리만 쓰고 macOS 의 `/usr/bin/python3` (3.9) 에서 돈다.

`figma-url` 은 Figma 의 식별자(file key, node id)나 URL 을 열 수 있는 깨끗한 URL 로 바꾸는 명령이다 (`test/figma-url/run`).
에이전트가 가리킨 node 를 브라우저(`-o`)나 Figma 앱(`-o -s figma`)으로 열거나, 앱에서 열리는 링크(`-s figma`)를 만드는 데 쓴다. 네트워크와 토큰을 쓰지 않고 글자만 바꾼다.
위치 인자는 열 것(node id 나 URL)이고 파일은 `-f` 나 `FIGMA_FILE` 로 정한다. 자주 쓰는 파일은 `~/.config/figma-url/files` 에
이름을 붙여 두고 `@이름` 으로 부른다. 그 파일과 `FIGMA_FILE` 의 값은 머신·프로젝트마다 손으로 정하고 이 저장소에 넣지 않는다
(공개 저장소다).
Figma 가 URL 을 어떻게 바로잡는지 실측한 것과 못 한 것은 스크립트 머리말과 man 페이지의 참고 절에 있다.

`agent-state` 는 이 꼴이 아니다 (`docs/agent-state.md`). PATH 에 건 명령이 없고, 다른 도구가 기대는 계약은 명령이 아니라 tmux 패널
옵션(`@agent_*`)이다: 쓰는 쪽은 Claude Code 플러그인(`claude-plugins/agent-state`. 그 `bin/agent-state` 는 훅이 부르고 Claude 세션
안에서만 PATH 에 있다), 설치 점검은 tmux 어댑터의 하위 명령이다 (`~/.config/tmux/plugins/agent-state/agent-state.tmux status`).
resurrect 처럼 그 상태가 필요한 도구는 명령을 부르지 않고 패널 옵션을 tmux 에 직접 묻는다. 테스트는 둘이다: 훅의 번역은
`claude-plugins/agent-state/test/run`, tmux 쪽(패널 옵션 · `gc` · resurrect 의 `agent` 줄 · 어댑터)은 `test/agent-state/run`.
