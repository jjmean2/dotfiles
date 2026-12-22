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
local VIM = { h = "left", j = "down", k = "up", l = "right" }
local SMALL, BIG = 0.01, 0.05 -- 옮기기·늘리기 한 번의 양 (창에 대한 비율)
local MIN = 0.1 -- 떠 있는 블록의 가장 작은 너비·높이

-- 지금 블록이 든 떠 있는 레이어. 타일이면 nil.
local function floating_layer(ctx)
	if not ctx.block_id then
		return nil
	end
	local view = assert(rex.session.view({}))
	for _, w in ipairs(view.windows or {}) do
		for _, l in ipairs(w.layers or {}) do
			for _, b in ipairs(l.blocks or {}) do
				if b.block_id == ctx.block_id then
					return l.kind ~= "tiled" and l or nil
				end
			end
		end
	end
end

local function clamp(v, lo, hi)
	return math.max(lo, math.min(hi, v))
end

-- 크기를 먼저 창 안으로 줄이고, 그 크기로 들어가게 자리를 맞춘다 (resize_layer 는 창 밖을 거절한다).
local function set_bounds(layer, x, y, w, h)
	w, h = clamp(w, MIN, 1), clamp(h, MIN, 1)
	x, y = clamp(x, 0, 1 - w), clamp(y, 0, 1 - h)
	return rex.session.resize_layer({ layer_id = layer.layer_id, bounds = { x, y, w, h } })
end

-- 붙일 자리 → 왼쪽 위 좌표. 가로·세로를 따로: 0 이면 왼쪽·위, 1 이면 오른쪽·아래, 0.5 면 가운데.
local ANCHOR = {
	["top-left"] = { 0, 0 },
	["top-right"] = { 1, 0 },
	["bottom-left"] = { 0, 1 },
	["bottom-right"] = { 1, 1 },
	top = { 0.5, 0 },
	bottom = { 0.5, 1 },
	left = { 0, 0.5 },
	right = { 1, 0.5 },
}
local EDGE_DIR = { top = "up", bottom = "down", left = "left", right = "right" }

