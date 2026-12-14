# shellcheck shell=bash
# tmux-dev 피커 공용 (bash). prefix S(libexec/tmux-dev-project)와 prefix W(libexec/tmux-dev-worktree)가 source 한다.
# common.sh, dirs.sh, layout.sh 를 먼저 source 해야 한다 (색, die, scan_dirs, dir_preview, layout_list 를 쓴다).
#
# 피커는 fzf 하나이고, fzf 가 이벤트마다 같은 스크립트를 다시 부른다(콜백. 액션 한 줄을 출력한다). 그래서 이 lib 는
#   - 콜백끼리 상태를 주고받는 상태 디렉토리 (st_*)
#   - 액션 문자열을 안전하게 만드는 도구 (act, nope, search_action)
#   - 경로 판정 (classify, name_ok)과 기록 파일 (hist_*)
#   - 화면 모양 (picker_tabs, style_opts: tmux 의 떠 있는 창 테두리와 같은 fzf 테두리)
#   - 실행 화면 (frame_on, frame_title, frame_hold: 피커가 끝난 뒤 같은 패널에 tmux 테두리. 실패하면 붙잡는다)
#   - 알림함과 결과 시트 (notice_*: 요청과 다르게 끝난 일을 겹쳐 뜨는 목록으로. docs/tmux-dev/design/feedback.md)
#   - 겹쳐 뜨는 목록: 확인 목록(choose_confirm_step), 위치 피커(choose_location_step, alt-enter 로 새로 만들 때),
#     레이아웃 설정 화면(choose_layout_step, alt-l)
# 을 둔다. 겹쳐 뜨는 목록의 콜백은 부른 쪽 스크립트($SELF)의 인자 처리로 돌아온다. 그래서 그 스크립트는 다음을 이 lib 의
# 함수로 넘겨야 한다 (picker_dispatch 가 한꺼번에 받는다):
#   --on loc-enter <경로> → on_loc_enter   --choose-location → choose_location_step   --loc-preview <경로> → loc_preview
#   --on confirm-pick <id> → on_confirm_pick   --choose-confirm → choose_confirm_step
#   (확인 목록의 내용은 부른 쪽이 정의한다: confirm_title, confirm_rows, confirm_preview <id>, on_after_confirm)
#   --on layout-pick|layout-save|layout-after-scope|layout-scope-pick|after-layout → on_layout_*
#   --choose-layout → choose_layout_step   --choose-layout-scope → choose_layout_scope_step   --layout-preview <이름> → layout_preview
#   --notice-sheet → notice_sheet   --notice-preview <파일> → notice_preview   --notice-pick <세션> <경로> → notice_pick
#   --after-notice → on_after_notice
# 그리고 pick() 이 fzf 를 띄우기 전에 notice_start_bind 를 start 이벤트에 붙이고, fzf 가 끝나면 결정보다 먼저 notice_open_after 를 본다.
# 상태 키 (부른 쪽과 공유): mode, name, near, loc, layout, layout_repo. 모드가 repo 면 새로 만드는 것이 저장소다.
# 설계와 판단 근거: 저장소의 docs/tmux-dev/design/session-picker.md (구현 구조 절)

# shellcheck disable=SC2034  # 부른 쪽 스크립트가 쓴다
US=$'\x1f'         # tmux·git 포맷 출력의 칸 구분자 (빈 칸이 있을 수 있다)
# tmux 목록 명령(list-panes·list-sessions … -F)을 부르고 US 를 되살린다. tmux 는 -F 출력의 제어 문자를 글자로 바꿔 내보낸다
# (US → "\037" 네 글자, 탭 → "_". tmux 3.4 에서 확인). 그대로 IFS=$US 로 읽으면 한 줄이 한 칸이 되어 패널·세션을 하나도
# 못 찾는다 (prefix W 가 열린 워크트리 창을 못 찾아 새 창을 만들었다). 실패하면 아무것도 출력하지 않는다
tmux_list() {
  local line
  tmux "$@" 2>/dev/null | while IFS= read -r line; do printf '%s\n' "${line//\\037/$US}"; done
}
: "${RECENT_MAX:=20}"
TMUX_DEV_PARENTS="${TMUX_DEV_PARENTS:-${TMUX_DEV_HISTORY%/*}/parents}"   # 위치 피커로 무언가를 만든 부모 디렉토리 (최근 순)

