#!/usr/bin/env bash
# agent-state tmux 어댑터. tmux.conf 의 `run-shell <이 파일>` 이 한 번 실행한다 (7번 섹션의 "확장").
# 에이전트 훅(claude-plugins/agent-state)이 패널에 써 둔 사용자 옵션(@agent_state 등)을 읽어 보여 주기만 한다.
# 계약과 설계: docs/agent-state.md
#
# tmux.conf 의 상태바·탭·패널 테두리(기본 층)는 이 어댑터를 모른다. 기본 층이 비워 둔 확장 슬롯(@slot_*)에
# 이 어댑터가 자기 조각의 참조를 등록하고, 기본 층은 그 자리를 펼칠 뿐이다 (슬롯 계약: tmux.conf 4번 섹션 "확장 슬롯").
#
# 만드는 것 (조각의 내용은 아래 옵션에, 슬롯에는 그 참조만 넣는다. 끄면 옵션이 비어 아무것도 그리지 않는다)
#   @agent_badge        → @slot_tab        탭용. 그 윈도우의 모든 패널 중 가장 급한 상태 하나 (+ 대기 개수)
#   @agent_tab_alert    → @slot_tab_alert  탭의 주의 단계. 대기가 있는 윈도우는 attn, 오류는 err, 아니면 빈 값.
#                                          기본 층이 그 탭의 글자를 신호색으로 쓴다 (어떻게 칠할지는 기본 층이 정한다)
#   @agent_summary      → @slot_right      상태바용. 모든 세션을 통틀어 상태별 개수 "◆2 ✘1 ✔1 ⋯3" (0 인 것은 뺀다).
#                                          기본 층에 알약이 있으면 로봇 아이콘과 함께 알약 하나에 담는다
#   @agent_pane_badge   → @slot_pane       패널 테두리용. 그 패널의 상태
#   @agent_st           패널의 상태 식: @agent_state 가 있으면 그것, 없으면 진행 표시 #{pane_pb_state} 에서 (위 모든 조각이 쓴다)
#                       — 백그라운드 세션은 자기 tty 로 OSC 9;4 를 내고 데몬이 붙어 있는 패널로 넘겨 주므로 여기로 잡힌다
#   pane-focus-in 훅    다른 데서 들어오면 그 패널의 done 을 지운다 (봤으므로, bin/agent-state-ack)
#   prefix a            에이전트가 있는 패널만 모은 choose-tree (floating pane). Enter 로 그 패널로 간다
#                       여기서만 idle(○)과 정보 없음(◌ unknown: 에이전트 명령이 떠 있는데 상태가 없다)까지 보여 준다
#   prefix M-a          나를 기다리는 다음 패널로 바로 가기 (waiting → error → done, 오래된 것부터)
#   prefix M-A          지금 패널의 표시 지우기 (Esc 로 거절·중단하면 훅이 오지 않아 남는 표시용)
#   @agent_cmds         에이전트로 보는 패널 명령의 정규식 (아래 @agent-state-agent-cmds 를 풀어 둔 것. status 가 읽는다)
#   prefix : agent-status   아래 하위 명령의 별칭 (command-alias[111]. 결과는 패널 위에 뜬다)
#
# 묻는 명령 (읽기만 한다. 셸에서는 이 파일의 경로로, tmux 안에서는 위 별칭으로)
#   agent-state.tmux status   설치 점검: 플러그인·훅·어댑터·패스스루·지금 패널 (bin/agent-state-status 머리말)
#   에이전트가 있는 패널의 목록은 prefix a 가 보여 준다. 스크립트는 패널 옵션(@agent_*)을 tmux 에 직접 묻는다.
#
# 켜고 끄기
#   agent-state.tmux off    조각을 비우고 키·훅을 푼다. 화면은 이 어댑터를 처음부터 읽지 않은 것과 같아진다.
#   agent-state.tmux on     다시 켠다.
#   둘 다 스위치 @agent-state-enable 을 적어 둔다. 그래서 끈 뒤 tmux.conf 를 다시 읽어도(prefix R) 꺼진 채로 남는다.
#   인자 없이 부르면(tmux.conf) 스위치를 따른다. 스위치가 없으면 켠다.
#
# 설정 (run-shell 줄보다 앞에서 set -g, 없으면 기본값)
#   @agent-state-enable           on      off 면 아무것도 등록하지 않는다 (위)
#   @agent-state-icon-{running,waiting,done,error}    ⋯ ◆ ✔ ✘
#   @agent-state-icon-{idle,unknown}                  ○ ◌    모아 보기에서만 쓴다
#   @agent-state-color-{running,waiting,done,error}   (아이콘 글자색)   빈 값 = 색 안 바꿈
#   @agent-state-color-{idle,unknown}                 기본 @c_sub @c_dim (없으면 #a6adc8 #7f849c). 모아 보기에서만
#   @agent-state-agent-cmds       (정규식) 모아 보기에서 "정보 없음" 으로 잡을 패널 명령(#{pane_current_command}).
#                                 기본값은 아래 cmds_re. Claude Code 는 명령 이름이 버전 숫자(2.1.330)로 보인다.
#                                 빈 값이면 정보 없음을 찾지 않는다
#                                 기본값은 tmux.conf 팔레트의 신호색 @c_run @c_attn @c_ok @c_err 이다 (참조로 넣으므로
#                                 팔레트를 바꾸면 따라간다). 팔레트가 없는 설정에서는 #3b9eff #ffc400 #22e06b #ff3d5a.
#                                 탭의 글자를 쓰는 신호색은 여기가 아니라 기본 층이 정한다 (@c_attn, @c_err).
#   @agent-state-tab-paint        on      off 면 탭에 주의 단계를 올리지 않는다 (아이콘만. 칠하는 것은 기본 층의 탭 글자)
#   @agent-state-icon-summary     (로봇)  상태바 요약 알약의 머리 아이콘. 기본 층에 알약이 없으면 쓰지 않는다
#   @agent-state-color-summary    기본 @c_sub (없으면 #a6adc8)
#   @agent-state-clear-on-focus   on      off 면 done 을 들어와도 지우지 않는다 (다음 프롬프트까지 남는다)
#   @agent-state-tree-key         a       빈 값이면 묶지 않는다
#   @agent-state-jump-key         M-a
#   @agent-state-clear-key        M-A
#   @agent-state-tree-size        85%,75% 모아 보기 창의 너비,높이
#   @agent-state-progress         on      off 면 진행 표시(OSC 9;4)를 상태로 읽지 않는다 (다른 프로그램의 진행 표시를 빼고 싶을 때)
# 비용: 주기 작업(#())이나 상주 프로세스가 없다. 포맷은 tmux 가 다시 그릴 때 안에서 계산하고, 스크립트는 키를 누르거나
#       done 패널에 들어갈 때만 뜬다.
set -eu
DIR=$(cd "$(dirname "$0")" && pwd)
# 묻는 명령은 옵션을 읽거나 쓰기 전에 가른다 (다시 읽기가 돌지 않게). 모르는 인자로는 아무것도 하지 않는다.
case "${1:-}" in
  status) shift; exec "$DIR/bin/agent-state-status" "$@" ;;
  ''|on|off) ;;
  -h|--help) sed -n '2,/^set -eu$/{/^set -eu$/d;s/^# \{0,1\}//;p;}' "$0"; exit 0 ;;
  *) echo "usage: agent-state.tmux [on | off | status]" >&2; exit 2 ;;