local function define_actions()
	-- 크기를 한 번 바꾸고 크기 모드로 들어간다 (tmux 의 bind -r). 키 바인딩은 action 하나만 부를 수 있어서.
	-- 탭 번호를 물어 그 탭으로 간다 (tmux 의 prefix '). 번호는 Rex 를 따라 1부터, 몇 자리든 Enter 로 간다.
	-- 숫자가 아니거나 없는 번호면 아무 일도 안 한다.
	rex.action({
		name = "tab_goto_number",
		title = "Go to Tab Number…",
		keywords = "tab window number index jump select",
		run = function(ctx)
			local count
			local view = rex.session.view({})
			for _, w in ipairs(view and view.windows or {}) do
				count = (count or 0) + 1
			end
			local text = rex.ui.input({
				title = "Go to tab",
				placeholder = count and ("1–" .. count) or "Tab number",
				confirm = "Go",
			})
			local n = tonumber(text and text:match("^%s*(%d+)%s*$"))
			if n and n >= 1 and (not count or n <= count) then
				rex.client.queue("client.tab.goto", { index = n })
			end
		end,
	})

	-- 직전 pane·탭·세션으로 간다. 다시 부르면 돌아온다 (tmux 의 last-pane·last-window·switch-client -l).
	-- client.navigate.back 은 부를수록 더 과거로 가서 두 곳을 오갈 수 없다. focus_history.reverse 는 cursor 를
	-- 넘기지 않으면 늘 지금 포커스에서 시작하고, 그 이동도 기록에 남아서 다음 호출이 제자리로 돌아온다.
	-- 직전 기록이 없으면 순서상 다음 것으로 간다 (끝이면 처음으로). tmux 는 pane 이 둘일 때만 이렇게 하고
	-- 나머지는 "no last window" 로 끝난다. 다른 것이 아예 없으면 아무 일도 안 한다.
	rex.action({
		name = "focus_last",
		title = "Toggle Last Pane, Tab, or Session",
		description = "직전에 있던 곳과 지금 자리를 오간다. scope: pane(지금 탭 안)·tab(지금 세션 안)·session",
		keywords = "last previous toggle alternate back switch",
		args = { scope = "string" },
		run = function(_ctx, args)
			local view = assert(rex.session.view({}))
			local sid, wid = view.session_id, view.active_window_id
			local where = ({
				pane = { session_id = sid, window_id = wid },
				tab = { session_id = sid, not_window_id = wid },
				session = { not_session_id = sid },
			})[args.scope]
			if not where then
				error("unknown scope " .. tostring(args.scope), 0)
			end
			-- 드물게 지금 pane 을 그대로 돌려준다 (2026-12-22 실측: 같은 사용자의 다른 연결이 동시에 포커스를
			-- 옮길 때 봤다). 그때는 cursor 로 더 거슬러 간다.
			local here
			for _, w in ipairs(view.windows) do
				if w.window_id == wid then
					here = w.focused_block_id
				end
			end
			local r
			repeat
				r = assert(rex.call("focus_history.reverse", where))
				where.cursor = r.cursor
			until not r.reversed or r.block_id ~= here
			if not r.reversed then
				if args.scope == "pane" then
					return assert(rex.session.focus_next_pane({ wrap = true }))
				elseif args.scope == "tab" then
					return assert(rex.session.focus_next_window({ wrap = true }))
				end
				local list = assert(rex.call("session.list")).sessions
				for i, s in ipairs(list) do
					if s.session_id == sid and #list > 1 then
						rex.client.queue("session.select", { session_id = list[i % #list + 1].session_id })
					end
				end
				return r
			end
			-- 서버의 포커스만 옮겨지므로, 다른 세션이면 화면도 그리로 옮긴다
			if r.session_id ~= sid then
				rex.client.queue("session.select", { session_id = r.session_id, window_id = r.window_id })
			end
			return r
		end,
	})

	rex.action({
		name = "resize_repeat",
		title = "Resize Pane and Keep Resizing",
		args = { direction = "string", amount = "number?" },
		run = function(_ctx, args)
			rex.client.queue("pane.resize", { direction = args.direction, amount = args.amount })
			rex.client.queue("client.mode.enter", { name = "resize" })
		end,
	})

	rex.action({
		name = "move_block",
		title = "Move Block",
		description = "떠 있는 블록은 그 방향으로 조금 옮기고, 타일 블록은 그쪽 블록과 맞바꾼다",
		args = { direction = "string", amount = "number?" },
		run = function(ctx, args)
			local layer = floating_layer(ctx)
			if not layer then
				rex.client.queue("pane.move", { direction = args.direction })
				return
			end
			local d = args.amount or SMALL
			local x, y, w, h = unpack(layer.bounds)
			local dx = ({ left = -d, right = d })[args.direction] or 0
			local dy = ({ up = -d, down = d })[args.direction] or 0
			return set_bounds(layer, x + dx, y + dy, w, h)
		end,
	})

	rex.action({
		name = "resize_float",
		title = "Resize Floating Block",
		description = "떠 있는 블록의 너비·높이를 바꾼다 (왼쪽 위는 그대로)",
		args = { dw = "number?", dh = "number?" },
		run = function(ctx, args)
			local layer = floating_layer(ctx)
			if not layer then
				return nil, "not a floating block"
			end
			local x, y, w, h = unpack(layer.bounds)
			return set_bounds(layer, x, y, w + (args.dw or 0), h + (args.dh or 0))
		end,
	})

	rex.action({
		name = "place_float",
		title = "Place Floating Block",
		description = "떠 있는 블록을 모서리·변에 붙인다. size: quarter·half·full (없으면 크기 그대로)",
		args = { position = "string", size = "string?" },
		run = function(ctx, args)
			local layer = floating_layer(ctx)
			if not layer then
				-- 타일 블록: 변 쪽이면 그쪽 블록과 맞바꾼다 (모드를 그대로 둔다)
				local dir = EDGE_DIR[args.position]
				if dir then
					rex.client.queue("pane.move", { direction = dir })
				end
				return
			end
			local a = assert(ANCHOR[args.position], "unknown position " .. tostring(args.position))
			local _, _, w, h = unpack(layer.bounds)
			if args.size == "full" then
				w, h = 1, 1
			elseif args.size == "quarter" then
				w, h = 0.5, 0.5
			elseif args.size == "half" then
				-- 위·아래 변이면 가로 가득 세로 반, 왼쪽·오른쪽이면 그 반대
				if a[2] ~= 0.5 then
					w, h = 1, 0.5
				else
					w, h = 0.5, 1
				end
			end
			local r, err = set_bounds(layer, a[1] * (1 - w), a[2] * (1 - h), w, h)
			-- tmux 처럼 붙이고 나면 모드에서 나온다. 팔레트·CLI 에서 부르면 들어간 모드가 없어 키일 때만.
			if ctx.origin == "key" then
				rex.client.queue("client.mode.exit")
			end
			return r, err
		end,
	})
end


return function(prefix)
	define_actions()

	------------------------------------------------------------------------------------------------
	-- tmux 식 (prefix 뒤)

	-- 탭 (tmux 의 window)
	rex.bind(seq(prefix, "c"), "client.tab.new")
	rex.bind(seq(prefix, "n"), "client.tab.next")
	rex.bind(seq(prefix, "p"), "client.tab.previous")
	rex.bind(seq(prefix, ","), "client.tab.rename")
	rex.bind(seq(prefix, "shift+7"), "client.tab.close") -- &  (tmux 와 달리 묻지 않는다)
	-- 1~9·0: Rex 의 탭 번호(cmd+1 이 첫 탭)를 따라 prefix 1 이 첫 탭, 0 은 키보드 순서대로 10번 탭.
	--   (tmux 는 base-index 0 이라 prefix 0 이 첫 창이지만, 탭 번호는 Rex 쪽에 맞춘다.)
	for i = 1, 9 do
		rex.bind(seq(prefix, tostring(i)), "client.tab.goto", { index = i })
	end
	rex.bind(seq(prefix, "0"), "client.tab.goto", { index = 10 })
	rex.bind(seq(prefix, "'"), "tab_goto_number") -- tmux 의 prefix ' (select-window 번호 묻기)
	-- 직전 자리와 오가기: l 탭, ; pane, L 세션. 더 과거로 가는 것은 Rex 기본 키 alt+cmd+[ · ].
	rex.bind(seq(prefix, "l"), "focus_last", { scope = "tab" })
	rex.bind(seq(prefix, ";"), "focus_last", { scope = "pane" })
	rex.bind(seq(prefix, "shift+l"), "focus_last", { scope = "session" })
	-- choose-tree -w 대신 Go to Anything (탭·블록 검색).
	-- Rex 앱 설정 Developer → New Quick Switcher(실험)를 켜야 한다: 꺼져 있으면 pane.go_to 가
	-- "isn't available here right now" 로 거절된다 (Rex 1.0.0, 2026-12-13 실측). 앱 설정이라 머신마다 켠다.
	-- Rex 업데이트 뒤 prefix w 가 안 먹으면 이 설정부터 본다.
	rex.bind(seq(prefix, "w"), "pane.go_to")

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
		-- tmux 의 bind -r 처럼 이어 누를 수 있게, 한 번 조절하고 크기 모드로 들어간다 (아래 Rex 식).
		rex.bind(seq(prefix, "alt+" .. dir), "resize_repeat", { direction = dir, amount = 5 })
		rex.bind(seq(prefix, "ctrl+" .. dir), "resize_repeat", { direction = dir, amount = 1 })
	end

	-- 떠 있는 블록 (tmux 의 floating pane)
	rex.bind(seq(prefix, "shift+2"), "pane.float") -- @  타일 ↔ 띄우기
	-- * · + (새로 띄우기)는 launch.lua 의 new_float
	rex.bind(seq(prefix, "shift+-"), "pane.minimize_floating") -- _

	-- prefix g: 옮기기 모드 (tmux 의 move 키 테이블). enter·escape 로 나온다.
	-- tmux 처럼 떠 있는 블록이면 레이어를 옮기고·늘리고·붙이고, 타일 블록이면 옆 블록과 맞바꾼다.
	-- 단위는 tmux 의 칸이 아니라 창 너비·높이에 대한 비율이다.
	rex.mode("move", { exclusive = true })
	rex.bind(seq(prefix, "g"), "client.mode.enter", { name = "move" })
	rex.bind("move/enter", "client.mode.exit")
	-- h j k l 조금, H J K L 많이 옮기기
	for key, dir in pairs(VIM) do
		rex.bind("move/" .. key, "move_block", { direction = dir, amount = SMALL })
		rex.bind("move/shift+" .. key, "move_block", { direction = dir, amount = BIG })
	end
	-- alt+h·l 너비, alt+k·j 높이를 조금, alt+shift 로 많이 (tmux 처럼 오른쪽·아래 변이 움직인다)
	local GROW = { h = { dw = -1 }, l = { dw = 1 }, k = { dh = -1 }, j = { dh = 1 } }
	for key, g in pairs(GROW) do
		for mod, amount in pairs({ ["alt+"] = SMALL, ["alt+shift+"] = BIG }) do
			rex.bind("move/" .. mod .. key, "resize_float", { dw = (g.dw or 0) * amount, dh = (g.dh or 0) * amount })
		end
	end
	-- 붙이기: 1~4 모서리, 방향키 변 가운데 (크기 그대로), alt+1~4 사분면, alt+방향 반쪽, 0 창 가득.
	-- tmux 처럼 붙이고 나면 모드에서 나온다. 타일 블록에서 방향키는 그쪽 블록과 맞바꾼다.
	local CORNERS = { "top-left", "top-right", "bottom-left", "bottom-right" }
	for i, pos in ipairs(CORNERS) do
		rex.bind("move/" .. i, "place_float", { position = pos })
		rex.bind("move/alt+" .. i, "place_float", { position = pos, size = "quarter" })
	end
	local EDGES = { up = "top", down = "bottom", left = "left", right = "right" }
	for dir, pos in pairs(EDGES) do
		rex.bind("move/" .. dir, "place_float", { position = pos })
		rex.bind("move/alt+" .. dir, "place_float", { position = pos, size = "half" })
	end
	rex.bind("move/0", "place_float", { position = "top-left", size = "full" })

	-- 복사·스크롤
	rex.bind(seq(prefix, "["), "pane.copy_mode.enter")
	rex.bind(seq(prefix, "]"), "pane.paste") -- tmux 버퍼가 아니라 클립보드
	rex.bind(seq(prefix, "pageup"), "client.scroll.page_up") -- tmux 는 copy-mode -u

	-- 그 밖
	rex.bind(seq(prefix, "shift+;"), "client.palette.toggle") -- :  command-prompt 대신 명령 팔레트
	rex.bind(seq(prefix, "shift+r"), "client.config.reload") -- R  설정 다시 읽기

	------------------------------------------------------------------------------------------------
	-- Rex 식

	-- 크기 모드: alt+cmd+r 로 들어가 방향키로 조절, enter·escape 로 나온다. shift 를 누르면 크게.
	-- tmux 식 prefix alt·ctrl+방향 도 이 모드로 들어온다. Rex 모드에는 repeat-time 이 없어 저절로 풀리지 않는다.
	-- exclusive 인 까닭: 풀리지 않은 채 alt+방향 을 가로채면 zsh(Option+↑↓ 히스토리)·nvim 이 그 키를 못 받는다.
	-- cmd+r 은 Rex 기본 단축키(session.refresh)라 비켜 둔다.
	rex.mode("resize", { exclusive = true })
	rex.bind("alt+cmd+r", "client.mode.enter", { name = "resize" })
	for _, dir in ipairs(DIRS) do
		rex.bind("resize/" .. dir, "pane.resize", { direction = dir })
		rex.bind("resize/shift+" .. dir, "pane.resize", { direction = dir, amount = 15 })
		-- prefix alt·ctrl+방향 으로 들어왔을 때 같은 키를 이어 누를 수 있게
		rex.bind("resize/alt+" .. dir, "pane.resize", { direction = dir, amount = 5 })
		rex.bind("resize/ctrl+" .. dir, "pane.resize", { direction = dir, amount = 1 })
	end
	rex.bind("resize/=", "pane.balance")
	rex.bind("resize/enter", "client.mode.exit")
end