# --- 작은 도구 -------------------------------------------------------------------
# fzf 액션 한 개. 인자에 괄호가 있어도 깨지지 않게, 인자에 없는 구분 기호 쌍을 고른다 (man fzf: ACTION ARGUMENT)
act() {
  local name=$1 text=$2 pair
  for pair in '()' '[]' '{}' '<>' '~~' '!!' '@@' '##' '%%' '^^' '&&' '**' ';;' '||'; do
    case $text in *"${pair:0:1}"*|*"${pair:1:1}"*) continue ;; esac
    printf '%s%s%s%s' "$name" "${pair:0:1}" "$text" "${pair:1:1}"; return
  done
  printf '%s:%s' "$name" "$text"   # 마지막 수단. 액션 줄의 맨 끝에만 써야 한다
}
home_disp() { case $1 in "$HOME") printf '~' ;; "$HOME"/*) printf '~%s' "${1#"$HOME"}" ;; *) printf '%s' "$1" ;; esac; }
# 경로 모양 검색어: / 나 ~/ 로 시작하거나 ~ 하나
pathish() { case ${1:-} in /*|'~'|'~/'*) return 0 ;; *) return 1 ;; esac; }
# ~ 를 풀고 . .. // 끝 슬래시를 글자로만 정리한다 (파일시스템을 보지 않는다). 절대 경로가 아니면 1
norm_path() {
  local p=$1 seg out=""
  case $p in '~') p=$HOME ;; '~/'*) p=$HOME/${p#'~/'} ;; esac
  [[ $p = /* ]] || return 1
  local -a parts=()
  local IFS=/
  for seg in $p; do
    case $seg in ''|.) ;; ..) [ ${#parts[@]} -gt 0 ] && unset "parts[$((${#parts[@]} - 1))]" ;; *) parts+=("$seg") ;; esac
  done
  for seg in "${parts[@]+"${parts[@]}"}"; do out+="/$seg"; done
  printf '%s' "${out:-/}"
}
canon_dir() { (cd "$1" 2>/dev/null && pwd -P); }
# 워크트리의 메인 체크아웃. .git 파일의 "gitdir: <메인>/.git/worktrees/<이름>" 에서 역산한다 (git 프로세스 없음)
worktree_main() {
  local g=$1/.git line
  [ -f "$g" ] || return 0
  IFS= read -r line < "$g" || return 0
  g=${line#gitdir: }; [[ $g = /* ]] || g=$1/$g
  case $g in */.git/worktrees/*) g=${g%/.git/worktrees/*}; [ -d "$g/.git" ] && printf '%s' "$g" ;; esac
  return 0
}

# --- 상태 (피커 하나당 디렉토리 하나) ----------------------------------------------
# fzf 가 띄우는 콜백은 매번 새 프로세스라 상태를 파일로 주고받는다. 경로는 환경변수로 물려받는다.
# 읽기·쓰기는 bash 내장(read, printf 리다이렉션)이라 프로세스를 더 띄우지 않는다.
st_get() { ST=""; [ -f "${TMUX_DEV_STATE:-/nonexistent}/$1" ] && IFS= read -r ST < "$TMUX_DEV_STATE/$1" || true; }
st_set() { printf '%s\n' "$2" > "$TMUX_DEV_STATE/$1"; }
st_del() { local k; for k in "$@"; do [ -e "$TMUX_DEV_STATE/$k" ] && rm -f "$TMUX_DEV_STATE/$k"; done; return 0; }   # 없으면 rm 을 띄우지 않는다 (enter 가 키마다 부르는 길에 있다)
picker_state_init() {  # $1 이름 → TMUX_DEV_STATE 를 만들고 내보내며, 끝날 때 지운다. 비정상 종료 흔적은 1시간 뒤 치운다
  TMUX_DEV_STATE=$(mktemp -d "${TMPDIR:-/tmp}/$1.XXXXXX"); export TMUX_DEV_STATE
  # 실행 화면에서 실패로 끝나면(die, set -e) 패널이 닫히기 전에 붙잡는다 (frame_exit)
  # shellcheck disable=SC2064  # 지금 값의 디렉토리를 지운다
  trap "frame_exit \$?; rm -rf '$TMUX_DEV_STATE'" EXIT
  find "${TMPDIR:-/tmp}" -maxdepth 1 -name "$1.*" -type d -mmin +60 -exec rm -rf {} + 2>/dev/null || true
}

# --- 기록 파일 ("<epoch>\t<경로>" 한 줄씩, 뒤가 최근) ------------------------------------
# 옛 형식(경로만)도 읽는다. 쓸 때는 같은 경로를 지우고 맨 뒤에 붙인 뒤 상한만 남긴다.
hist_paths() {  # $1 파일 → 최근 순, 중복 없이
  [ -f "$1" ] || return 0
  { tail -r "$1" 2>/dev/null || tac "$1"; } | awk -F'\t' '{ p = NF > 1 ? $2 : $1; if (p != "" && !seen[p]++) print p }'
}
hist_record() {  # $1 파일 $2 경로 $3 상한(줄)
  mkdir -p "$(dirname "$1")"
  local tmp; tmp=$(mktemp "$1.XXXXXX")
  { [ -f "$1" ] && awk -F'\t' -v p="$2" '{ q = NF > 1 ? $2 : $1; if (q != p) print (NF > 1 ? $0 : "0\t" $1) }' "$1"
    printf '%s\t%s\n' "$(date +%s)" "$2"; } | tail -n "$3" > "$tmp" && mv -f "$tmp" "$1"
}

# --- 행 ------------------------------------------------------------------------
# 행: "<~경로>\t<표시>\t<실제 경로>". fzf 는 1·2칸을 보여 주고(--with-nth 1,2) 1칸(경로)만 검색한다(--nth 1).
# 표시를 경로 뒤에 두어야 경로 접두 일치(^~/...)가 맞는다.
row() {  # 행마다 부르므로 서브셸($(home_disp)) 없이
  local d=$1
  case $1 in "$HOME") d='~' ;; "$HOME"/*) d="~${1#"$HOME"}" ;; esac
  printf '%s\t%s\t%s\n' "$d" "$2" "$1"
}
dir_rows() {  # SCAN_ROOT 아래 디렉토리 전부를 행으로 (표시 없음. 수만 개라 행마다 프로세스를 띄우지 않는다)
  scan_cached dirs | awk -v home="$HOME" -v OFS='\t' '{ d = $0; if (index(d, home "/") == 1) d = "~" substr(d, length(home) + 1); else if (d == home) d = "~"; print d, "", $0 }'
}

# --- 판정: 경로 모양 검색어 ----------------------------------------------------------
# 결과: J_KIND (block | open | worktree | create), J_PATH (실제 경로, create 면 만들 경로), J_CREATE (dir | repo),
#       J_SAY (푸터에 보여 줄 판정), J_EXTRA (create 일 때 덧붙는 사정: git init, 없는 부모, 다른 저장소 안).
#       있는 디렉토리의 enter 는 목록에 있었든 없었든 묻지 않고 연다(생성이 아니므로).
classify() {  # $1 경로 글자 $2 모드
  local p a rest="" top d extra=""
  J_KIND=block J_PATH="" J_CREATE="" J_SAY="" J_EXTRA=""
  p=$(norm_path "$1") || { J_SAY="${Y}not an absolute path${R}"; return; }
  d=$(home_disp "$p")
  if [ -e "$p" ] && [ ! -d "$p" ]; then J_SAY="${Y}a file already exists: $d${R}"; return; fi
  if [ -d "$p" ]; then
    J_PATH=$(canon_dir "$p"); d=$(home_disp "$J_PATH")
    if [ -f "$J_PATH/.git" ]; then J_KIND=worktree; J_SAY="enter go to worktree: $d"
    else
      J_KIND=open; J_SAY="enter open: $d"
      [ "$2" = repo ] && [ ! -d "$J_PATH/.git" ] && J_SAY+=" ${D}(not a repository; no git init)${R}"
    fi
    return
  fi
  a=$p; while [ ! -e "$a" ]; do rest="/$(basename "$a")$rest"; a=$(dirname "$a"); done   # 있는 가장 가까운 조상
  [ -d "$a" ] || { J_SAY="${Y}a parent is a file: $(home_disp "$a")${R}"; return; }
  [ -w "$a" ] || { J_SAY="${Y}not writable: $(home_disp "$a")${R}"; return; }
  [ "$rest" = "/$(basename "$p")" ] || extra=" · with missing parents"
  top=$(git -C "$a" rev-parse --show-toplevel 2>/dev/null || true)
  a=$(canon_dir "$a"); [ "$a" = / ] && a=""; J_PATH=$a$rest; d=$(home_disp "$J_PATH")
  J_KIND=create
  if [ "$2" = repo ]; then
    J_CREATE=repo; extra=" (git init)$extra"
    [ -n "$top" ] && extra+=" · ${Y}inside repository $(home_disp "$top")${R}"
  else J_CREATE=dir; fi
  J_EXTRA=${extra# }
  J_SAY="${D}does not exist${R} · alt-enter create: $d$extra"
}
# 새로 만들 이름 (경로 모양이 아닌 검색어). 위치 피커에서 고른 디렉토리 아래에 붙는다. a/b 처럼 / 를 넣어도 된다
name_ok() {
  local n=${1%/}
  case $n in ''|/*|'~'*) return 1 ;; esac
  case "/$n/" in */../*|*/./*|*//*) return 1 ;; esac
  return 0
}

# --- 화면 ------------------------------------------------------------------------
# 맨 위 헤더(--header-first)에 그리는 모드 탭. $1 지금 모드, 나머지는 모드 목록. 이름은 부른 쪽의 mode_name 이 정한다.
# 지금 모드는 굵게. 클릭하면 그 모드로 간다(click-header 의 FZF_CLICK_HEADER_WORD 를 mode_name 과 비교).
# 이름 사이는 탭 문자다: fzf 는 클릭한 단어를 --delimiter 로 자르는데, 행 칸 구분 때문에 --delimiter '\t' 라서
# 공백으로 띄우면 탭 이름들이 한 단어로 온다. 화면에는 --tabstop 2 로 두 칸 간격이다.
# 탭 이름은 영어다: fzf 의 클릭 단어 계산이 한글 같은 여러 바이트 글자 뒤에서 어긋난다 (session-picker.md 화면 절).
picker_tabs() {
  local cur=$1 m out=""; shift
  for m in "$@"; do
    if [ "$m" = "$cur" ]; then out+="${B}$(mode_name "$m")${R}"$'\t'; else out+="${D}$(mode_name "$m")${R}"$'\t'; fi
  done
  printf '%s' "${out%$'\t'}"
}
# tmux 의 떠 있는 창 테두리와 같은 모양으로 그린다 (피커 창은 테두리 없이 띄운다). 런타임에 읽어 tmux.conf 를 따라간다.
# 읽는 곳: @float-border-lines·@float-border-style (tmux.conf 가 팝업과 floating pane 공용으로 둔다), 없으면 popup-border-*.
# popup-* 옵션은 tmux 3.9 에서 없어진다.
float_opt() { local v; v=$(tmux show -gqv "@float-$1" 2>/dev/null); [ -n "$v" ] || v=$(tmux show -gqv "popup-$1" 2>/dev/null); printf '%s' "$v"; }
float_border() {
  BORDER=rounded BCOLOR=""
  [ -n "${TMUX:-}" ] || return 0
  case $(float_opt border-lines) in
    rounded) BORDER=rounded ;; double) BORDER=double ;; heavy) BORDER=bold ;; *) BORDER=sharp ;;
  esac
  local fg; fg=$(float_opt border-style | sed -n 's/.*fg=\([^,]*\).*/\1/p')
  case $fg in   # fzf 가 모르는 색 이름을 넘기면 fzf 가 뜨지 않으므로 아는 꼴만 넘긴다
    colour[0-9]*|color[0-9]*) BCOLOR=${fg#colo*r} ;;
    '#'[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]|[0-9]|[0-9][0-9]|[0-9][0-9][0-9]) BCOLOR=$fg ;;
    black|red|green|yellow|blue|magenta|cyan|white) BCOLOR=$fg ;;
  esac
}
style_opts() {  # STYLE 배열: 피커와 겹쳐 뜨는 목록(위치, 레이아웃)이 같이 쓴다
  float_border
  STYLE=(--border "$BORDER" --border-label-pos 4 --input-border "$BORDER" --list-border "$BORDER" --reverse --height=100%)
  [ -n "$BCOLOR" ] && STYLE+=(--color "border:$BCOLOR,label:$BCOLOR")
  return 0
}

