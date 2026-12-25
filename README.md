# dotfiles

[chezmoi](https://www.chezmoi.io/) 로 관리하는 개인 개발 환경 설정 저장소.

## 디렉토리 구조

| 경로 | 내용 |
|---|---|
| `home/` | chezmoi 소스 상태 (`.chezmoiroot` 로 지정). 홈 디렉토리에 배포된다 |
| `home/.chezmoidata/packages.yaml` | 설치 패키지 목록 (필수 / OS 별 / 머신별 기능) |
| `home/.chezmoiscripts/` | 패키지/도구 설치 스크립트. `run_onchange_` 라서 내용이 바뀔 때만 다시 실행된다 |
| `docos/<project>/docker-compose.yml` | 로컬에서 띄우는 docker compose 서비스. `doco <project> up` 으로 실행 |
| `snippets/` | 기억해 두고 싶은 코드 스니펫 |
| `claude-plugins/` | 개인 Claude Code 플러그인. 루트의 `.claude-plugin/marketplace.json` 이 이 저장소를 마켓플레이스로 만든다 (`claude plugin marketplace add jjmean2/dotfiles`, 마켓플레이스 이름 `justwonder`). 작업 스킬 모음 `jw`, 에이전트 진행 상태 기록·알림 `agent-state`, 탐색과 수정을 나눠 토큰을 줄이는 영향 분석 흐름 `lean-agent` |
| `docs/` | 설계·운영 문서 (아래 "문서") |
| `jw-ephemeral` | 내 계정으로 접속한 서버에 sudo 없이 깔았다가 되돌리는 래퍼 ([`docs/machines.md`](docs/machines.md)) |
| `AGENTS.md` | 이 저장소에서 일하는 코딩 에이전트의 지침. `CLAUDE.md` 는 이것을 불러오기만 한다 |
| `install.sh` | dev container 에 묻지 않고 까는 진입점. VS Code 의 dotfiles 기능이 실행한다 ([`docs/machines.md`](docs/machines.md)) |

`home/` 밖의 파일은 chezmoi 가 배포하지 않는다.

## 설치

환경에 따라 처음 실행하는 것이 다르다. 설명은 아래 각 경우에 있다.

| 환경 | 처음 실행하는 것 | 깔리는 것 |
|---|---|---|
| 새 Mac | `sh -c "$(curl -fsLS get.chezmoi.io)" -- -b ~/.local/bin init --apply jjmean2` (경우 1) | 이메일·이름·등급·Karabiner 를 묻고 깐다. 등급의 기본은 full |
| Mac, 저장소를 원하는 위치에 | `chezmoi init --source <저장소 경로> --apply` (경우 2·3) | 위와 같다 |
| dev container, VS Code 가 자동으로 | VS Code 사용자 설정에 `"dotfiles.repository": "jjmean2/dotfiles"` (경우 4) | 필수 도구와 설정 + nvim IDE. 묻지 않는다 |
| dev container, 손으로 | `git clone https://github.com/jjmean2/dotfiles.git ~/dotfiles && ~/dotfiles/install.sh` (경우 4) | 위와 같다. `install.sh minimal` 은 필수만, `install.sh full` 은 Mac 과 같은 기능 |
| 내 계정으로 접속한 서버 | `curl -fsSL https://raw.githubusercontent.com/jjmean2/dotfiles/main/jw-ephemeral \| bash -s install` (경우 5) | 필수 도구와 설정만. sudo 를 쓰지 않고, `uninstall` 로 되돌린다 |

### 사전 준비

- macOS: `xcode-select --install` (git). Homebrew 는 설치 스크립트가 없으면 깔아 준다.
- Linux: `curl`, `git`. sudo 는 있으면 쓴다 (없으면 패키지 매니저로 까는 몇 가지만 빠진다. [`docs/machines.md`](docs/machines.md) 의 "Linux").
- 저장소는 공개라 읽기에는 인증이 필요 없다. 나중에 push 하려면 SSH 키를 등록하고 원격을
  `git@github.com:jjmean2/dotfiles.git` 으로 바꾼다 (`git remote set-url origin ...`).

### 경우 1. 새 머신, 저장소는 기본 위치

```sh
sh -c "$(curl -fsLS get.chezmoi.io)" -- -b ~/.local/bin init --apply jjmean2
```

- `get.chezmoi.io` 가 chezmoi 바이너리를 `-b` 디렉토리에 받고(기본은 현재 디렉토리의 `./bin`),
  `jjmean2` 를 `https://github.com/jjmean2/dotfiles.git` 로 풀어 `~/.local/share/chezmoi` 에 클론한 뒤
  `init --apply` 를 실행한다. SSH 키가 이미 있으면 `--ssh` 를 붙여 SSH 로 클론할 수 있다.
- macOS 는 설치 스크립트가 brew 로 chezmoi 를 다시 설치하므로 `~/.local/bin/chezmoi` 는 지워도 된다.
  Linux 는 그대로 쓴다 (`~/.local/bin` 은 PATH 에 있다).
- chezmoi 를 이미 `brew install chezmoi` 로 받아 두었다면 설치 스크립트 없이 `chezmoi init --apply jjmean2` 만
  실행한다. `get.chezmoi.io` 는 바이너리를 받은 뒤 `--` 뒤의 인자를 chezmoi 에 그대로 넘기는 래퍼다.

### 경우 2. 이미 클론해 둔 저장소를 소스로 쓰기

```sh
brew install chezmoi            # 또는 sh -c "$(curl -fsLS get.chezmoi.io)" -- -b ~/.local/bin
chezmoi init --source ~/dev/jwlee/dotfiles --apply
```

클론하지 않고 그 디렉토리를 소스로 등록한다. `home/.chezmoi.toml.tmpl` 이 `sourceDir` 에
그 경로(`.chezmoi.workingTree`)를 써 두므로, 이후 `chezmoi apply` 등은 옵션 없이 그 위치를 쓴다.
이 Mac 이 이 방식이다 (`~/.config/chezmoi/chezmoi.toml` 참고).

### 경우 3. 새 머신, 저장소를 원하는 위치에

```sh
git clone git@github.com:jjmean2/dotfiles.git ~/dev/jwlee/dotfiles   # 또는 https://github.com/jjmean2/dotfiles.git
sh -c "$(curl -fsLS get.chezmoi.io)" -- -b ~/.local/bin init --source ~/dev/jwlee/dotfiles --apply
```

경우 1 과 2 를 합친 것이다. chezmoi 가 이미 있으면 둘째 줄 대신 `chezmoi init --source ~/dev/jwlee/dotfiles --apply`.
다른 브랜치로 시작하려면 클론할 때 `-b <브랜치>` 를 준다.

### 경우 4. dev container

저장소 루트의 `install.sh` 가 묻지 않고 깐다. 기본으로 깔리는 것은 필수 도구와 설정에 nvim IDE(LazyVim)를 더한 것이다
(등급 `minimal` 에 기능 `ide` 만 켠다). 자세한 내용과 확인한 범위는 [`docs/machines.md`](docs/machines.md).

**VS Code 가 자동으로.** VS Code 사용자 설정(`settings.json`)에 한 줄을 넣어 둔다. dev container 를 만들 때 VS Code 가 이 저장소를
컨테이너 안에 clone 하고 루트의 `install.sh` 를 실행한다.

```json
"dotfiles.repository": "jjmean2/dotfiles"
```

**손으로.** 컨테이너 안에서 clone 한 뒤 실행한다. 인자로 무엇을 깔지 고른다.

```sh
git clone https://github.com/jjmean2/dotfiles.git ~/dotfiles
~/dotfiles/install.sh            # 필수 도구와 설정 + nvim IDE (인자 없이 실행한 것과 같다. VS Code 가 실행하는 꼴)
~/dotfiles/install.sh minimal    # 필수 도구와 설정만. nvim 은 플러그인 없는 nvim-lite
~/dotfiles/install.sh full       # Mac 의 full 머신과 같은 기능 (ide, dev, credentials). 언어 런타임을 받느라 몇 분 걸린다
```

- 처음 한 번만 쓴다. 이미 chezmoi 로 init 한 곳에서는 아무것도 하지 않는다. 그 뒤로는 `chezmoi apply`, `chezmoi update` 를 쓴다.
- 이름과 이메일은 묻지 않는다. 컨테이너에 git 설정이 이미 있으면 그 값을 쓰고, 없으면 첫 커밋 때 git 이 정하라고 알려 준다
  (`git config --global user.name …`, `user.email …`).
- sudo 가 되면 패키지 매니저도 쓴다 (gcc 등). 안 되면 그 몇 가지만 빠진다. 다만 컨테이너에 C 컴파일러가 없는데 sudo 도 안 되면
  nvim 이 treesitter 파서를 빌드하지 못한다.

### 경우 5. 내 계정으로 접속한 서버

sudo 를 쓰지 않고 필수 도구와 설정만 깔았다가, 끝나면 깔기 전으로 되돌린다. 자세한 내용은 [`docs/machines.md`](docs/machines.md).

```sh
curl -fsSL https://raw.githubusercontent.com/jjmean2/dotfiles/main/jw-ephemeral | bash -s install
exec $SHELL -l                                        # 적용
~/.local/state/jw-ephemeral/jw-ephemeral uninstall    # 되돌리기
```

### 이미 설정 파일이 있는 머신이라면

chezmoi 는 **자기가 관리하는 경로만** 건드리고, 그 경로에 이미 있던 파일은 첫 apply 때 **묻지 않고 덮어쓴다**
(아직 자기가 쓴 적이 없는 파일이라 "내가 쓴 뒤 바뀌었는지" 를 판단할 기록이 없기 때문이다). 격리 환경에서 확인한
동작은 다음과 같다.

| 기존 상태 | 첫 apply 결과 |
|---|---|
| 내용이 다른 일반 파일 (`~/.zshrc` 등) | 소스 내용으로 덮어씀. 프롬프트 없음 |
| Stow 등이 만든 심볼릭 링크 | 링크를 지우고 일반 파일로 교체. 링크가 가리키던 원본은 그대로 |
| `create_` 대상 (`~/.config/git/config` 등) | 있으면 그대로 둠 |
| chezmoi 가 관리하지 않는 파일 | 건드리지 않음 |
| chezmoi 가 한 번 쓴 뒤 손으로 고친 파일 | 다음 apply 때 "changed since chezmoi last wrote it" 프롬프트 (overwrite / diff / skip) |

그래서 기존 머신에서는 `--apply` 없이 init 한 뒤 차이를 보고 적용한다.

```sh
chezmoi init jjmean2              # 클론과 config 생성만
chezmoi managed                   # 건드릴 경로 목록
chezmoi diff                      # 기존 파일과의 차이 (심볼릭 링크 교체도 여기 보인다)
chezmoi apply --dry-run -v        # 실제로 할 일 미리보기
chezmoi apply -v
```

남기고 싶은 머신별 내용은 적용 전에 `*.local` 파일이나 `.chezmoiignore` 에 있는 머신 전용 파일로 옮긴다.
Stow 로 관리하던 머신은 `stow -D <패키지>` 로 링크를 먼저 걷어도 되고, 그냥 두어도 chezmoi 가 링크를 파일로 바꾼다.

### 첫 apply 에서 일어나는 일

1. `.chezmoi.toml.tmpl` 이 이메일, git 이름, 머신 등급(minimal 인지), macOS 면 Karabiner 를 쓸지 묻고
   `~/.config/chezmoi/chezmoi.toml` 을 만든다 (한 번만 묻는다). 나머지 기능은 등급에 따라 저장소의 선언대로 켜진다.
2. `run_onchange_before_*` (macOS): Homebrew 설치, `packages.yaml` 의 brew/cask 설치. 몇 분 걸린다.
3. `home/` 의 파일이 홈에 배포된다. zsh 플러그인도 이때 받는다 (`home/.chezmoiexternal.toml`).
4. `run_onchange_after_*`: (Linux) mise 로 필수 도구를 `~/.local` 에 받고 나머지는 배포판 패키지로 설치, `mise install` 로 `conf.d/shared.toml` 의 런타임 설치, (macOS) tmux/ghostty terminfo.
5. 이후 `chezmoi apply` 는 바뀐 파일만 다시 쓰고, 스크립트는 내용이 바뀐 것만 다시 돈다.

### 설치 후 확인

```sh
chezmoi doctor        # source-dir, config-file 이 기대한 위치인지
chezmoi data          # email 과 minimal 이 맞는지
chezmoi execute-template '{{ includeTemplate "enabled-features" . }}'   # 이 머신에서 켜진 기능
chezmoi status        # 비어 있어야 정상
exec $SHELL -l        # 새 셸 (PATH, LG_CONFIG_FILE 등)
nvim                  # 첫 실행에서 lazy.nvim 이 LazyVim 과 플러그인의 최신 버전을, mason 이 LSP 서버와 포맷터를 받는다. :checkhealth
tmux new -s test      # 상태바와 prefix G (lazygit floating pane) 확인
```

### 자주 하는 조정

- 이메일이나 git 이름을 바꾸려면: `chezmoi init --prompt` (다시 묻는다). 옵션 없이 `chezmoi init` 을 다시 실행하면 기존 값을 유지한다.
- 기능을 켜고 끄려면: `chezmoi edit-config` 로 `[data.features]` 에 `<이름> = true / false` 를 적고 `chezmoi apply`.
  기본값과 다르게 둘 것만 적는다. 켜지는 규칙은 [`docs/machines.md`](docs/machines.md).
- `config file template has changed` 경고가 나오면 `chezmoi init` 을 실행한다. 새로 생긴 질문만 묻고 기존 답과
  `[data.features]` 에 적어 둔 값은 유지한다.
- 스크립트를 강제로 다시 돌리려면 내용을 조금 바꾸거나 `chezmoi state delete-bucket --bucket=entryState` 후 `chezmoi apply`.
- Claude Code 상태 줄: 스크립트 `~/.claude/statusline-command.sh` 만 배포하고, 켤지는 머신마다 정한다
  (`~/.claude/settings.json` 은 Claude Code 가 계속 고쳐 쓰는 파일이라 관리하지 않는다). 켜려면 그 파일에
  `"statusLine": {"type": "command", "command": "bash \"$HOME/.claude/statusline-command.sh\""}` 를 넣는다. `jq` 가 있어야 한다.
- 머신 전용 값은 `*.local` 파일, `~/.config/mise/config.toml`, `~/.config/ghostty/auto/theme.ghostty` 처럼 chezmoi 가 관리하지 않는 자리에 둔다 (`home/.chezmoiignore` 참고).

## 문서

| 문서 | 내용 |
|---|---|
| [`docs/conventions.md`](docs/conventions.md) | 저장소 규칙: 플랫폼 전용 파일, 머신별 기능, 도구의 범위, 로컬 오버라이드, 셸 설정의 구조(`profile.d` · `rc.d` · `plugins.zsh` · `terminal/`), `create_` 파일, 개인 도구 |
| [`docs/machines.md`](docs/machines.md) | 머신마다 무엇을 까나 (등급 minimal / full 과 기능), 임시 서버 설치·되돌리기 |
| [`docs/tool-scope.md`](docs/tool-scope.md) | 개발 도구를 모든 머신 / 일부 머신 / 이 머신 / 이 프로젝트 중 어디에 둘지 |
| [`docs/zsh-plugins.md`](docs/zsh-plugins.md) | zsh 플러그인(fzf-tab, 입력 제안, 문법 색칠)을 관리자 없이 받고 읽는 구조, 더하기·올리기·빼기 |
| [`docs/nvim.md`](docs/nvim.md) | nvim (LazyVim) 설정의 구조, 상태 파일 `lazyvim.json` 과 `lazy-lock.json`, 업데이트와 되돌리기 |
| [`docs/karabiner.md`](docs/karabiner.md) | 한글 입력 상태에서 tmux prefix 와 Esc 가 듣게 하는 Karabiner 규칙 (macOS) |
| [`docs/agent-state.md`](docs/agent-state.md) | 코딩 에이전트의 진행 상태(작업 중·대기·끝남)를 기록하고 tmux 탭·터미널 알림으로 보이게 하는 구조와 계약 |
| [`docs/resurrect-restore.md`](docs/resurrect-restore.md) | tmux 배치를 복원할 때 에이전트 대화와 정해 둔 프로세스를 다시 띄우는 방식 (resurrect 위에 얹은 것) |
| [`docs/wtr.md`](docs/wtr.md) | 워크트리 도구 `wtr` 의 설계: 찾기·만들기·정리 명령, 출력 형식(사람용·porcelain), 브랜치 보관 `git-shelf` |
| [`docs/decaffeinate.md`](docs/decaffeinate.md) | 켜져 있는 `caffeinate` 를 누가 띄웠는지 가려 보여 주고 골라 끄는 `decaffeinate` 의 설계 (macOS) |
| [`docs/chatlog.md`](docs/chatlog.md) | Claude Code · Cursor 대화 기록을 SQLite 파일 하나에 모아 (또는 원본·그 백업에서 바로) 찾고 CLI 처럼 그려 보는 `chatlog` 의 설계 (DB 구조, 소스 형식) |
| [`docs/chatlog-how-to.md`](docs/chatlog-how-to.md) | `chatlog` · `chatlog-mirror` 쓰임새별 안내 (찾기, 다시 읽기, 정기 실행, 백업, 여러 맥의 기록 모으기) 와 실행 예 |
| [`docs/chatlog-mirror.md`](docs/chatlog-mirror.md) | Claude Code · Cursor 의 대화 기록 원본을 클라우드 드라이브 같은 폴더에 같은 모양으로 복제하는 `chatlog-mirror` 의 설계 (원본은 읽기만, 복제본에서 지우지 않음) |
| [`docs/tmux-dev/`](docs/tmux-dev/README.md) | tmux-dev 사용 가이드 (세션 = 프로젝트, 윈도우 = 워크트리, 패널 = 역할. `prefix S`, `prefix W`). 설계 결정의 기록은 [`docs/tmux-dev/design/`](docs/tmux-dev/design/) |

## 자주 쓰는 명령

```sh
chezmoi diff               # 적용 전 차이 확인
chezmoi apply -v           # 소스 상태를 홈에 적용
chezmoi edit --apply FILE  # 소스 파일을 편집하고 바로 적용
chezmoi re-add             # 홈에서 직접 고친 파일을 소스로 다시 가져오기
chezmoi cd                 # 소스 디렉토리로 이동
chezmoi update             # git pull + apply
```