esac
# opt: 설정 안 했으면 기본값, 빈 값으로 설정했으면 빈 값 (키를 끌 때). -v 없이 물으면 설정 안 한 옵션은 아무 줄도 안 나온다.
opt() { if [ -n "$(tmux show-option -gq "$1")" ]; then tmux show-option -gqv "$1"; else printf '%s' "$2"; fi; }
optd() { local v; v=$(tmux show-option -gqv "$1"); printf '%s' "${v:-$2}"; }   # 빈 값도 기본값으로
# tok: 기본 층에 팔레트 토큰이 있으면 그 참조(#{@c_x})를, 없으면 내 기본값을 낸다.
tok() { if [ -n "$(tmux show-option -gqv "$1")" ]; then printf '#{%s}' "$1"; else printf '%s' "$2"; fi; }
# reg: 슬롯에 참조를 덧붙인다. 이미 들어 있으면 다시 넣지 않는다 (이 스크립트만 다시 돌려도 쌓이지 않게).
reg() { local cur; cur=$(tmux show-option -gqv "$1"); case $cur in *"$2"*) ;; *) tmux set-option -ga "$1" "$2" ;; esac; }

key_tree=$(opt @agent-state-tree-key a)
key_jump=$(opt @agent-state-jump-key M-a)
key_clear=$(opt @agent-state-clear-key M-A)

