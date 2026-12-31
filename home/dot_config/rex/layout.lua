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
local MIN_TILE = 0.05 -- 경계를 옮겨 줄일 수 있는 타일 블록의 가장 작은 너비·높이

-- 지금 블록이 든 레이어와 창
local function layer_of(ctx)
	if not ctx.block_id then
		return nil
	end
	local view = assert(rex.session.view({}))
	for _, w in ipairs(view.windows or {}) do
		for _, l in ipairs(w.layers or {}) do
			for _, b in ipairs(l.blocks or {}) do
				if b.block_id == ctx.block_id then
					return l, w
				end
			end
		end
	end
end

-- 지금 블록이 든 떠 있는 레이어. 타일이면 nil.
local function floating_layer(ctx)
	local layer = layer_of(ctx)
	return layer and layer.kind ~= "tiled" and layer or nil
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

-- 경계 옮기기. Rex 의 pane.resize 는 누른 쪽 경계를 바깥으로만 밀어서 가운데 블록을 줄일 수 없다. 그래서 경계를 골라
-- session.resize_pane 으로 옮긴다. 이 API 는 분할 하나의 비율만 바꾸는데 가로 셋은 하나 + (둘) 로 겹쳐 있어, 바깥
-- 비율만 바꾸면 안쪽 경계도 따라 움직인다. 다른 경계가 제자리에 남게 안쪽 비율도 맞춘다.

local function a_block(node)
	while node.split do
		node = node.split.before
	end
	return node.block_id
end

-- 뿌리에서 그 블록까지 지나는 분할. { split =, rect =, side = "before"|"after" }
local function path_to(node, block_id)
	if node.block_id then
		return node.block_id == block_id and {} or nil
	end
	for _, side in ipairs({ "before", "after" }) do
		local path = path_to(node.split[side], block_id)
		if path then
			table.insert(path, 1, { split = node.split, rect = node.rect, side = side })
			return path
		end
	end
end

-- direction 쪽으로 amount(창에 대한 비율)만큼 경계를 민다.
-- near 가 아니면 오른쪽·아래 경계, near 면 왼쪽·위 경계. 그쪽에 없으면 반대쪽 것을, 둘 다 없으면 아무것도 안 옮긴다.
local function move_tile_border(layer, block_id, direction, amount, near)
	local axis = (direction == "left" or direction == "right") and "horizontal" or "vertical"
	local at, len = axis == "horizontal" and 1 or 2, axis == "horizontal" and 3 or 4
	local path = path_to(layer.layout, block_id) or {}
	local found = {} -- side → 그쪽 경계를 가진 가장 안쪽 분할
	for _, step in ipairs(path) do
		if step.split.direction == axis then
			found[step.side] = step
		end
	end
	local target = near and (found.after or found.before) or found.before or found.after
	if not target then
		return
	end
	local split, rect = target.split, target.rect
	local from = rect[at] + rect[len] * split.ratio

	-- 경계에 닿은 블록이 MIN_TILE 보다 작아지지 않는 데까지. side: 그 가지에서 경계에 닿는 쪽
	local function edge(node, side)
		if node.block_id then
			return side == "after" and node.rect[at] or node.rect[at] + node.rect[len]
		elseif node.split.direction == axis then
			return edge(node.split[side], side)
		end
		local a, b = edge(node.split.before, side), edge(node.split.after, side)
		return side == "after" and math.max(a, b) or math.min(a, b)
	end
	local lo = math.min(from, edge(split.before, "after") + MIN_TILE)
	local hi = math.max(from, edge(split.after, "before") - MIN_TILE)
	local sign = (direction == "left" or direction == "up") and -1 or 1
	local to = clamp(from + sign * amount, lo, hi)
	if math.abs(to - from) < 1e-6 then
		return
	end

	local function set(s, ratio)
		assert(rex.session.resize_pane({
			direction = axis,
			before_block_id = a_block(s.before),
			after_block_id = a_block(s.after),
			ratio = ratio,
		}))
	end
	-- 옮긴 경계에 닿은 안쪽 분할들: 자기 경계의 자리는 그대로, 비율만 새 폭에 맞춘다
	local function keep(node, side)
		if node.block_id then
			return
		end
		local s, r = node.split, node.rect
		if s.direction ~= axis then
			keep(s.before, side)
			keep(s.after, side)
			return
		end
		local own = r[at] + r[len] * s.ratio
		local start = side == "before" and to or r[at]
		local stop = side == "after" and to or r[at] + r[len]
		set(s, (own - start) / (stop - start))
		keep(s[side], side)
	end
	set(split, (to - rect[at]) / rect[len])
	keep(split.before, "after")
	keep(split.after, "before")
