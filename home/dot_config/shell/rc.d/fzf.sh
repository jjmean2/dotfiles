# shellcheck shell=bash disable=SC1090
# fzf: 키 바인딩(Ctrl-R 히스토리, Ctrl-T 파일, Alt-C 디렉터리)과 ** 탭 완성
if command -v fzf >/dev/null 2>&1; then
	# 목록은 fzf 내장 탐색기(walker)가 만든다. FZF_DEFAULT_COMMAND·FZF_CTRL_T_COMMAND·
	# FZF_ALT_C_COMMAND·_fzf_compgen_path·_fzf_compgen_dir 를 두지 않아야 fzf 직접 실행,
	# Ctrl-T, Alt-C, ** 탭 완성이 모두 walker 를 쓰고 --walker-root·--walker-skip 이 먹는다.
	# 건너뛸 디렉터리 이름은 여기 한 곳에서 정한다(값을 주면 기본값을 대체하므로 기본값도 적는다).
	# --walker 는 여기 넣지 않는다: FZF_DEFAULT_OPTS 가 위젯 기본값보다 뒤에 붙어
	# Ctrl-T(file,dir)·Alt-C(dir) 의 구분을 덮어쓴다.
	# exec zsh 처럼 환경을 물려받아 다시 읽을 때 같은 옵션이 쌓이지 않게 한 번만 붙인다.
	case " ${FZF_DEFAULT_OPTS-} " in
	*" --walker-skip="*) ;;
	*) export FZF_DEFAULT_OPTS="${FZF_DEFAULT_OPTS:+$FZF_DEFAULT_OPTS }--walker-skip=.git,node_modules" ;;
	esac

	# Set up fzf key bindings and fuzzy completion
	if [ -n "$ZSH_VERSION" ]; then
		source <(fzf --zsh)

		# Alt-Shift-T·Alt-Shift-C: Ctrl-T·Alt-C 와 같되 목록을 fd 로 만든다(.gitignore 를 따른다).
		# 위젯이 ${FZF_CTRL_T_COMMAND:-}·${FZF_ALT_C_COMMAND:-} 를 부를 때 읽으므로 이때만 값을 준다.
		# Ctrl-Shift-T 는 터미널이 ^T 로 보내 Ctrl-T 와 구별되지 않아 Alt-Shift 를 쓴다.
		# ^[T 의 transpose-words 는 ^[t 에 남고, ^[C 의 capitalize-word 는 덮인다.
		if command -v fd >/dev/null 2>&1; then
			fzf-file-fd-widget() {
				FZF_CTRL_T_COMMAND='fd --hidden --exclude .git' fzf-file-widget
			}
			fzf-cd-fd-widget() {
				FZF_ALT_C_COMMAND='fd --type d --hidden --exclude .git' fzf-cd-widget
			}
			zle -N fzf-file-fd-widget
			zle -N fzf-cd-fd-widget
			for keymap in emacs vicmd viins; do
				bindkey -M "$keymap" '^[T' fzf-file-fd-widget
				bindkey -M "$keymap" '^[C' fzf-cd-fd-widget
			done
			unset keymap
		fi
	elif [ -n "$BASH_VERSION" ]; then
		eval "$(fzf --bash)"
	fi

	# .gitignore 를 따르는 목록이 필요할 때는 fd 를 파이프로 넘긴다.
	if command -v fd >/dev/null 2>&1; then
		alias fdf='fd --type f --hidden --exclude .git | fzf'
	fi
fi
