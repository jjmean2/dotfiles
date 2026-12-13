# shellcheck shell=bash
# ==============================================================================
# OSC 133 셸 통합 (bash): tmux, Neovim :terminal, Rex 용
# 위치: ~/.config/shell/terminal/osc133.bash  (rc.sh 가 terminal/ 을 읽고, 이 파일이 $TMUX·$NVIM 안이나 Rex 에서만 적용한다)
# ==============================================================================
#
# osc133.zsh 의 bash 판. 왜 필요한지, 마크의 뜻, tmux·nvim 이 마크로 하는 일은 그 파일 머리말에 있다.
# 여기에는 bash 에서 달라지는 것만 적는다. 두 파일은 코드를 나누지 않는다 (load-dir.sh 가 확장자로 셸을 가려 읽는다).
#
# 마크를 찍는 자리:
#   A / B     PS1 앞뒤에 \[...\] 로 넣는다 (zsh 판의 %{...%} 와 같은 이유: 프롬프트를 다시 그릴 때 함께 다시 찍힌다)
#   P;k=s     PS2 앞
#   C         PS0 (bash 4.4+). 명령을 읽은 직후, 실행 직전에 bash 가 출력하는 프롬프트다. 빈 줄에서는 출력되지 않는다.
#   D;<code>  PROMPT_COMMAND 맨 앞의 _osc133_precmd. C 를 보낸 명령이 끝났을 때만 보낸다
#             (빈 프롬프트에서 Enter·Ctrl-C 를 눌러도 D 가 나가지 않음)
#
# 구현 메모:
#   - bash 에는 zsh 의 preexec 가 없다. DEBUG trap 은 PROMPT_COMMAND 안의 명령마다도 불리고 iTerm2 배포본
#     (bash-preexec)과 부딪치므로 PS0 를 쓴다.
#   - PS0 를 펼칠 때 $( ) 는 서브셸에서 돌아 변수를 바꿀 수 없다. 그래서 "C 를 보냈다" 플래그는 배열 첨자의 산술식으로
#     세운다: ${_osc133_nil[_osc133_running=1]} 은 빈 문자열로 펼쳐지면서 현재 셸에 값을 남긴다.
#   - bash 는 PROMPT_COMMAND 가 끝난 뒤 $? 를 되돌려 주지만, 이 함수는 맨 앞에서 돌므로 뒤의 PROMPT_COMMAND 를 위해
#     받은 종료 코드를 그대로 돌려준다.
#   - 마크는 stderr 로 보낸다. bash 가 PS0·PS1 을 쓰는 곳과 같다.
#   - bash 4.4 미만(macOS 의 /bin/bash 3.2)에는 PS0 가 없어 A/B/P 만 찍는다. 프롬프트 이동([[ ]], tmux previous-prompt)은
#     A 만으로 된다. 출력 시작(C)·종료 코드(D)를 쓰는 것만 빠진다.
#   - tmux·nvim 안에서는 iTerm2 통합 스크립트를 함께 소싱하지 않는다 (iterm2.bash 머리말).
#   - 변수는 export 하지 않는다. 안에서 띄운 bash·zsh 는 자기 조건을 보고 따로 켜진다.
#
# 확인 방법 (tmux·nvim :terminal 안이나 Rex 의 bash 에서):
#   echo "${PS1@Q}" | grep -o '133;[AB]'    → 133;A, 133;B
#   echo "${PS0@Q}"                          → ...133;C...
#   false; (tmux 안이면) tmux display -p '#{pane_command_status}'  → 1

_osc133_shell_integration() {
	[[ $- == *i* ]] || return 0
	[[ -n $TMUX || -n $NVIM || $TERM_PROGRAM == rex ]] || return 0
	[[ -z ${_osc133_loaded-} ]] || return 0 # 이미 로드됨 (source ~/.bashrc 재실행 대비)
	_osc133_loaded=1

	_osc133_mark_a='\[\e]133;A\a\]'
	_osc133_mark_b='\[\e]133;B\a\]'
	_osc133_mark_p='\[\e]133;P;k=s\a\]'
	_osc133_running=0

	_osc133_precmd() {
		local cmd_status=$?
		if ((_osc133_running)); then
			printf '\e]133;D;%s\a' "$cmd_status" >&2
			_osc133_running=0
		fi
		# 매 프롬프트마다 확인해서, 다른 코드가 PS1 을 갈아엎어도 마크를 되살린다
		[[ $PS1 == *"$_osc133_mark_a"* ]] || PS1=$_osc133_mark_a$PS1$_osc133_mark_b
		[[ $PS2 == *"$_osc133_mark_p"* ]] || PS2=$_osc133_mark_p$PS2
		return "$cmd_status"
	}
	PROMPT_COMMAND="_osc133_precmd${PROMPT_COMMAND:+$'\n'$PROMPT_COMMAND}"

	if ((BASH_VERSINFO[0] > 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] >= 4))); then
		# PS0 는 readline 이 그리지 않으므로 \[ \] 로 감싸지 않는다 (감싸면 \001 \002 가 그대로 나간다)
		# shellcheck disable=SC2016 # PS0 를 펼칠 때 평가한다
		PS0='${_osc133_nil[_osc133_running=1]}\e]133;C\a'"${PS0-}"
	fi
}
_osc133_shell_integration
unset -f _osc133_shell_integration
