# vim:ft=zsh
# ==============================================================================
# OSC 7 (지금 디렉토리 알림) (zsh): tmux 용
# 위치: ~/.config/shell/terminal/osc7.zsh  (rc.sh 가 terminal/ 을 읽고, 이 파일이 $TMUX 안에서만 적용한다)
# ==============================================================================
#
# 마크: ESC ] 7 ; file://<호스트><경로> BEL   "셸의 지금 디렉토리가 여기다" (iTerm2/Ghostty/kitty/WezTerm/tmux 공통)
#
# 왜: tmux 상태바 왼쪽의 디렉토리 칸(tmux.conf 4번 섹션 [좌측])은 상태바가 다시 그려질 때 바뀐다. tmux 는 셸이 cd 한 것을
#     모르므로, 조용한 셸에서 cd 하면 다음 갱신(status-interval 15초)까지 옛 디렉토리가 남는다 (격리 서버 실측 9~15초).
#     tmux 는 OSC 7 을 받으면 패널의 경로(#{pane_path})를 바꾸고 상태바를 바로 다시 그린다 (같은 실측에서 0초).
#     그래서 cd 할 때마다 OSC 7 을 보낸다. tmux 가 쓰는 것은 "다시 그리기" 이고, 디렉토리 칸은 여전히
#     #{pane_current_path}(프로세스의 실제 디렉토리)를 읽는다. #{pane_path} 를 읽는 설정은 없다.
# 비용: cd 할 때 print 한 번. 프로세스를 띄우지 않는다.
# 경로: 규약은 퍼센트 인코딩을 바라지만 공백만 %20 으로 바꾼다. 받는 쪽(tmux)이 값을 읽지 않고, 다시 그리기만 쓰기 때문이다.
# bash: 쓰지 않아 만들지 않았다. bash 에는 chpwd 가 없어 PROMPT_COMMAND 에서 $PWD 변화를 견줘야 한다.
# 확인 (tmux 안에서):  cd /tmp; tmux display -p '#{pane_path}'   → file://<호스트>/tmp

_osc7_shell_integration() {
    builtin emulate -L zsh -o no_warn_create_global -o no_aliases
    [[ -o interactive ]]     || builtin return 0
    [[ -n $TMUX ]]           || builtin return 0
    (( ! ${+functions[_osc7_chpwd]} )) || builtin return 0   # 이미 로드됨 (source ~/.zshrc 재실행 대비)

    _osc7_chpwd() {
        # TTY 에 직접 쓴다 (stdout 이 리다이렉트돼도 tmux 에 닿게). 실패하면 조용히 넘긴다.
        { builtin print -n "\e]7;file://${HOST}${PWD// /%20}\a" > $TTY } 2>/dev/null
    }
    builtin autoload -Uz add-zsh-hook
    add-zsh-hook chpwd _osc7_chpwd
}
_osc7_shell_integration
builtin unfunction _osc7_shell_integration