end

-- 떠 있는 블록은 맞은편 테두리를 고정하고 그 테두리만 옮긴다
local function move_float_border(layer, direction, amount, near)
	local b = { unpack(layer.bounds) }
	local at = (direction == "left" or direction == "right") and 1 or 2
	local sign = (direction == "left" or direction == "up") and -1 or 1
	local start, stop = b[at], b[at] + b[at + 2]
	if near then
		start = clamp(start + sign * amount, 0, math.max(0, stop - MIN))
	else
		stop = clamp(stop + sign * amount, math.min(1, start + MIN), 1)
	end
	b[at], b[at + 2] = start, stop - start
	return set_bounds(layer, unpack(b))
end

local function move_border(ctx, args)
	local layer, window = layer_of(ctx)
	if not layer then
		return nil, "no focused block"
	end
	local amount, near = args.amount or BIG, args.side == "near"
	if layer.kind ~= "tiled" then
		return move_float_border(layer, args.direction, amount, near)
	elseif not window.tiled_zoomed_block_id then -- 줌이면 경계가 보이지 않는다
		move_tile_border(layer, ctx.block_id, args.direction, amount, near)
	end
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
	center = { 0.5, 0.5 },
}
local EDGE_DIR = { top = "up", bottom = "down", left = "left", right = "right" }

