# tmux-dev 공용 (bash). libexec/ 의 서브커맨드 스크립트가 source 한다.
#
# 파일 위치는 XDG 세 디렉토리에 종류별로 1:1 대응한다. 환경변수로 바꿀 수 있다 (테스트용).
#   설정   $XDG_CONFIG_HOME/tmux-dev/ignore            디렉토리 탐색에서 뺄 경로 (gitignore 문법, 머신별. lib/dirs.sh)
#   상태   $XDG_STATE_HOME/tmux-dev/history            prefix S 피커로 고른 곳 (최근 순)
#   캐시   $XDG_CACHE_HOME/tmux-dev/scan/              디렉토리 탐색 결과 (@tmux-dev-scan-cache 가 on 일 때. lib/dirs.sh. 지워도 된다)
# 워크트리는 tmux-dev 가 만들지 않는다: 워크트리 도구 wtr 가 자기 자리에 만든다 ($XDG_DATA_HOME/wtr/worktrees/<저장소>/<브랜치>.
# git config wtr.root · wtr.location. 저장소의 docs/wtr.md). 머지 판정의 캐시는 git-merged 의 것이다 ($XDG_CACHE_HOME/git-merged/).
TMUX_DEV_IGNORE="${TMUX_DEV_IGNORE:-${XDG_CONFIG_HOME:-$HOME/.config}/tmux-dev/ignore}"
TMUX_DEV_HISTORY="${TMUX_DEV_HISTORY:-${XDG_STATE_HOME:-$HOME/.local/state}/tmux-dev/history}"
TMUX_DEV_CACHE="${TMUX_DEV_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/tmux-dev}"
# 새 윈도우의 레이아웃 (lib/layout.sh). 진입 스크립트가 @tmux-dev-layout 을 환경변수로 넘긴다.
TMUX_DEV_LAYOUT="${TMUX_DEV_LAYOUT:-plain}"

# 색 (fzf --ansi 용)
B=$'\033[1m'; D=$'\033[2m'; G=$'\033[32m'; Y=$'\033[33m'; M=$'\033[35m'; DG=$'\033[2;32m'; R=$'\033[0m'

# 오류: stderr 와 (tmux 안이면) 상태줄 메시지에 함께 적는다. 피커 창은 명령이 끝나면 바로 닫혀 stderr 만으로는 못 본다.
# 피커가 패널이면(prefix S) 키를 누른 클라이언트에 띄운다 (TMUX_DEV_CLIENT, libexec/tmux-dev-open).
# 피커의 실행 화면(테두리를 켠 패널, lib/picker.sh 의 frame_on)이면 패널이 붙잡혀 거기서 읽으므로 상태줄에는 띄우지 않는다.
die() {
  echo "tmux-dev: $*" >&2
  [ -n "${FRAMED:-}" ] && exit 1
  [ -n "${TMUX:-}" ] && tmux display-message ${TMUX_DEV_CLIENT:+-c "$TMUX_DEV_CLIENT"} -d 5000 "tmux-dev: $*" || true
  exit 1
}
expand_tilde() { printf '%s\n' "${1/#\~/$HOME}"; }
abbrev_home()  { case $1 in "$HOME") printf '~\n' ;; "$HOME"/*) printf '~%s\n' "${1#"$HOME"}" ;; *) printf '%s\n' "$1" ;; esac; }
# 디렉토리를 정규화한 절대 경로로. 존재하지 않으면 빈 줄.
canon() { [ -d "$1" ] && (cd "$1" 2>/dev/null && pwd) || true; }