# unbind_mine: 이 어댑터가 묶은 키만 푼다. 꺼 둔 머신에서는 tmux.conf 를 읽을 때마다 unload 가 도는데, 그때 같은 키에는
# 사용자가 tmux.local.conf 에서 묶은 것이 있을 수 있다. 아래 bind-key 의 -N 설명이 모두 "(agent-state)" 로 끝나는 것으로 가린다.
unbind_mine() {
  [ -n "$1" ] || return 0
  case $(tmux list-keys -N -T prefix "$1" 2>/dev/null) in *'(agent-state)') tmux unbind-key "$1" 2>/dev/null || true ;; esac
}
# 끄기: 조각을 비우고 키·훅을 푼다. 슬롯에 남은 참조는 빈 값으로 펼쳐진다.
unload() {
  local o
  for o in @agent_badge @agent_tab_alert @agent_summary @agent_pane_badge @agent_st @agent_cmds; do tmux set-option -g "$o" ''; done
  tmux set-hook -gu 'pane-focus-in[43]'
  tmux set-option -su 'command-alias[110]' 2>/dev/null || true
  tmux set-option -su 'command-alias[111]' 2>/dev/null || true
  unbind_mine "$key_tree"; unbind_mine "$key_jump"; unbind_mine "$key_clear"
}

case "${1:-}" in
  off) tmux set-option -g @agent-state-enable off ;;
  on)  tmux set-option -g @agent-state-enable on ;;
esac
if [ "$(optd @agent-state-enable on)" != on ]; then unload; exit 0; fi

i_run=$(optd @agent-state-icon-running '⋯')
i_wait=$(optd @agent-state-icon-waiting '◆')
i_done=$(optd @agent-state-icon-done '✔')
i_err=$(optd @agent-state-icon-error '✘')
c_run=$(opt @agent-state-color-running "$(tok @c_run '#3b9eff')")
c_wait=$(opt @agent-state-color-waiting "$(tok @c_attn '#ffc400')")
c_done=$(opt @agent-state-color-done "$(tok @c_ok '#22e06b')")
c_err=$(opt @agent-state-color-error "$(tok @c_err '#ff3d5a')")
tab_paint=$(optd @agent-state-tab-paint on)
# 상태바 요약 알약의 머리 아이콘 (기본 층에 알약이 있을 때만 쓴다). 기본은 Nerd Font 의 로봇(U+F06A9).
i_sum=$(optd @agent-state-icon-summary "$(printf '\363\260\232\251')")   # U+F06A9 의 UTF-8 (macOS bash 3.2 는 $'\U' 를 모른다)
c_sum=$(opt @agent-state-color-summary "$(tok @c_sub '#a6adc8')")
# 모아 보기 전용. 탭·상태바·테두리에는 내지 않는다(그 둘은 "할 일 없음" 이라 눈에 띌 이유가 없다).
i_idle=$(optd @agent-state-icon-idle '○')
i_unk=$(optd @agent-state-icon-unknown '◌')
c_idle=$(opt @agent-state-color-idle "$(tok @c_sub '#a6adc8')")
c_unk=$(opt @agent-state-color-unknown "$(tok @c_dim '#7f849c')")
# 정보 없음 = 상태는 없는데 에이전트로 보이는 명령이 패널 전면에 떠 있다 (플러그인을 안 깐 claude, 아직 훅이 안 온 세션,
# ③만 있던 패널을 지운 뒤 등). 포맷만 쓴다(fork 없음). Cursor CLI 는 명령이 node 라 여기로는 못 잡는다(tmux.conf 의 S-Enter 참고).
# 정규식에 쉼표는 쓰지 않는다 (포맷 구분자다).
cmds_re=$(opt @agent-state-agent-cmds '^([0-9]+[.][0-9]+[.][0-9]+|claude|codex|cursor-agent|gemini|opencode|aider)$')
tmux set -g @agent_cmds "$cmds_re"     # status 가 읽는다 (기본값을 두 군데 적지 않게)

