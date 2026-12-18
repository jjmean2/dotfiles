# shellcheck shell=bash
# tmux-dev worktree(prefix W) 피커의 "자주 도는" 콜백과 그것이 쓰는 작은 함수들. libexec/tmux-dev-worktree 가 source 한다.
#
# 왜 따로 두나: fzf 의 change 콜백은 동기(transform)로 돌고, 그 시간만큼 fzf 가 다음 키를 받지 못한다. 진입 스크립트는
# 1500줄이 넘고 lib 도 넷이라 bash 가 읽기만 해도 20ms 를 넘겼고(빈 bash 는 2ms), 마커 계산이 CPU 를 쓰는 동안에는 몇 배로
# 늘어 입력이 멈춘 것처럼 느껴졌다. 그래서 진입 스크립트는 --on change|result|enter|marks 를 이 파일과 common.sh·picker.sh
# 만 읽은 뒤 바로 처리하고 끝낸다 (나머지 정의를 읽지 않는다). 여기의 함수는 그 밖의 콜백도 함께 쓴다.
# 그 위에 change 콜백은 디렉토리 모드에서 검색어에 / 나 ~ 가 있을 때만 돈다 (아래 "경로 스위치"). 이름을 칠 때는 0개다.
#
# 규칙: 여기서는 git·tmux 를 띄우지 않는다 (classify 의 없는 경로 판정에서 git 한 번만 예외. result 는 백그라운드다).
# 저장소 변수(MAIN, WT_LIST …)도 쓰지 않는다: 빠른 길에서는 비어 있어 set -u 로 조용히 죽는다. test/tmux-dev/run 이 확인한다.
# 필요한 값은 피커가 뜰 때 상태에 써 둔 것(session, base, root, mode)을 picker_ctx 로 읽는다.

: "${IN_REPO:=}"   # 진입 스크립트의 repo_try 가 저장소를 찾았으면 1. 빠른 길에서는 늘 비어 있다

# --- 경로 스위치 -------------------------------------------------------------------
# prefix S(lib/project-events.sh)와 같은 방식이다. 콜백이 필요한 것은 디렉토리 모드의 경로 모양 검색어(접두 일치로 거른다)
# 뿐이고, 그런 검색어에는 반드시 / 나 ~ 가 있다. worktree 모드는 늘 퍼지라 콜백이 전혀 필요 없다 (feature/x 같은 브랜치
# 이름의 / 로도 켜지지 않는다). fzf 에는 조건문이 없어서 안 쓰는 키 넷을 스위치로 쓴다. unbind 된 키는 trigger 해도 아무 일도 안 한다.
#   KEY_PATH     --on change 를 부른다. 디렉토리 모드에서 검색어에 / 나 ~ 가 있는 동안 켜져 있다
#   KEY_ARM      KEY_PATH 를 켠다. / · ~ · ctrl-y 가 부른다. 디렉토리 모드에서만 켜져 있다
#   KEY_HINT_WT  푸터를 worktree 모드의 키 안내로. worktree 모드에서만 켜져 있다 (정리 결과를 보이는 동안은 꺼 둔다)
#   KEY_HINT_DIR 푸터를 디렉토리 모드의 키 안내로. 디렉토리 모드에서, 경로 모양이 아닌 동안 켜져 있다
# change 는 first+trigger(KEY_HINT_WT,KEY_HINT_DIR,KEY_PATH) 다. 모드를 바꾸는 to_mode 와 피커의 start 가 지금 모드의 것만 켠다.
# shellcheck disable=SC2034  # 진입 스크립트(바인딩, to_mode)가 쓴다
KEY_ARM=f9
KEY_HINT_WT=f10
KEY_HINT_DIR=f11
KEY_PATH=f12

# 콜백·목록·미리보기는 피커가 띄운 것이라 피커가 정해 둔 값을 상태에서 읽는다 (pick 이 쓴 session·base·root). 프로세스를
# 띄우지 않는다. 상태가 없으면(셸에서 부른 --list 등) 아무것도 바꾸지 않는다: 지금 디렉토리, 인자로 받은 값 그대로.
picker_ctx() {
  st_get session; SESSION=${SESSION:-$ST}
  st_get base; BASE=${BASE:-$ST}
  st_get root; [ -n "$ST" ] && [ -d "$ST" ] && cd "$ST"
  return 0
}

