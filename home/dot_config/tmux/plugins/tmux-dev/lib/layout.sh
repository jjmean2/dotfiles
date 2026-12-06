# tmux 윈도우 레이아웃. tmux-dev project(세션의 첫 윈도우)와 tmux-dev worktree(워크트리 윈도우)가 함께 source 한다. bash 용.
#
# "레이아웃" 은 tmux 자체의 패널 배치 프리셋(prefix Space, select-layout: 패널의 기하학)과는 별개로,
# "새 윈도우의 어느 패널에 무엇을 띄우나"(역할) 를 정하는 것이다. 윈도우를 만든 직후 한 번만 적용한다.
#
# 어느 레이아웃을 쓰나 (layout_effective): 이번만 고른 값(명령줄 --layout, 피커의 레이아웃 설정 화면)
#   > 저장소의 git config tmux-dev.layout > 전역 git config --global tmux-dev.layout
#   > tmux 옵션 @tmux-dev-layout (진입 스크립트가 TMUX_DEV_LAYOUT 으로 넘긴다) > plain(셸 하나).
# 레이아웃은 동작이 아니라 설정이다. 피커의 alt-l 은 설정 화면(lib/picker.sh 의 choose_layout_step)만 열고 아무것도
# 열지 않는다: enter 는 그 피커가 떠 있는 동안만 쓰고, alt-enter 는 기본값으로 저장한다(저장소 / 전역).
# 직접 바꾸려면 git config [--global] tmux-dev.layout <이름>, 되돌리려면 git config [--global] --unset tmux-dev.layout.
#
# 레이아웃 추가: layout_<이름>() 함수를 쓰고 layout_register 로 설명과 그림을 등록한다. 개인 레이아웃은
# ~/.config/tmux-dev/layouts.sh 에 같은 꼴로 두면 있을 때 source 한다. 예)
#   layout_agent() { local win=$1 dir=$2; layout_ide "$win" "$dir"; tmux send-keys -t "$win.0" 'claude' Enter; }
#   layout_register agent "왼쪽 claude 자동 실행 / 오른쪽 nvim" $'┌──────┬──────┐\n│claude│ nvim │\n└──────┴──────┘'
#
# 사용: apply_layout <이름> <윈도우 대상> <디렉토리>
#   <윈도우 대상> 은 tmux 의 target-window. 세션 이름(그 세션의 현재 윈도우), "@3" 같은 윈도우 id,
#   "세션:인덱스" 모두 된다. 패널은 "<대상>.<패널 인덱스>" 로 가리킨다 (man tmux: COMMANDS 의 target-pane).

LAYOUT_NAMES=(); LAYOUT_DESCS=(); LAYOUT_ARTS=()
layout_register() { LAYOUT_NAMES+=("$1"); LAYOUT_DESCS+=("$2"); LAYOUT_ARTS+=("$3"); }

layout_ide() {   # 왼쪽 셸(여기서 claude 등을 띄운다), 오른쪽 nvim. 포커스는 왼쪽
  local win=$1 dir=$2
  tmux split-window -h -t "$win" -c "$dir"
  tmux send-keys -t "$win.1" 'nvim' Enter   # 셸 위에서 띄워 nvim 을 닫아도 패널이 남는다
  tmux select-pane -t "$win.0"
}
layout_register ide "shell left / nvim right" \
'┌────────────┬────────────┐
│ shell      │ nvim       │
│ (claude)   │            │
└────────────┴────────────┘'

layout_plain() { # 셸 하나
  :
}
layout_register plain "a single shell" \
'┌─────────────────────────┐
│ shell                   │
│                         │
└─────────────────────────┘'