local function define_actions()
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

	rex.action({
		name = "move_border",
		title = "Move Pane Border",
		description = "블록의 경계를 direction 쪽으로 민다. side: far(오른쪽·아래, 기본)·near(왼쪽·위), amount: 창에 대한 비율",
		keywords = "resize grow shrink wider narrower taller shorter",
		args = { direction = "string", amount = "number?", side = "string?" },
		run = move_border,
	})

	-- 크기를 한 번 바꾸고 크기 모드로 들어간다 (tmux 의 bind -r). 키 바인딩은 action 하나만 부를 수 있어서.
	rex.action({
		name = "resize_repeat",
		title = "Resize Pane and Keep Resizing",
		args = { direction = "string", amount = "number?" },
		run = function(ctx, args)
			move_border(ctx, args)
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
		name = "place_float",
		title = "Place Floating Block",
		description = "떠 있는 블록을 모서리·변에 붙인다. size: quarter·half·full (없으면 크기 그대로)",
		args = { position = "string", size = "string?", swap = "boolean?" },
		run = function(ctx, args)
			local layer = floating_layer(ctx)
			if not layer then
				-- 타일 블록: swap 이면 그쪽 블록과 맞바꾼다 (모드를 그대로 둔다)
				local dir = args.swap and EDGE_DIR[args.position]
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
		-- 크기: tmux 는 M-방향 5칸·C-방향 1칸. 여기서는 칸이 아니라 창에 대한 5%·1% 다 (배치는 비율이고 화면마다 칸 수가 다르다).
		-- tmux 의 bind -r 처럼 이어 누를 수 있게, 한 번 조절하고 크기 모드로 들어간다.
		rex.bind(seq(prefix, "alt+" .. dir), "resize_repeat", { direction = dir, amount = BIG })
		rex.bind(seq(prefix, "ctrl+" .. dir), "resize_repeat", { direction = dir, amount = SMALL })
	end

	-- 크기 모드: 위 키로 들어와 이어 누르는 동안. enter·escape 로 나온다 (Rex 모드에는 repeat-time 이 없다).
	-- exclusive 인 까닭: 풀리지 않은 채 alt+방향 을 가로채면 zsh(Option+↑↓ 히스토리)·nvim 이 그 키를 못 받는다.
	rex.mode("resize", { exclusive = true })
	for _, dir in ipairs(DIRS) do
		for mod, amount in pairs({ [""] = BIG, ["alt+"] = BIG, ["ctrl+"] = SMALL, ["shift+"] = 0.15 }) do
			rex.bind("resize/" .. mod .. dir, "move_border", { direction = dir, amount = amount })
		end
	end
	rex.bind("resize/=", "pane.balance")
	rex.bind("resize/enter", "client.mode.exit")

	-- 떠 있는 블록 (tmux 의 floating pane)
	rex.bind(seq(prefix, "shift+2"), "pane.float") -- @  타일 ↔ 띄우기
	-- * · + (새로 띄우기)는 launch.lua 의 new_float
	rex.bind(seq(prefix, "shift+-"), "pane.minimize_floating") -- _

	-- prefix g: 옮기기 모드 (tmux 의 move 키 테이블). enter·escape 로 나온다.
	--   h j k l        조금 옮긴다. 타일 블록이면 그쪽 블록과 맞바꾼다
	--   alt+h j k l    오른쪽·아래 경계를 그쪽으로 민다 (떠 있든 타일이든)
	--   ctrl+h j k l   왼쪽·위 경계를 그쪽으로 민다
	--   + shift        크게 (1% → 5%, 창 너비·높이에 대한 비율)
	--   , 다음 글자    크기 그대로 붙인다      1~4 모서리 · t b l r 변 가운데 · c 가운데
	--   . 다음 글자    크기까지 바꿔 붙인다    1~4 사분면 · t b l r 반쪽 · 0 창 가득
	--   지름길         방향키·1~4 는 , 와 같고, alt 를 더하거나 0 이면 . 과 같다. 타일 블록에서 방향키는 맞바꾸기
	--   =              타일 블록을 고르게
	-- , 와 . 는 tmux 의 같은 키가 여는 메뉴다. 붙이고 나면 tmux 처럼 모드에서 나온다.
	rex.mode("move", { exclusive = true })
	rex.bind(seq(prefix, "g"), "client.mode.enter", { name = "move" })
	rex.bind("move/enter", "client.mode.exit")
	rex.bind("move/=", "pane.balance")
	for key, dir in pairs(VIM) do
		for shift, amount in pairs({ [""] = SMALL, ["shift+"] = BIG }) do
			rex.bind("move/" .. shift .. key, "move_block", { direction = dir, amount = amount })
			rex.bind("move/alt+" .. shift .. key, "move_border", { direction = dir, amount = amount })
			rex.bind("move/ctrl+" .. shift .. key, "move_border", { direction = dir, amount = amount, side = "near" })
		end
	end
	local CORNERS = { "top-left", "top-right", "bottom-left", "bottom-right" }
	for i, pos in ipairs(CORNERS) do
		rex.bind("move/" .. i, "place_float", { position = pos })
		rex.bind("move/,>" .. i, "place_float", { position = pos })
		rex.bind("move/alt+" .. i, "place_float", { position = pos, size = "quarter" })
		rex.bind("move/.>" .. i, "place_float", { position = pos, size = "quarter" })
	end
	for pos, dir in pairs(EDGE_DIR) do
		local letter = pos:sub(1, 1) -- t b l r
		rex.bind("move/" .. dir, "place_float", { position = pos, swap = true })
		rex.bind("move/,>" .. letter, "place_float", { position = pos })
		rex.bind("move/alt+" .. dir, "place_float", { position = pos, size = "half" })
		rex.bind("move/.>" .. letter, "place_float", { position = pos, size = "half" })
	end
	rex.bind("move/,>c", "place_float", { position = "center" })
	rex.bind("move/0", "place_float", { position = "top-left", size = "full" })
	rex.bind("move/.>0", "place_float", { position = "top-left", size = "full" })

	-- 복사·스크롤
	rex.bind(seq(prefix, "["), "pane.copy_mode.enter")
	rex.bind(seq(prefix, "]"), "pane.paste") -- tmux 버퍼가 아니라 클립보드
	rex.bind(seq(prefix, "pageup"), "client.scroll.page_up") -- tmux 는 copy-mode -u

	-- 그 밖
	rex.bind(seq(prefix, "shift+;"), "client.palette.toggle") -- :  command-prompt 대신 명령 팔레트
	rex.bind(seq(prefix, "shift+r"), "client.config.reload") -- R  설정 다시 읽기
end