default_base() {  # origin/HEAD 가 가리키는 브랜치의 로컬 사본 → main → master → HEAD
  local b
  if b=$(git symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null); then
    b=${b#origin/}; git show-ref -q --verify "refs/heads/$b" && { echo "$b"; return; }
  fi
  for b in main master; do git show-ref -q --verify "refs/heads/$b" && { echo "$b"; return; }; done
  echo HEAD
}

base() { echo "${BASE:-$(default_base)}"; }

modes() { if [ -n "$IN_REPO" ]; then echo worktree subdirectory directory; else echo subdirectory directory; fi; }

cur_mode() { st_get mode; MODE=${ST:-}; [ -n "$MODE" ] || { if [ -n "$IN_REPO" ]; then MODE=worktree; else MODE=subdirectory; fi; }; }

hint() {
  if [ "$1" = worktree ]; then printf '%s' "${D}enter open · alt-enter new · ctrl-x clean up · tab select · ctrl-t merged · alt-m mode · alt-h keys${R}"
  else printf '%s' "${D}enter open · alt-enter new · alt-l layout · alt-m mode · alt-h keys${R}"; fi
}

create_hint() {  # $1 검색어 $2 모드. 걸리는 것이 없을 때 enter 가 보이는 만들기 안내 (alt-enter 는 친 이름으로 만든다)
  local q=${1%/}
  if [ "$2" = worktree ]; then printf '%s' "alt-enter create branch ${B}'$q'${R} from $(base) ${D}· enter open · alt-h keys${R}"
  else printf '%s' "alt-enter create directory ${B}'$q'${R} ${D}· enter open · alt-h keys${R}"; fi
}

footer_now() {  # 지금 모드의 푸터 (검색어에 따라)
  local q=${FZF_QUERY:-}; cur_mode
  if [ "$MODE" != worktree ] && pathish "$q"; then
    if [ "${FZF_MATCH_COUNT:-1}" -eq 0 ]; then classify "$q" dir; printf '%s' "$J_SAY"
    else printf '%s' "enter open the item ${D}· alt-enter create at the typed path${R}"; fi
  else hint "$MODE"; fi   # 이름을 쳤으면 늘 같은 안내: KEY_HINT_* 의 고정 문구와 같아야 한다 (친 이름은 입력창에 이미 있다)
}

path_switch() {  # $1 검색어 → 디렉토리 모드에서 스위치를 그 검색어에 맞추는 액션 (끝에 +)
  if pathish "$1"; then printf 'rebind(%s,result)+unbind(%s)+' "$KEY_PATH" "$KEY_HINT_DIR"; return; fi
  # 경로 모양이 아니어도 / 나 ~ 가 남아 있으면(apps/web) 켜 둔다: 앞 글자를 지우면 그 키 없이도 경로 모양이 된다
  case $1 in */*|*'~'*) printf 'rebind(%s)+' "$KEY_PATH" ;; *) printf 'unbind(%s)+' "$KEY_PATH" ;; esac
  printf 'unbind(result)+rebind(%s)+' "$KEY_HINT_DIR"
}

on_change() {  # KEY_PATH 가 켜져 있을 때만 불린다 (디렉토리 모드). first 와 푸터 안내는 fzf 의 change 바인딩이 이미 했다
  local q=${FZF_QUERY:-}
  cur_mode; [ "$MODE" = worktree ] && { printf 'unbind(%s)' "$KEY_PATH"; return 0; }   # 그럴 일은 없지만 켜져 있었다면 끈다
  # 이전 검색어로 돌던 푸터 판정(result 의 bg-transform)을 버린다. 늦게 끝난 낡은 결과가 덮지 않게. bg-cancel 은 피커가 뜰 때
  # 띄운 백그라운드 fetch 도 끊지만, 그것은 worktree 모드에서만 쓸모가 있다 (이 콜백은 worktree 모드에서 돌지 않는다)
  printf 'bg-cancel+%s' "$(path_switch "$q")"
  if pathish "$q"; then search_action "$q"; else act change-footer "$(hint "$MODE")"; fi
}

# load 이벤트 (목록이 처음 다 들어왔을 때, 그리고 정리 뒤 다시 읽었을 때): 마커를 붙인 목록으로 바꿔 끼운다.
# KEY_HINT_WT 도 다시 켠다: 정리가 검색어를 지울 때 결과 푸터가 키 안내로 덮이지 않게 꺼 둔 것이다 (cleanup_tick)
on_marks() { cur_mode; [ "$MODE" = worktree ] && printf 'rebind(%s)+reload-sync(%s --list worktree --marks)' "$KEY_HINT_WT" "$SELF"; return 0; }

on_result() {  # result 는 디렉토리 모드의 경로 모양 검색어, 그리고 ctrl-t 가 검색어를 지운 뒤에만 묶인다
  st_get select_merged; if [ "$ST" = 1 ]; then st_del select_merged; printf 'unbind(result)+'; select_merged_actions; return 0; fi
  cur_mode; [ "$MODE" != worktree ] && pathish "${FZF_QUERY:-}" && act change-footer "$(footer_now)"; return 0
}

select_merged_actions() {
  local i=0 n=0 out="" _name disp kind _rest
  while IFS=$US read -r _name disp kind _rest; do   # 탭을 US 로 (on_cleanup_many 와 같은 이유)
    i=$((i + 1))
    case $kind in worktree|prunable|branch) ;; *) continue ;; esac
    case $disp in *"${G}merged${R}"*) out+="pos($i)+select+"; n=$((n + 1)) ;; esac   # 색까지 맞춘다: 경로·제목의 "unmerged" 같은 글자에 걸리지 않게
  done < <(tr '\t' '\037' < "$TMUX_DEV_STATE/rows")
  [ "$n" -gt 0 ] || { nope "${Y}nothing merged${R}"; return; }
  printf 'deselect-all+%sfirst+%s' "$out" "$(act change-footer "${G}selected $n merged${R} ${D}· ctrl-x clean up · tab toggle · ctrl-t deselect all${R}")"
}

# --- 고르기 (enter) ---------------------------------------------------------------
# 고르는 것도 상태만 쓰고 fzf 를 끝낸다(accept). 저장소 문맥이 필요 없어 빠른 길에서 돈다: 마커 계산이 git 으로 CPU 를
# 쓰는 동안에도 enter 가 바로 먹게.
busy() { st_get busy; [ "$ST" = 1 ] || return 1; printf 'bell'; }   # 정리 중이면 벨만 (푸터는 틱이 그린다)
decide() {  # $1 종류 $2 경로 $3 브랜치 [$4 만들기 dir] [$5 위치 피커에서 고른 부모] [$6 새 브랜치를 가를 ref] → 결정 파일을 쓰고 fzf 를 끝낸다
  st_get layout   # 이 피커에서 고른 레이아웃 (alt-l 의 설정 화면. lib/picker.sh). 없으면 빈 칸 = 기본값
  st_set decision "$1$US$2$US$3$US$ST$US${4:-}$US${5:-}$US${6:-}"
  printf 'accept'
}
# 워크트리를 만들어야 하는 것, 그리고 alt-enter 로 친 이름은 확인 목록을 겹쳐 띄운다 (lib/picker.sh). 거기서 고르면
# after-confirm 이 결정하고, esc·back 이면 메인 목록이 그대로 남는다.
# $4 는 어떻게 왔나: typed = alt-enter 로 친 이름이 이미 있는 것이었다 (제목이 "이미 있다" 고 알린다), 없으면 행을 골랐다
confirm_target() {  # $1 종류 $2 경로 $3 브랜치 [$4 typed]
  st_set target "$1$US$2$US$3$US${4:-}"
  confirm_open
}
# worktree 모드의 행을 대상으로: 워크트리가 있으면 바로 연다(디스크에 남는 것이 없다). 만들어야 하면 확인 목록
worktree_target() {  # $1 종류 $2 경로 $3 브랜치
  case $1 in
    worktree) decide worktree "$2" "$3" ;;
    prunable|branch|remote) confirm_target "$1" "$2" "$3" ;;
    *) printf 'bell' ;;
  esac
}
# 디렉토리 모드의 열 대상: 커서 항목, 아니면 경로 모양 검색어가 가리키는 있는 디렉토리. 없으면 안내 액션을 출력하고 1
dir_target() {  # $1 커서 항목의 경로
  local q=${FZF_QUERY:-}
  stale_pick "$1" && return 1
  if [ -n "$1" ]; then J_PATH=$1; return 0; fi
  if pathish "$q"; then
    classify "$q" dir
    case $J_KIND in open|worktree) return 0 ;; esac
    nope "$J_SAY"; return 1
  fi
  if [ -n "$q" ]; then nope "${Y}no match${R} · $(create_hint "$q" "$MODE")"; else nope "$(hint "$MODE")"; fi
  return 1
}
on_enter() {  # $1 종류 $2 경로 $3 브랜치
  busy && return
  cur_mode
  if [ "$MODE" = worktree ]; then
    [ -n "${1:-}" ] || { local q=${FZF_QUERY:-}; if [ -n "$q" ]; then nope "${Y}no match${R} · $(create_hint "$q" worktree)"; else nope "$(hint worktree)"; fi; return; }
    worktree_target "$1" "${2:-}" "${3:-}"
  else
    dir_target "${2:-}" || return 0
    decide dir "$J_PATH" ""
  fi
}