# 색을 입힌 아이콘. 뒤의 #[default] 는 그 포맷의 바탕 스타일(window-status-style 등)로 되돌린다.
paint() { if [ -n "$1" ]; then printf '#[fg=%s]%s#[default]' "$1" "$2"; else printf '%s' "$2"; fi; }
# 굵게 + 색. 모아 보기의 상태 글자용 (목록에서 눈에 먼저 들어오게)
paint_b() { if [ -n "$1" ]; then printf '#[fg=%s]#[bold]%s#[default]' "$1" "$2"; else printf '#[bold]%s#[default]' "$2"; fi; }

# 패널의 상태 = 패널 옵션 @agent_state 가 있으면 그것(훅이 자기 패널을 알 때 — 이유까지 있다), 없으면 진행 표시
# #{pane_pb_state} 에서 읽는다(훅이 자기 tty 로 낸 OSC 9;4. 백그라운드 세션은 데몬이 붙어 있는 패널로 넘겨 준다).
#   indeterminate → running, paused → waiting, error → error, normal → done, hidden → 없음
# 다른 프로그램이 낸 OSC 9;4 도 에이전트로 보인다. 원치 않으면 @agent-state-progress off.
if [ "$(optd @agent-state-progress on)" = on ]; then
  st='#{?#{@agent_state},#{@agent_state},#{?#{==:#{pane_pb_state},paused},waiting,#{?#{==:#{pane_pb_state},error},error,#{?#{==:#{pane_pb_state},indeterminate},running,#{?#{==:#{pane_pb_state},normal},done,}}}}}'
else
  st='#{@agent_state}'
fi
tmux set -g @agent_st "$st"     # jump·ack 스크립트와 사람이 쓸 수 있게 (#{E:@agent_st})

# 탭: #{P:…} 로 윈도우의 모든 패널을 훑는다. 활성 패널만 보는 #{@agent_state} 로는 다른 패널의 에이전트를 놓친다.
# #{P:a,b} 의 쉼표는 "활성 패널용 포맷" 구분자라 구분자로 공백을 쓴다.
all="#{P:$st }"
n_wait="#{n:#{P:#{?#{==:$st,waiting},x,}}}"
badge="#{?#{m:*waiting*,$all}, $(paint "$c_wait" "$i_wait#{?#{e|>|:$n_wait,1},$n_wait,}"),"
badge+="#{?#{m:*error*,$all}, $(paint "$c_err" "$i_err"),"
badge+="#{?#{m:*done*,$all}, $(paint "$c_done" "$i_done"),"
badge+="#{?#{m:*running*,$all}, $(paint "$c_run" "$i_run"),}}}}"
tmux set -g @agent_badge "$badge"

# 탭의 주의: 단계만 낸다 (대기 = attn, 오류 = err). 기본 층이 보고 있지 않은 탭의 글자를 그 단계의 신호색으로 쓴다
# (보고 있는 탭은 "여기" 를 보여 주는 원래 색 그대로다).
if [ "$tab_paint" = on ]; then
  tmux set -g @agent_tab_alert "#{?#{m:*waiting*,$all},attn,#{?#{m:*error*,$all},err,}}"
else
  tmux set -g @agent_tab_alert ''
fi