# ---------------------------------------------------------------------------
# dev 서버 패널
# ---------------------------------------------------------------------------
# 무엇을 실행하나 (dev_command): 저장소의 git config tmux-dev.dev (워크트리도 메인과 config 를 공유한다)
#   > package.json 에 scripts.dev 가 있으면 lockfile 로 고른 패키지 매니저의 dev (pnpm/yarn/bun/npm)
#   > 없음. 없으면 그 패널은 빈 셸로 남는다 (원하는 걸 직접 친다).
#   예) git config tmux-dev.dev 'pnpm --filter web dev'   또는   git config tmux-dev.dev 'make serve'
# 셸 위에서 send-keys 로 실행하므로 Ctrl-C 로 서버를 끄면 셸이 남고, ↑ Enter 로 다시 켠다.
# 새 워크트리에 node_modules 가 없으면 서버가 실패한다. 설치는 워크트리 셋업 명령(git config wtr.setup. wtr add 가 돌린다) 몫.
# 워크트리 여러 개에서 동시에 켜면 포트가 겹친다. Vite·Next 는 다음 빈 포트로 비켜 간다.
dev_command() {   # $1 디렉토리 → 실행할 명령 한 줄. 없으면 빈 출력
  local dir=$1 cmd
  cmd=$(git -C "$dir" config --get tmux-dev.dev 2>/dev/null) && [ -n "$cmd" ] && { printf '%s\n' "$cmd"; return; }
  [ -f "$dir/package.json" ] || return 0
  if command -v jq >/dev/null 2>&1; then
    jq -e '.scripts.dev' "$dir/package.json" >/dev/null 2>&1 || return 0
  else
    grep -q '"dev"[[:space:]]*:' "$dir/package.json" || return 0
  fi
  if   [ -f "$dir/pnpm-lock.yaml" ]; then echo 'pnpm dev'
  elif [ -f "$dir/yarn.lock" ]; then echo 'yarn dev'
  elif [ -f "$dir/bun.lock" ] || [ -f "$dir/bun.lockb" ]; then echo 'bun run dev'
  else echo 'npm run dev'
  fi
}
dev_pane() {      # $1 dev 패널 id, $2 디렉토리. 명령이 있으면 실행한다
  local cmd; cmd=$(dev_command "$2")
  [ -n "$cmd" ] && tmux send-keys -t "$1" "$cmd" Enter
  return 0
}
# 패널 인덱스는 위치 순이라 나눌 때마다 바뀐다. 셋 이상으로 나누는 레이아웃은 split-window -P 로 패널 id(%N)를 받아 쓴다.

layout_ide-dev() {   # 왼쪽 셸, 오른쪽 위 nvim, 오른쪽 아래 dev 서버. 포커스는 셸
  local win=$1 dir=$2 shell nvim dev
  shell=$(tmux display-message -p -t "$win" '#{pane_id}')
  nvim=$(tmux split-window -h -t "$shell" -c "$dir" -P -F '#{pane_id}')
  dev=$(tmux split-window -v -l 30% -t "$nvim" -c "$dir" -P -F '#{pane_id}')
  tmux send-keys -t "$nvim" 'nvim' Enter
  dev_pane "$dev" "$dir"
  tmux select-pane -t "$shell"
}
layout_register ide-dev "shell left / nvim + dev server right" \
'┌────────────┬────────────┐
│ shell      │ nvim       │
│ (claude)   │            │
│            ├────────────┤
│            │ dev server │
└────────────┴────────────┘'

layout_nvim() {   # nvim 하나 (셸 위에서 띄우므로 :q 하면 셸이 남는다)
  tmux send-keys -t "$1" 'nvim' Enter
}
layout_register nvim "nvim only" \
'┌─────────────────────────┐
│ nvim                    │
│                         │
└─────────────────────────┘'

layout_nvim-dev() {  # 위 nvim, 아래 dev 서버. 포커스는 nvim
  local win=$1 dir=$2 nvim dev
  nvim=$(tmux display-message -p -t "$win" '#{pane_id}')
  dev=$(tmux split-window -v -l 25% -t "$nvim" -c "$dir" -P -F '#{pane_id}')
  tmux send-keys -t "$nvim" 'nvim' Enter
  dev_pane "$dev" "$dir"
  tmux select-pane -t "$nvim"
}
layout_register nvim-dev "nvim top / dev server bottom" \
'┌─────────────────────────┐
│ nvim                    │
│                         │
├─────────────────────────┤
│ dev server              │
└─────────────────────────┘'

