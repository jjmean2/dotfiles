# vim:ft=zsh
# ==============================================================================
# Rex (zsh): chafa 가 Rex 에서 Kitty graphics 로 그리게 한다
# 위치: ~/.config/shell/terminal/rex.zsh  (rc.sh 가 terminal/ 을 읽는다. 판정은 부를 때마다 한다)
# ==============================================================================
#
# 왜: chafa 는 TERM·TERM_PROGRAM 과 GHOSTTY_BIN_DIR·KITTY_PID 같은 환경 변수로 터미널을 알아보는데
#     xterm-rex / TERM_PROGRAM=rex 는 몰라서 글자 그림(symbols)으로 물러난다. Rex 는 Kitty graphics 에
#     답한다 (a=q 질의에 OK, sixel 은 DA1 에 없음 — 2026-12-13 실측).
#     Rex 는 libghostty 위에 있어서 GHOSTTY_BIN_DIR 만 붙여 주면 chafa 가 Ghostty 로 보고 kitty 로 그린다.
#     tmux 안이면 chafa 가 --passthrough tmux 까지 스스로 켠다 (Ghostty 에서 tmux 안 chafa 가 되던 것도
#     tmux 가 이어받은 GHOSTTY_BIN_DIR 덕이었다).
# 판정: tmux 밖은 TERM_PROGRAM=rex. tmux 안은 지금 붙은 클라이언트의 #{client_termname} 이 xterm-rex 인지 본다.
#       셸이 이어받은 환경은 tmux 서버를 띄운 터미널의 것이라, Ghostty 에서 띄우고 Rex 에서 붙으면 틀린다.
# 범위: chafa 하나만 감싼다. GHOSTTY_BIN_DIR 를 내보내면 다른 프로그램도 Ghostty 로 착각한다.
#       -f 로 형식을 정하면 chafa 가 그것을 따른다 (이 변수는 자동 판정에만 쓰인다).
# 비용: tmux 안에서 chafa 를 부를 때 tmux display 한 번.
# 확인:  chafa 그림.png   → 글자 덩어리가 아니라 그림이 나온다

(( $+commands[chafa] )) || return 0

chafa() {
    local in_rex=
    if [[ -n $TMUX ]]; then
        [[ $(command tmux display-message -p '#{client_termname}' 2>/dev/null) == xterm-rex ]] && in_rex=1
    elif [[ $TERM_PROGRAM == rex ]]; then
        in_rex=1
    fi
    if [[ -n $in_rex && -z $GHOSTTY_BIN_DIR ]]; then
        GHOSTTY_BIN_DIR=${REX_BIN_DIR:-rex} command chafa "$@"
    else
        command chafa "$@"
    fi
}
