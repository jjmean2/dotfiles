# shellcheck shell=bash
# tb: 가끔만 쓰는 도구 상자(~/.jongwan/toolbox)에서 도구를 찾아 쓴다. 규칙은 그 디렉터리의 README.md.
#
#   tb                 fzf 로 고른다. 미리보기는 파일 머리 (Alt-P·Ctrl-/ 로 위치·숨김). Enter 는 실행하지 않고 `tb <이름> ` 을 프롬프트에 넣는다
#   tb <이름> [인자]   그 도구를 실행한다
#   tb -l              이름과 설명 목록
#
# 도구 상자는 PATH 에 없다. 일상 명령의 이름 공간을 어지럽히지 않고, 찾는 단계를 한 곳(tb)에 모으려고.
# 실행 파일이 아니라 함수인 이유: 고른 명령을 프롬프트 입력 줄에 넣으려면 (zsh 의 print -z) 셸 안에서 돌아야 한다.
# 설명은 각 파일 앞 5줄 안의 `# tb: <한 줄 설명>` 이다.

_tb_list() {
	local f name line n desc
	for f in "${TB_DIR:-$HOME/.jongwan/toolbox}"/*; do
		[ -f "$f" ] && [ -x "$f" ] || continue
		name=${f##*/}
		desc=
		n=0
		while IFS= read -r line && [ "$n" -lt 5 ]; do
			n=$((n + 1))
			case "$line" in "# tb: "*)
				desc=${line#"# tb: "}
				break
				;;
			esac
		done <"$f"
		printf '%s\t%s\n' "$name" "$desc"
	done
}

tb() {
	local dir=${TB_DIR:-$HOME/.jongwan/toolbox} pick
	case "$1" in
	-h | --help)
		printf '%s\n' \
			"usage: tb                 pick a tool (Enter puts 'tb <name> ' on the prompt)" \
			"       tb <name> [args]   run a tool" \
			"       tb -l              list tools" \
			"tools live in $dir"
		;;
	-l) _tb_list | column -t -s "$(printf '\t')" ;;
	"")
		command -v fzf >/dev/null 2>&1 || {
			echo "tb: fzf not found (use tb -l)" >&2
			return 1
		}
		# alt-p·ctrl-/ 는 미리보기를 아래 → 숨김 → 오른쪽으로 돌린다 (tmux-dev 피커와 같은 키)
		pick=$(_tb_list | fzf --delimiter='\t' --tabstop=24 --header='Enter: put on prompt · Alt-P/Ctrl-/: preview' \
			--preview="sed -n '1,80p' '$dir'/{1}" --preview-window=right,60% \
			--bind 'alt-p,ctrl-/:change-preview-window(down,50%|hidden|right,60%)') || return
		pick=${pick%%"$(printf '\t')"*}
		if [ -n "$ZSH_VERSION" ]; then
			print -z -- "tb $pick "
		else
			# bash 는 입력 줄을 미리 채울 수 없다. 기록에 넣어 ↑ 한 번으로 부르게 한다
			history -s "tb $pick"
			echo "tb $pick   (↑ to edit)"
		fi
		;;
	*)
		[ -x "$dir/$1" ] || {
			echo "tb: no such tool: $1 (tb -l)" >&2
			return 1
		}
		pick=$1
		shift
		"$dir/$pick" "$@"
		;;
	esac
}