# --- 실행 화면 (피커가 끝난 뒤, 결정을 실행하는 동안) -------------------------------------
# 피커 창은 테두리 없이(new-pane -B none) 떠서 fzf 가 테두리를 그린다. fzf 가 끝나면 그 테두리도 사라지는데, 결정을
# 실행하는 동안(워크트리 setup 출력 등)에도 같은 패널이 화면에 남는다. 그래서 결정 파일을 읽은 뒤 같은 패널에 tmux
# 테두리를 켠다. 고르는 동안은 fzf, 실행하는 동안은 tmux 가 테두리 주인이고, 경계는 결정 파일이다 (session-picker.md 화면 절).
#   - 테두리를 켜면 -x/-y/-X/-Y 가 테두리를 포함한 바깥 크기가 된다. 켜기 전의 크기·위치를 그대로 다시 주면 tmux 테두리가
#     fzf 테두리가 있던 칸에 겹친다 (안쪽이 한 칸씩 줄고 SIGWINCH 한 번. zoom 은 풀리지 않는다. tmux 3.8 에서 확인).
#   - 런처가 띄운 피커 패널(TMUX_DEV_PICKER_PANE, libexec/tmux-dev-open)에서만 동작한다. 셸 CLI·Claude 훅에서는 아무것도
#     안 한다. 실패해도 열기를 막지 않는다 (모든 tmux 호출을 || 로 삼킨다).
FRAMED="" FRAME_WHAT="" FRAME_HELD=""
frame_fmt() { local t=${1//#/##}; printf ' %s ' "$t"; }   # 제목 → pane-border-format (# 는 tmux 포맷 문자라 겹친다)
frame_on() {  # $1 제목
  [ -n "${TMUX_DEV_PICKER_PANE:-}" ] && [ -n "${TMUX:-}" ] && [ -n "${TMUX_PANE:-}" ] || return 0
  local p=$TMUX_PANE x y w h lines style fmt
  read -r x y w h < <(tmux display-message -p -t "$p" '#{pane_left} #{pane_top} #{pane_width} #{pane_height}' 2>/dev/null) || return 0
  [ -n "$h" ] || return 0
  FRAME_WHAT=$1
  lines=$(float_opt border-lines); style=$(float_opt border-style); fmt=$(frame_fmt "$1")
  # 한 번의 tmux 호출로 이어서 한 번에 다시 그리게 한다 (테두리만 먼저 켜지면 한 칸 바깥에 잠깐 보인다).
  # 첫 명령(선 모양)이 tmux 가 모르는 값이면(3.8 의 rounded) 뒤 명령도 실행되지 않으므로 single 로 한 번 더.
  local -a rest=(\; set -p -t "$p" pane-border-status top \; set -p -t "$p" pane-border-format "$fmt")
  [ -n "$style" ] && rest+=(\; set -p -t "$p" pane-border-style "$style" \; set -p -t "$p" pane-active-border-style "$style")
  rest+=(\; resize-pane -t "$p" -x "$w" -y "$h" \; move-pane -t "$p" -X "$x" -Y "$y")
  tmux set -p -t "$p" pane-border-lines "${lines:-single}" "${rest[@]}" 2>/dev/null \
    || tmux set -p -t "$p" pane-border-lines single "${rest[@]}" 2>/dev/null || return 0
  FRAMED=1
}
frame_title() {  # $1 제목. 테두리를 켠 뒤에만
  [ -n "$FRAMED" ] || return 0
  tmux set -p -t "$TMUX_PANE" pane-border-format "$(frame_fmt "$1")" 2>/dev/null || true
}
frame_hold() {  # $1 제목. 테두리를 켰으면 키 하나를 누를 때까지 붙잡는다 (안 그러면 패널이 바로 닫혀 출력을 못 읽는다)
  [ -n "$FRAMED" ] || return 0
  FRAME_HELD=1
  frame_title "$1"
  printf '\n%spress any key to close%s' "$D" "$R"
  IFS= read -rsn1 _ < /dev/tty 2>/dev/null || true
  printf '\n'
}
# 실행 화면에서 실패로 끝날 때 (EXIT 트랩. die 도, set -e 로 끊긴 명령도). 에러는 이미 이 패널에 찍혀 있다(stderr).
# 전에는 die 가 상태줄에 5초 띄우고 패널이 바로 닫혔다. setup 실패처럼 제목을 바꾸고 키 하나를 기다린다
frame_exit() {  # $1 종료 코드
  [ "$1" != 0 ] && [ -n "$FRAMED" ] && [ -z "$FRAME_HELD" ] || return 0
  frame_hold "failed · $FRAME_WHAT"
}

# --- 알림함과 결과 시트 (docs/tmux-dev/design/feedback.md) ----------------------------------------
# 시작한 일이 요청과 다르게 끝나면(실패, 일부만 됨) 푸터 한 줄로 끝내지 않고 겹쳐 뜨는 목록(결과 시트)으로 보여 준다.
# 결과는 알림함에 디렉토리 하나로 남긴다. 피커가 살아 있으면 바로 시트를 띄우고 지운다. 피커가 그새 끝났으면 남아서
# 다음에 prefix S·W 를 열 때 시트가 먼저 뜬다 (본 것은 지운다). 성공만 한 일은 알림함에 넣지 않는다 (푸터로 충분하다).
# 알림 디렉토리: title(한 줄) · items(항목 한 줄씩: 상태 US 이름 US 요약 US 세션 US 열 경로) · detail.<N>(N 번째 항목의
# 미리보기) · ready(다 썼다는 표시. 쓰는 중인 것은 읽지 않는다). 상태는 fail | warn | skip | ok.
# 열 경로는 시트에서 enter 로 열 워크트리다(아직 있을 때만. 없으면 빈 칸이고 enter 는 닫기와 같다).
TMUX_DEV_NOTICES="${TMUX_DEV_NOTICES:-${TMUX_DEV_HISTORY%/*}/notices}"
notice_new() {  # 새 알림 디렉토리를 만들고 경로를 출력한다
  mkdir -p "$TMUX_DEV_NOTICES" && mktemp -d "$TMUX_DEV_NOTICES/$(date +%Y%m%d-%H%M%S).XXXXXX"
}
notice_pending() {  # 다 쓴 알림들 (오래된 것부터)
  local d
  for d in "$TMUX_DEV_NOTICES"/*/; do [ -f "${d}ready" ] && printf '%s\n' "${d%/}"; done
  return 0
}
notice_start_bind() {  # 남은 알림이 있으면 start 이벤트에 붙일 액션 (+ 로 시작). 상태 notices 에 목록을 남긴다
  local list; list=$(notice_pending)
  [ -n "$list" ] || return 0
  printf '%s\n' "$list" > "$TMUX_DEV_STATE/notices"
  printf '+execute(%s --notice-sheet)+transform(%s --after-notice)' "$SELF" "$SELF"
}
notice_rows() {  # 상태 notices 의 알림들 → 시트의 행 "<표시>\t<detail 파일>\t<세션>\t<경로>". 문제 있는 것이 위로
  local d n st name sum ses path icon want
  for want in fail warn skip ok; do
    while IFS= read -r d; do
      [ -f "$d/items" ] || continue
      n=0
      while IFS=$US read -r st name sum ses path; do
        n=$((n + 1)); [ "$st" = "$want" ] || continue
        case $st in fail) icon="${Y}✗${R}" ;; warn) icon="${Y}!${R}" ;; skip) icon="${D}–${R}" ;; *) icon="${G}✓${R}" ;; esac
        printf '%s %-24s %s\t%s\t%s\t%s\n' "$icon" "$name" "$sum" "$d/detail.$n" "$ses" "$path"
      done < "$d/items"
    done < "$TMUX_DEV_STATE/notices"
  done
}
notice_title() {  # 시트 제목: 알림 하나면 그 제목, 여럿이면 몇 개인지
  local n=0 d title=""
  while IFS= read -r d; do n=$((n + 1)); [ -f "$d/title" ] && IFS= read -r title < "$d/title"; done < "$TMUX_DEV_STATE/notices"
  if [ "$n" -gt 1 ]; then printf '%s earlier results' "$n"; else printf '%s' "${title:-result}"; fi
}
notice_sheet() {  # execute 안에서 돈다. 다 보면(enter·esc) 그 알림들을 지운다. enter 로 고른 것은 상태 notice_open
  [ -s "${TMUX_DEV_STATE:-/nonexistent}/notices" ] || return 0
  st_del notice_open
  style_opts
  fzf --ansi --delimiter '\t' --with-nth 1 --no-sort "${STYLE[@]}" --border-label " $(notice_title) " \
      --prompt 'result> ' --footer "${D}enter open its worktree (if it is still there) · esc back${R}" --footer-border line \
      --preview "$SELF --notice-preview {2}" --preview-window 'right,60%,border-left,wrap' \
      --bind 'esc:abort' \
      --bind "enter:transform($SELF --notice-pick {3} {4})" \
      --bind "double-click:transform($SELF --notice-pick {3} {4})" \
      --bind 'alt-p,ctrl-/:change-preview-window(down,50%,border-top,wrap|hidden|right,60%,border-left,wrap)' \
      < <(notice_rows) > /dev/null || true
  local d
  while IFS= read -r d; do [ -f "$d/ready" ] && rm -rf "$d"; done < "$TMUX_DEV_STATE/notices"   # 알림 디렉토리만 (ready 가 표지)
  st_del notices
}
notice_preview() { [ -f "${1:-}" ] && cat "$1"; return 0; }
notice_pick() {  # 시트의 enter: $1 세션 $2 경로. 그 워크트리가 아직 있으면 열기로 고르고, 없으면 닫기만
  if [ -n "${2:-}" ] && [ -d "$2" ]; then st_set notice_open "${1:-}$US$2"; fi
  printf 'accept'
}
on_after_notice() { st_get notice_open; [ -n "$ST" ] && printf 'accept'; return 0; }   # 시트에서 열기를 골랐으면 피커도 끝낸다
# 피커가 끝난 뒤: 시트에서 고른 워크트리의 창을 연다 (prefix W 의 셸 호출과 같은 길. 그 세션이 없으면 지금 세션에). 열었으면 0
notice_open_after() {
  st_get notice_open; [ -n "$ST" ] || return 1
  local session path; IFS=$US read -r session path <<< "$ST"
  frame_on "open · $(home_disp "$path")"
  [ -n "$session" ] && ! tmux has-session -t "=$session" 2>/dev/null && session=""
  env -u TMUX_DEV_STATE "$LIB/../libexec/tmux-dev-worktree" ${session:+-t "$session"} "$path"
  [ -n "$session" ] && tmux switch-client ${TMUX_DEV_CLIENT:+-c "$TMUX_DEV_CLIENT"} -t "=$session" 2>/dev/null
  return 0
}

# --- 콜백 도구 -------------------------------------------------------------------
# 커서 항목이 그사이 사라졌다 (탐색 결과 캐시를 켜면 지운 디렉토리가 다음 탐색까지 목록에 남는다. lib/dirs.sh).
# 사라졌으면 안내 액션을 출력하고 0. 고르기(enter·alt-l)와 위치 피커가 만들기·열기 전에 본다
stale_pick() {
  [ -n "${1:-}" ] && [ ! -d "$1" ] || return 1
  nope "${Y}no longer exists: $(home_disp "$1")${R} ${D}· the list came from the cache and is refreshed for next time${R}"
}
nope() { printf 'bell+%s' "$(act change-footer "$1")"; }   # 할 일이 없을 때: 벨과 안내만
search_action() {  # 경로 모양 검색어 → 경로 접두 일치. /Users/<나>/... 도 ~/... 로 맞춘다. 공백은 fzf 검색 문법대로 \ 로
  local q=$1
  case $q in "$HOME") q='~' ;; "$HOME"/*) q="~${q#"$HOME"}" ;; esac
  q=${q// /\\ }
  printf 'search:^%s' "$q"    # search: 꼴은 액션 줄의 맨 끝이어야 한다
}

# --- 확인 목록 (실행 전에 한 번 겹쳐 뜬다) ----------------------------------------------
# 규칙 (session-picker.md "확인 목록"):
#   - 키는 대상을 정한다: enter 는 고른 항목, alt-enter 는 친 것.
#   - 디스크에 무언가 남는 동작(디렉토리·저장소·워크트리·브랜치)은 어느 키로 왔든 실행 전에 겹친 목록을 정확히 한 번 거친다.
#     물을 것이 있으면(위치) 그 목록이 확인을 겸하고, 없으면 이 목록이 뜬다. 두 번 묻지 않는다.
#   - alt-enter 는 늘 한 번 거친다. 친 것은 이미 있을 수도, 새로 만들어야 할 수도 있어서 무슨 일이 일어날지 먼저 보인다.
# 행은 "할 수 있는 일" 들(대개 하나, 새 브랜치는 시작점마다 하나)과 맨 끝의 back. 제목이 상황을, 미리보기가 만들 것을 말한다.
# 고르는 행이 할 일을 다 말하므로 고르는 것이 곧 확인이다 ("정말요?" 를 다시 묻지 않는다). esc 와 back 은 한 단계 뒤로.
# 부른 쪽이 정의한다: confirm_title · confirm_rows("<표시>\t<id>" 줄들. back 은 여기서 붙인다) · confirm_preview <id> ·
#   on_after_confirm(메인 목록으로 돌아왔을 때. 상태 confirm_pick 이 있으면 결정한다)
# 상태: target(대상. 부른 쪽이 쓴다) · confirm_pick(고른 행의 id. esc·back 이면 없다)
confirm_open() { st_del confirm_pick; printf 'execute(%s --choose-confirm)+transform(%s --on after-confirm)' "$SELF" "$SELF"; }
choose_confirm_step() {  # execute 안에서 돈다
  style_opts
  fzf --ansi --delimiter '\t' --with-nth 1 --no-sort "${STYLE[@]}" --border-label " $(confirm_title) " \
      --prompt 'confirm> ' --footer "${D}enter choose · esc back${R}" --footer-border line \
      --preview "$SELF --confirm-preview {2}" --preview-window 'right,55%,border-left' \
      --bind 'esc:abort' \
      --bind "enter:transform($SELF --on confirm-pick {2})" \
      --bind "double-click:transform($SELF --on confirm-pick {2})" \
      --bind 'alt-p,ctrl-/:change-preview-window(down,40%,border-top|hidden|right,55%,border-left)' \
      < <(confirm_rows; printf '%s\t%s\n' "back ${D}· do nothing${R}" back) > /dev/null || true
}
on_confirm_pick() { case ${1:-} in ''|back) printf 'abort' ;; *) st_set confirm_pick "$1"; printf 'accept' ;; esac; }
confirm_back_preview() { echo "${D}nothing happens: back to the list (esc does the same)${R}"; }
# 경로를 쳐서 alt-enter 를 눌렀을 때의 확인 목록 내용. prefix S 와 prefix W 의 디렉토리 모드가 같이 쓴다.
#   대상: 종류 pathnew(없는 경로 → 만든다) | pathopen(있는 경로 → 연다), 경로, 사정(dir | repo | open | worktree)
# 이름을 쳤을 때는 위치 목록이 확인을 겸하므로 이 목록이 뜨지 않는다. 경로를 치면 물을 것이 없어서, 전에는 푸터가 미리
# 알리고 바로 만들었다. 디스크에 남는 것은 목록을 한 번 거친다는 규칙에 맞춰 여기를 거친다. 있는 경로도 거친다:
# alt-enter 는 "친 것" 이라 무엇이 될지(만든다 / 이미 있어서 연다) 먼저 알린다. 있는 경로를 묻지 않고 여는 길은 enter 다.
path_confirm_title() {  # $1 종류 $2 경로 $3 사정
  local d; d=$(home_disp "$2")
  case $1:$3 in
    pathnew:repo)      printf 'new repository %s' "$d" ;;
    pathnew:*)         printf 'new directory %s' "$d" ;;
    pathopen:worktree) printf '%s already exists · a worktree' "$d" ;;
    pathopen:*)        printf '%s already exists' "$d" ;;
  esac
}
path_confirm_rows() {  # $1 종류 $2 경로 $3 사정
  local d; d=$(home_disp "$2")
  case $1:$3 in
    pathnew:repo) printf '%s\t%s\n' "create $d ${D}· git init${R}" create ;;
    pathnew:*)    printf '%s\t%s\n' "create $d" create ;;
    pathopen:*)   printf '%s\t%s\n' "open $d" open ;;
  esac
}
path_confirm_preview() {  # $1 종류 $2 경로 $3 사정 $4 행 id $5 모드(repo | dir: 다시 판정할 때 쓴다)
  [ "${4:-}" = back ] && { confirm_back_preview; return 0; }
  if [ "$1" = pathopen ]; then
    echo "${D}nothing to create: it opens${R}"; echo
    dir_preview "$2"; return 0
  fi
  classify "$2" "${5:-dir}"   # 목록을 보는 사이에 바뀌었을 수 있다
  case $J_KIND in
    create)
      if [ "$J_CREATE" = repo ]; then echo "${B}creates a repository${R} ${D}· a new directory on disk${R}"
      else echo "${B}creates a directory${R} ${D}· stays on disk${R}"; fi
      echo
      echo "path     $(home_disp "$J_PATH")"
      [ -n "$J_EXTRA" ] && echo "         ${D}$J_EXTRA${R}"
      # 쓸 레이아웃은 만든 뒤 그 디렉토리에서 정한다 (resolve_layout). 새 저장소는 자기 설정이 비어 있어 전역 값이고,
      # 디렉토리는 어느 저장소 안에 만들면 그 저장소의 값을 물려받는다. 아직 없는 경로이므로 있는 가장 가까운 조상으로 본다
      local at=$J_PATH
      if [ "$J_CREATE" = dir ]; then while [ ! -d "$at" ] && [ "$at" != / ]; do at=${at%/*}; [ -n "$at" ] || at=/; done; fi
      st_get layout; layout_effective "$ST" "$at"
      echo "layout   $LAYOUT_NAME ${D}($LAYOUT_SRC)${R}" ;;
    open|worktree) echo "${Y}it exists now${R} ${D}· it will be opened, nothing is created${R}" ;;
    *) echo "$J_SAY" ;;
  esac
  return 0
}

# --- 레이아웃 설정 화면 (메인 목록의 alt-l 로 겹쳐 뜬다) ----------------------------------
# 레이아웃은 동작이 아니라 설정이다 (session-picker.md "레이아웃은 설정이다"). 이 화면은 아무것도 열지 않는다:
#   enter      이 피커가 떠 있는 동안 쓸 레이아웃을 정하고 메인 목록으로 돌아간다. 그 뒤 enter 든 alt-enter 든, 새로 생기는
#              창·세션에 그 레이아웃을 쓴다 (이미 열린 창으로 갈 때는 쓸 곳이 없다). 메인 목록의 제목에 "layout: 이름" 이 붙는다.
#              맨 위의 default 행은 고른 것을 풀고 기본값으로 되돌린다
#   alt-enter  기본값으로 저장한다. 저장소가 있으면(상태 layout_repo) 어디에 저장할지 한 번 묻는다: 이 저장소 / 전역.
#              저장은 저장만 한다: 이번에 쓸 값(상태 layout)은 건드리지 않는다. 저장소 A 의 기본값을 바꾼 것이 같은
#              피커에서 이어 여는 저장소 B 에 묻어가면 안 된다
# 전에는 alt-l 이 "레이아웃을 골라서 연다" 였고 위치·만들기 목록에도 alt-l 이 있었다. 레이아웃은 enter / alt-enter 와
# 다른 축이라 어느 목록에나 끼어들었고, 이미 열린 항목에서는 묻고 나서 쓰지 않았다. 설정으로 빼면 다른 목록은 한 가지만 묻는다.
# 상태: layout(이번에 쓸 이름. 없으면 기본값) · layout_repo(저장할 수 있는 저장소. 부른 쪽의 on_layout 이 정한다)
#       layout_save(저장하려는 이름) · layout_said(메인 목록의 푸터에 보일 저장 결과)
layout_label() { st_get layout; [ -n "$ST" ] && printf ' · layout: %s' "$ST"; return 0; }   # 메인 목록 제목의 뒷부분
layout_rows() {  # "<이름>\t<맞춘 이름>\t<표시와 설명>" (첫 칸은 콜백용이고 보이지 않는다). 표시: 이번에 쓰는 것(●), 기본값인 것.
  # 표시는 설명 앞에 둔다 (좁은 화면에서 뒤가 잘린다)
  local cur repo n d mark w=7
  st_get layout; cur=$ST; st_get layout_repo; repo=$ST
  layout_effective "" "$repo"
  while IFS=$'\t' read -r n d; do [ "${#n}" -gt "$w" ] && w=${#n}; done < <(layout_list)
  mark=" "; [ -z "$cur" ] && mark="${G}●${R}"
  printf '%s\t%-*s\t%s %s\n' default "$w" default "$mark" "${D}$LAYOUT_NAME ($LAYOUT_SRC)${R}"
  while IFS=$'\t' read -r n d; do
    mark=" "; [ "$n" = "$cur" ] && mark="${G}●${R}"
    [ "$n" = "$LAYOUT_NAME" ] && d="${D}default ·${R} $d"
    printf '%s\t%-*s\t%s %s\n' "$n" "$w" "$n" "$mark" "$d"
  done < <(layout_list)
}
layout_preview() {  # $1 이름 (default 면 기본값의 그림)
  local repo n=${1:-}; st_get layout_repo; repo=$ST
  layout_effective "" "$repo"
  if [ "$n" = default ]; then
    n=$LAYOUT_NAME
    echo "${B}$n${R} ${D}· the $LAYOUT_SRC default${R}"
    if [ -n "$repo" ]; then echo "${D}for $(home_disp "$repo")${R}"; fi
    echo
  fi
  layout_art "$n" || true
  echo
  echo "${D}applies to windows and sessions created from this picker${R}"
}
choose_layout_step() {  # execute 안에서 돈다. 고른 것은 상태에 남는다 (esc 면 아무것도 바꾸지 않는다)
  local cur start=1 i=1 n _d
  st_get layout; cur=$ST
  while IFS=$'\t' read -r n _d; do [ "$n" = "$cur" ] && start=$i; i=$((i + 1)); done < <(printf 'default\t\n'; layout_list)
  style_opts
  fzf --ansi --delimiter '\t' --with-nth 2,3 --nth 1 --no-sort "${STYLE[@]}" --border-label ' layout for new windows ' \
      --prompt 'layout> ' --footer "${D}enter use this time · alt-enter save as default · esc back${R}" --footer-border line \
      --preview "$SELF --layout-preview {1}" --preview-window 'right,50%,border-left' \
      --bind "load:pos($start)" --bind 'esc:abort' \
      --bind "enter:transform($SELF --on layout-pick {1})" \
      --bind "double-click:transform($SELF --on layout-pick {1})" \
      --bind "alt-enter:transform($SELF --on layout-save {1})" \
      --bind 'alt-p,ctrl-/:change-preview-window(down,50%,border-top|hidden|right,50%,border-left)' \
      < <(layout_rows) > /dev/null || true
}
on_layout_pick() {  # 설정 화면의 enter: 이번에 쓸 레이아웃
  case ${1:-} in
    '') printf 'bell' ;;
    default) st_del layout; printf 'accept' ;;
    *) layout_index "$1" || { printf 'bell'; return; }; st_set layout "$1"; printf 'accept' ;;
  esac
}
layout_write() {  # $1 이름 $2 repo | global → git config 에 쓰고 결과를 상태 layout_said 에
  local repo; st_get layout_repo; repo=$ST
  if [ "$2" = repo ] && [ -n "$repo" ]; then
    git -C "$repo" config tmux-dev.layout "$1" || return 1
    st_set layout_said "${G}saved${R} · $1 is the default layout for $(home_disp "$repo")"
  else
    git config --global tmux-dev.layout "$1" || return 1
    st_set layout_said "${G}saved${R} · $1 is the global default layout ${D}(repositories with their own keep it)${R}"
  fi
}
on_layout_save() {  # 설정 화면의 alt-enter: 저장소가 있으면 어디에 저장할지 묻고, 없으면 전역에 바로
  local repo
  case ${1:-} in ''|default) nope "${Y}pick a layout to save${R} ${D}· the default row only clears this picker's choice${R}"; return ;; esac
  layout_index "$1" || { printf 'bell'; return; }
  st_set layout_save "$1"; st_del layout_said
  st_get layout_repo; repo=$ST
  if [ -n "$repo" ]; then printf 'execute(%s --choose-layout-scope)+transform(%s --on layout-after-scope)' "$SELF" "$SELF"; return; fi
  if layout_write "$1" global; then printf 'accept'; else nope "${Y}could not save${R}"; fi
}
choose_layout_scope_step() {  # 저장할 곳: 이 저장소 / 전역. 고르면 바로 쓴다 (esc 면 설정 화면으로)
  local name repo; st_get layout_save; name=$ST; st_get layout_repo; repo=$ST
  style_opts
  fzf --ansi --delimiter '\t' --with-nth 1 --no-sort "${STYLE[@]}" --border-label " save '$name' as the default: where? " \
      --prompt 'save> ' --footer "${D}enter save · esc back${R}" --footer-border line \
      --bind 'esc:abort' \
      --bind "enter:transform($SELF --on layout-scope-pick {2})" \
      --bind "double-click:transform($SELF --on layout-scope-pick {2})" \
      < <(printf '%s\t%s\n' "this repository ${D}· $(home_disp "$repo")${R}" repo \
                            "global ${D}· every repository without its own${R}" global) > /dev/null || true
}
on_layout_scope_pick() {  # $1 repo | global
  local name; st_get layout_save; name=$ST
  case ${1:-} in repo|global) ;; *) printf 'bell'; return ;; esac
  [ -n "$name" ] || { printf 'bell'; return; }
  if layout_write "$name" "$1"; then printf 'accept'; else nope "${Y}could not save${R}"; fi
}
on_layout_after_scope() { st_get layout_said; [ -n "$ST" ] && printf 'accept'; return 0; }   # 저장했으면 설정 화면도 닫는다
# 메인 목록으로 돌아왔을 때: 제목에 고른 레이아웃을 붙이고, 저장했으면 푸터에 결과를 보인다. main_label 은 부른 쪽이 정의한다
on_after_layout() {
  local out; out=$(act change-border-label "$(main_label)")
  st_get layout_said
  if [ -n "$ST" ]; then st_del layout_said layout_save; out+="+$(act change-footer "$ST")"; fi
  printf '%s' "$out"
}

# --- 위치 피커 (alt-enter 로 겹쳐 뜬다) ------------------------------------------------
# 행은 메인 목록과 같은 꼴. 최근에 무언가를 만든 부모(◷) → 커서 항목의 부모(↳) → 디렉토리 탐색(SCAN_ROOT 아래).
# LOC_ROOT 가 있으면 최근 부모·커서 옆도 그 아래만 (prefix W 의 subdirectory 모드). 없으면 제한 없음 (prefix S).
under_loc_root() { [ -z "${LOC_ROOT:-}" ] && return 0; case $1 in "$LOC_ROOT"|"$LOC_ROOT"/*) return 0 ;; *) return 1 ;; esac; }
loc_rows() {
  {
    local p n=0
    while IFS= read -r p; do [ "$n" -lt "$RECENT_MAX" ] || break; [ -d "$p" ] && under_loc_root "$p" || continue; row "$p" "${D}◷${R}"; n=$((n + 1)); done < <(hist_paths "$TMUX_DEV_PARENTS")
    st_get near; [ -n "$ST" ] && [ -d "$ST" ] && under_loc_root "$ST" && row "$ST" "${D}↳ next to the item${R}"
    [ -n "${LOC_ROOT:-}" ] && row "$LOC_ROOT" "${D}⌂ session directory${R}"   # 탐색은 그 아래만 나오므로 시작점 자체를 넣는다
    dir_rows
  } | awk -F'\t' '!seen[$3]++ { print; fflush() }'
}
loc_preview() {  # $1 고를 부모 → 만들어질 경로와 판정, 그 아래 부모의 내용
  local mode name; st_get name; name=$ST; st_get mode; mode=${ST:-repo}
  [ -d "${1:-}" ] || return 0
  classify "$1/$name" "$mode"
  case $J_KIND in
    create)  printf '%swill create%s  %s\n' "$B" "$R" "$(home_disp "$J_PATH")"; printf '%s\n' "$J_EXTRA" ;;
    open|worktree) printf '%salready exists%s  %s  %s(enter opens it)%s\n' "$Y" "$R" "$(home_disp "$J_PATH")" "$D" "$R" ;;
    *) printf '%s\n' "$J_SAY" ;;
  esac
  echo; dir_preview "$1"
}
on_loc_enter() {  # 위치 피커의 enter: 만들 수 있으면(또는 이미 있으면) 고르고 끝, 막히면 안내
  local mode name; st_get name; name=$ST; st_get mode; mode=${ST:-repo}
  [ -n "${1:-}" ] || { printf 'bell'; return; }
  stale_pick "$1" && return
  classify "$1/$name" "$mode"
  [ "$J_KIND" = block ] && { nope "$J_SAY"; return; }
  st_set loc "$1"; printf 'accept'
}
choose_location_step() {  # execute 안에서 돈다. 고른 부모는 상태 loc 에 남는다 (esc 면 남기지 않는다)
  local name what="directory"; st_get name; name=$ST; st_get mode; [ "${ST:-repo}" = repo ] && what="repository"
  style_opts
  fzf --ansi --delimiter '\t' --with-nth 1,2 --nth 1 --tabstop 2 --scheme path --tiebreak pathname,index \
      "${STYLE[@]}" --border-label " new $what '$name': where? " --prompt 'location> ' \
      --footer "${D}enter create here · esc back${R}" --footer-border line \
      --preview "$SELF --loc-preview {3}" --preview-window 'right,45%,border-left' \
      --bind 'change:first' --bind 'esc:abort' \
      --bind "enter:transform($SELF --on loc-enter {3})" \
      --bind "double-click:transform($SELF --on loc-enter {3})" \
      --bind 'alt-p,ctrl-/:change-preview-window(down,40%,border-top|hidden|right,45%,border-left)' \
      < <(loc_rows) > /dev/null || true
}
