-- 블록·탭·세션 다루기: 분할·포커스·크기·이동.
-- tmux 식 키는 prefix 뒤에, 글자는 tmux 와 같게 (tmux.conf 와 tmux 기본 바인딩).
-- tmux 의 window 는 Rex 의 탭, pane 은 블록(Rex 화면에서는 pane), session 은 세션이다.
-- 옮기지 않은 것: 레이아웃 프리셋(M-1~7·space)·회전(C-o·M-o)·붙여넣기 버퍼(# - =)·마크(m·M)·
--   display-panes(q)·detach(d) 처럼 Rex 에 같은 기능이 없는 것.

-- Rex 키 표기: 쉬프트 글자는 "shift+원래 글자" 로 쓴다 (US 배열, Rex 는 쉬프트 전 글자로 맞춘다).
local function seq(prefix, key)
	return prefix .. ">" .. key
end

local DIRS = { "left", "right", "up", "down" }

return function(prefix)
	------------------------------------------------------------------------------------------------
	-- tmux 식 (prefix 뒤)

	-- 탭 (tmux 의 window)
	rex.bind(seq(prefix, "c"), "client.tab.new")
	rex.bind(seq(prefix, "n"), "client.tab.next")
	rex.bind(seq(prefix, "p"), "client.tab.previous")
	rex.bind(seq(prefix, ","), "client.tab.rename")
	rex.bind(seq(prefix, "shift+7"), "client.tab.close") -- &  (tmux 와 달리 묻지 않는다)
	-- 0~9: tmux 의 base-index 가 0 이라 prefix 0 이 첫 탭이다. Rex 의 탭 번호(cmd+1 이 첫 탭)와 하나 어긋난다.
	for i = 0, 9 do
		rex.bind(seq(prefix, tostring(i)), "client.tab.goto", { index = i + 1 })
	end
	-- l(마지막 창)·;(마지막 pane): Rex 는 "직전" 이 탭·블록을 가리지 않는 이동 기록 하나라 둘 다 뒤로 가기.
	rex.bind(seq(prefix, "l"), "client.navigate.back")
	rex.bind(seq(prefix, ";"), "client.navigate.back")
	rex.bind(seq(prefix, "w"), "pane.go_to") -- choose-tree -w 대신 Go to Anything (탭·블록 검색)

	-- 세션
	rex.bind(seq(prefix, "s"), "session.switch")
	rex.bind(seq(prefix, "shift+9"), "session.previous") -- (
	rex.bind(seq(prefix, "shift+0"), "session.next") -- )
	rex.bind(seq(prefix, "shift+4"), "session.rename") -- $

	-- 블록 (tmux 의 pane)
	rex.bind(seq(prefix, "shift+5"), "pane.split", { direction = "right" }) -- %
	rex.bind(seq(prefix, "shift+'"), "pane.split", { direction = "down" }) -- "
	rex.bind(seq(prefix, "x"), "pane.close") -- (tmux 와 달리 묻지 않는다)
	rex.bind(seq(prefix, "z"), "pane.zoom")
	rex.bind(seq(prefix, "o"), "pane.focus_next")
	rex.bind(seq(prefix, "shift+t"), "pane.rename") -- T
	rex.bind(seq(prefix, "shift+1"), "pane.move_to_new_tab") -- !  break-pane
	rex.bind(seq(prefix, "shift+e"), "pane.balance") -- E  select-layout -E
	for _, dir in ipairs(DIRS) do
		rex.bind(seq(prefix, dir), "pane.focus", { direction = dir })
		-- tmux 는 M-방향 5칸·C-방향 1칸. Rex 의 amount 는 칸이 아니라 나눈 영역의 % 다.
		rex.bind(seq(prefix, "alt+" .. dir), "pane.resize", { direction = dir, amount = 5 })
		rex.bind(seq(prefix, "ctrl+" .. dir), "pane.resize", { direction = dir, amount = 1 })
	end

	-- 떠 있는 블록 (tmux 의 floating pane)
	rex.bind(seq(prefix, "shift+2"), "pane.float") -- @  타일 ↔ 띄우기
	rex.bind(seq(prefix, "shift+8"), "pane.new_floating") -- *
	rex.bind(seq(prefix, "shift+-"), "pane.minimize_floating") -- _

	-- prefix g: 블록 옮기기 모드 (tmux 의 move 키 테이블). enter·escape 로 나온다.
	-- tmux 쪽은 떠 있는 pane 을 칸 단위로 옮기지만, Rex 의 pane.move 는 블록을 옆 자리와 맞바꾼다.
	rex.mode("move", { exclusive = true })
	rex.bind(seq(prefix, "g"), "client.mode.enter", { name = "move" })
	local VIM = { h = "left", j = "down", k = "up", l = "right" }
	for key, dir in pairs(VIM) do
		rex.bind("move/" .. key, "pane.move", { direction = dir })
	end
	for _, dir in ipairs(DIRS) do
		rex.bind("move/" .. dir, "pane.move", { direction = dir })
	end
	rex.bind("move/enter", "client.mode.exit")

	-- 복사·스크롤
	rex.bind(seq(prefix, "["), "pane.copy_mode.enter")
	rex.bind(seq(prefix, "]"), "pane.paste") -- tmux 버퍼가 아니라 클립보드
	rex.bind(seq(prefix, "pageup"), "client.scroll.page_up") -- tmux 는 copy-mode -u

	-- 그 밖
	rex.bind(seq(prefix, "shift+;"), "client.palette.toggle") -- :  command-prompt 대신 명령 팔레트
	rex.bind(seq(prefix, "shift+r"), "client.config.reload") -- R  설정 다시 읽기

	------------------------------------------------------------------------------------------------
	-- Rex 식

	-- 크기 모드: alt+cmd+r 로 들어가 방향키로 조절, enter 로 나온다. shift 를 누르면 크게.
	-- cmd+r 은 Rex 기본 단축키(session.refresh)라 비켜 둔다.
	rex.mode("resize", { exclusive = true })
	rex.bind("alt+cmd+r", "client.mode.enter", { name = "resize" })
	for _, dir in ipairs(DIRS) do
		rex.bind("resize/" .. dir, "pane.resize", { direction = dir })
		rex.bind("resize/shift+" .. dir, "pane.resize", { direction = dir, amount = 15 })
	end
	rex.bind("resize/=", "pane.balance")
	rex.bind("resize/enter", "client.mode.exit")
end