# 개인 레이아웃 (있으면)
# shellcheck disable=SC1090
[ -f "${XDG_CONFIG_HOME:-$HOME/.config}/tmux-dev/layouts.sh" ] && . "${XDG_CONFIG_HOME:-$HOME/.config}/tmux-dev/layouts.sh"

layout_index() {  # 이름 → LAYOUT_IDX. 없으면 1 반환
  local i; LAYOUT_IDX=-1
  for ((i = 0; i < ${#LAYOUT_NAMES[@]}; i++)); do [ "${LAYOUT_NAMES[$i]}" = "$1" ] && { LAYOUT_IDX=$i; return 0; }; done
  return 1
}
layout_list() {   # "<이름>\t<설명>" 한 줄씩
  local i; for ((i = 0; i < ${#LAYOUT_NAMES[@]}; i++)); do printf '%s\t%s\n' "${LAYOUT_NAMES[$i]}" "${LAYOUT_DESCS[$i]}"; done
}
layout_art() { layout_index "$1" && printf '%s\n' "${LAYOUT_ARTS[$LAYOUT_IDX]}"; }
apply_layout() {
  layout_index "$1" || { echo "unknown layout '$1' ($(layout_list | cut -f1 | tr '\n' ' '))" >&2; return 1; }
  "layout_$1" "$2" "$3"
}
# 쓸 레이아웃과 그 출처: $1 이번만 고른 값(비어 있을 수 있음) $2 디렉토리(비어 있거나 저장소가 아닐 수 있음)
# → LAYOUT_NAME, LAYOUT_SRC (this time | repository | global | built-in). 설정 화면과 미리보기가 출처를 보여 준다.
# git config 는 --local 없이 읽으므로 저장소 값이 없으면 전역 값이 나온다 (--show-scope 가 어느 쪽인지 말해 준다).
# 디렉토리가 없거나 아직 만들어지지 않았으면 전역만 본다. --show-scope 는 git 2.26 부터다: 그것을 모르는 git 이면
# (종료 코드가 "값 없음" 의 1 이 아니다) 예전처럼 --get 으로 읽고 출처는 git config 라고만 한다. 값을 말없이 버리지 않는다
# shellcheck disable=SC2034  # LAYOUT_SRC 는 부른 쪽(설정 화면, 확인 목록의 미리보기)이 읽는다
layout_effective() {
  local scope="" v="" out rc=0
  local -a cfg=(git config --global)
  LAYOUT_NAME=${1:-}; LAYOUT_SRC="this time"; [ -n "$LAYOUT_NAME" ] && return 0
  [ -n "${2:-}" ] && [ -d "$2" ] && cfg=(git -C "$2" config)
  out=$("${cfg[@]}" --show-scope --get tmux-dev.layout 2>/dev/null) || rc=$?
  if [ "$rc" = 0 ]; then IFS=$'\t' read -r scope v <<< "$out"
  elif [ "$rc" != 1 ]; then scope=unknown; v=$("${cfg[@]}" --get tmux-dev.layout 2>/dev/null) || v=""; fi
  if [ -n "$v" ]; then
    LAYOUT_NAME=$v
    case $scope in local|worktree) LAYOUT_SRC=repository ;; unknown) LAYOUT_SRC="git config" ;; *) LAYOUT_SRC=global ;; esac
    return 0
  fi
  LAYOUT_NAME=${TMUX_DEV_LAYOUT:-plain}; LAYOUT_SRC=built-in   # tmux 옵션 @tmux-dev-layout, 없으면 plain
}
resolve_layout() { layout_effective "${1:-}" "${2:-}"; printf '%s\n' "$LAYOUT_NAME"; }