# 상태바 요약: #{S:#{W:#{P:…}}} 로 모든 세션의 모든 윈도우의 모든 패널을 훑어 상태별로 센다. 탭에는 지금 세션의 윈도우만 보이므로
# 다른 세션(다른 프로젝트)의 에이전트가 기다리는 것은 여기서 보인다.
count() { printf '#{n:#{S:#{W:#{P:#{?#{==:%s,%s},x,}}}}}' "$st" "$1"; }
items=''
for s in waiting error done running; do
  case $s in
    waiting) c=$c_wait i=$i_wait ;;
    error)   c=$c_err  i=$i_err ;;
    done)    c=$c_done i=$i_done ;;
    running) c=$c_run  i=$i_run ;;
  esac
  n=$(count "$s")
  items+="#{?#{e|>|:$n,0}, $(paint "$c" "$i$n"),}"
done
# 메타 줄 오른쪽의 조각 규칙(tmux.conf 4번 섹션의 확장 슬롯): 기본 층에 알약(@pill_open)이 있으면 머리 아이콘과 함께 알약 하나에 담고,
# 없으면 예전처럼 "내용 + 공백 둘" 로 낸다. 어느 쪽이든 아무 상태도 없으면 아무것도 내지 않는다.
# 개수마다 앞에 공백이 붙는다. 알약에서는 머리 아이콘과의 간격이 되고, 알약이 없으면 앞 조각의 끝 공백 둘에 한 칸이 더해질 뿐이다.
# any 는 위에서 그리는 네 상태만 센다. idle 은 요약에 나오지 않으므로(모아 보기에서만) 세면 머리 아이콘만 든 빈 알약이 남는다.
any="#{n:#{S:#{W:#{P:#{?#{m/r:^(waiting|error|done|running)$,$st},x,}}}}}"
if [ -n "$(tmux show-option -gqv @pill_open)" ]; then
  summary="#{?#{e|>|:$any,0},#{E:@pill_open}$(paint "$c_sum" "$i_sum")$items#{E:@pill_close},}"
else
  summary="#{?#{e|>|:$any,0},$items  ,}"
fi
tmux set -g @agent_summary "$summary"

pane="#{?#{==:$st,waiting},$(paint "$c_wait" "$i_wait") ,"
pane+="#{?#{==:$st,error},$(paint "$c_err" "$i_err") ,"
pane+="#{?#{==:$st,done},$(paint "$c_done" "$i_done") ,"
pane+="#{?#{==:$st,running},$(paint "$c_run" "$i_run") ,}}}}"
tmux set -g @agent_pane_badge "$pane"

# 슬롯에 등록한다. 기본 층에 슬롯이 없는 설정에서는 옵션만 생기고 아무도 읽지 않는다.
# @slot_tab_alert 는 값 하나짜리라, 비어 있거나 이미 내 것일 때만 쓴다.
reg @slot_tab   '#{E:@agent_badge}'
reg @slot_right '#{E:@agent_summary}'
reg @slot_pane  '#{E:@agent_pane_badge}'
case "$(tmux show-option -gqv @slot_tab_alert)" in
  ''|'#{E:@agent_tab_alert}') tmux set-option -g @slot_tab_alert '#{E:@agent_tab_alert}' ;;
esac

# [43]: 훅은 배열이라 번호 없이 걸면 [0] 에 들어가 다른 설정과 덮어쓰거나, 다시 읽을 때마다 쌓인다. 고정 번호면 둘 다 없다.
if [ "$(optd @agent-state-clear-on-focus on)" = on ]; then
  # 조건이 맞을 때만 스크립트를 띄운다 (패널을 옮길 때마다 프로세스를 만들지 않게).
  tmux set-hook -g 'pane-focus-in[43]' "if -F '#{==:$st,done}' 'run-shell -b \"$DIR/bin/agent-state-ack #{pane_id}\"'"
else
  tmux set-hook -gu 'pane-focus-in[43]'
fi

# 모아 보기: choose-tree 를 floating pane 에서 연다 (tmux man 의 `new-pane -E; choose-tree -hk` 꼴).
#   -f <상태>             에이전트가 있는 패널만. 그런 패널이 없는 윈도우·세션은 트리에서 빠진다
#   -F                    패널 줄 = "아이콘 상태 (이유)  경로", 윈도우·세션 줄 = 이름. 상태는 상태바와 같은 색 + 굵게
#                         (choose-tree 도 줄을 format_draw 로 그려 #[fg=…] 가 먹는다. 커서 줄은 선택 색이 이긴다)
#   -h -k                 모드를 담은 floating pane 은 숨기고, 모드가 끝나면 그 패널을 닫는다
#   new-pane -O + if      이미 떠 있으면 다시 눌러도 쌓이지 않는다 (아래)
# 정렬은 tmux 가 번호·이름·활동 시각만 지원해 "대기 먼저" 는 안 된다. 바로 가기는 prefix M-a.
if [ -n "$key_tree" ]; then
  size=$(optd @agent-state-tree-size '85%,75%')
  fs=$(optd @float-style 'bg=#24253a,fg=default')
  fb=$(optd @float-border-style 'fg=#b4befe')
  fl=$(optd @float-border-lines single)
  st_col="#{?#{==:$st,waiting},$(paint_b "$c_wait" "$i_wait waiting"),"
  st_col+="#{?#{==:$st,error},$(paint_b "$c_err" "$i_err error"),"
  st_col+="#{?#{==:$st,done},$(paint_b "$c_done" "$i_done done"),"
  st_col+="#{?#{==:$st,running},$(paint_b "$c_run" "$i_run running"),"
  st_col+="#{?#{==:$st,idle},$(paint_b "$c_idle" "$i_idle idle"),"
  st_col+="#{?$st,$st,$(paint_b "$c_unk" "$i_unk unknown")}}}}}}"
  # 모아 보기에 넣을 패널: 상태가 있거나(idle 포함), 상태는 없어도 에이전트 명령이 떠 있으면.
  if [ -n "$cmds_re" ]; then pick="#{?$st,1,#{m/r:$cmds_re,#{pane_current_command}}}"; else pick="$st"; fi
  line="#{?pane_format,$st_col#{?@agent_reason, (#{@agent_reason}),}  #{pane_current_path},#{?window_format,#{window_name},#{session_name}}}"
  # 한 번만 뜨게: prefix s·w 는 지금 패널에 choose-tree 를 열고, 이미 그 모드면 tmux 가 다시 열지 않는다(window_pane_set_mode).
  # 여기는 누를 때마다 새 패널을 만드므로 그 보호가 없어 모아 보기 안에서 prefix a 를 다시 누르면 패널이 쌓였다.
  #   -O       modal floating pane (tmux-dev 피커와 같다). 창마다 하나뿐이고 늘 활성 패널이다
  #   if -F    활성 패널이 modal 이면(= 이미 떠 있다) 아무것도 안 한다. 없으면 "window already has a modal pane" 오류가 뜬다
  # 묶을 명령은 if 에 문자열 하나로 넘기고 tmux 가 키를 누를 때 파싱한다. 값마다 작은따옴표로 싼다(값에 작은따옴표는 없다).
  open="new-pane -O -E -x '${size%,*}' -y '${size#*,}' -s '$fs' -S '$fb' -R '$fb' -B '$fl' ; move-pane -P centre ;"
  open+=" choose-tree -hk -f '$pick' -F '$line'"
  tmux bind-key -N "List agent panes (agent-state)" "$key_tree" if-shell -F '#{pane_modal_flag}' '' "$open"
fi
# prefix : agent-status. 번호를 고정해 다시 읽어도 쌓이지 않는다 (100~103 은 tmux.conf 의 resurrect 가 쓴다).
# 110 은 없앤 목록 명령(agent-ls)의 자리였다: 떠 있는 서버에 남은 것을 거둔다.
tmux set-option -su 'command-alias[110]' 2>/dev/null || true
tmux set-option -s 'command-alias[111]' "agent-status=run-shell '$DIR/agent-state.tmux status'"
[ -z "$key_jump" ] || tmux bind-key -N "Jump to the next agent needing attention (agent-state)" "$key_jump" run-shell -b "$DIR/bin/agent-state-jump '#{client_name}' '#{pane_id}'"
[ -z "$key_clear" ] || tmux bind-key -N "Clear the agent mark on this pane (agent-state)" "$key_clear" run-shell -b "$DIR/bin/agent-state-ack '#{pane_id}'"
