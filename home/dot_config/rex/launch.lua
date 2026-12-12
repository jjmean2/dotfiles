-- 무언가를 띄우기: 도구 메뉴 (이후 워크트리·세션 피커도 여기).

local SHELL_FLAVOR = "com.superlogical.terminal.shell"
local HOME = os.getenv("HOME")
local USER_SHELL = os.getenv("SHELL") or "/bin/zsh"

-- Rex 서버는 launchd 가 띄워 PATH 가 시스템 기본값뿐이다 (실측). 블록이 이를 물려받으므로
-- 명령은 login 셸을 거쳐 띄운다: .zprofile 이 brew·mise PATH 를 잡은 뒤 exec 로 명령이 셸 자리를 넘겨받는다.
-- 명령 실행(float-run)의 "$SHELL -ic" 도 이 PATH 를 물려받는다.
-- (tmux 는 서버가 이미 login 셸 안에서 떠서 필요 없다.)
local function login_command(argv)
	local cmd = { USER_SHELL, "-lc", 'exec "$0" "$@"' }
	for _, a in ipairs(argv) do
		cmd[#cmd + 1] = a
	end
	return cmd
end

-- login 셸 기준으로 명령이 있는지. 부를 때마다 보므로 나중에 깔아도 reload 없이 잡힌다.
local function has_command(name)
	local r = rex.exec({ USER_SHELL, "-lc", "command -v " .. name }, { timeout = 5 })
	return r and r.ok
end

-- 블록이 있는 창·레이어·블록. 블록을 모르면 보이는 창만.
local function locate(view, block_id)
	for _, w in ipairs(view.windows or {}) do
		for _, l in ipairs(w.layers or {}) do
			for _, b in ipairs(l.blocks or {}) do
				if b.block_id == block_id then
					return w, l, b
				end
			end
		end
	end
	for _, w in ipairs(view.windows or {}) do
		if w.window_id == view.active_window_id then
			return w
		end
	end
end

-- 지금 블록의 foreground 프로세스 cwd (tmux 의 pane_current_path).
-- 블록의 pwd 는 셸이 OSC 7 을 보내야 채워져서 쓰지 않는다.
local function current_dir(ctx)
	if not ctx.block_id then
		return HOME
	end
	local p = rex.call("block.method", { session_id = ctx.session_id, block_id = ctx.block_id, method = "process" })
	if p and p.foreground and p.foreground.cwd then
		return p.foreground.cwd
	end
	return HOME
end

----------------------------------------------------------------------------------------------------
-- 도구 메뉴: tmux 의 prefix y (display-menu + scripts/float-tool) 를 옮긴 것.
--   prefix y <글자>  그 도구를 지금 창의 floating layer 로 (글자는 tmux 메뉴와 같다)
--   prefix y space   명령 팔레트에 도구 목록 — 글자를 잊었을 때
-- tag 가 있는 도구는 창마다 하나이고 3단계 토글: 없으면 띄우고, 다른 데 있으면 그리로(최소화면 복원),
-- 이미 거기 있으면 최소화. tag 가 없으면(nvim·명령 실행) 매번 새로.
-- 도구는 블록 label "tool:<tag>" 로 알아본다 (Rex 블록에는 tmux 의 @옵션 같은 메타데이터가 없다).
-- 프로그램이 끝나면 레이어는 저절로 닫힌다 (실측).

local TOOLS = {
	{ id = "btop", key = "b", title = "btop", subtitle = "자원 모니터", tag = "btop", command = { "btop" } },
	{ id = "htop", key = "h", title = "htop", subtitle = "프로세스", tag = "htop", command = { "htop" } },
	{
		id = "portview",
		key = "p",
		title = "portview",
		subtitle = "열린 포트",
		tag = "portview",
		command = { "portview", "watch" },
		needs = "portview", -- 없는 머신에서는 메뉴에서 뺀다
	},
	{
		id = "lazygit",
		key = "g",
		title = "lazygit",
		tag = "lazygit",
		command = { "lazygit" },
		env = { LG_CONFIG_FILE = HOME .. "/.config/lazygit/config.yml" },
	},
	{ id = "nvim", key = "e", title = "nvim", command = { "nvim" } },
	{
		id = "run",
		key = "r",
		title = "명령 실행...",
		subtitle = "run> 에 친 명령을 셸로 돌린다",
		command = { HOME .. "/.config/tmux/scripts/float-run" },
	},
}

local function find_tool(id)
	for _, t in ipairs(TOOLS) do
		if t.id == id then
			return t
		end
	end
end

local function open_tool(ctx, tool)
	local view = assert(rex.session.view({}))
	local win, layer, block = locate(view, ctx.block_id)
	if not win then
		return nil, "no window"
	end
	local label = "tool:" .. (tool.tag or tool.id)

	if tool.tag then
		-- 1. 지금 그 도구에 있다 → 최소화
		if block and block.label == label and layer.kind == "floating" then
			return rex.session.set_layer_state({ layer_id = layer.layer_id, state = "minimized" })
		end
		-- 2. 이 창에 떠 있다 → 그리로
		for _, l in ipairs(win.layers or {}) do
			if l.kind == "floating" then
				for _, b in ipairs(l.blocks or {}) do
					if b.label == label then
						return rex.session.set_layer_state({ layer_id = l.layer_id, state = "normal", focus = true })
					end
				end
			end
		end
	end

	-- 3. 새로 띄운다: 90% 크기, 가운데
	return rex.session.new_layer({
		window_id = win.window_id,
		bounds = { 0.05, 0.05, 0.9, 0.9 },
		focus = true,
		layout = rex.layout.block({
			flavor = SHELL_FLAVOR,
			label = label,
			options = { command = login_command(tool.command), cwd = current_dir(ctx), env = tool.env },
		}),
	})
end

return function(prefix)
	-- rex.ui.pick 은 action 의 run 안에서만 된다. 그래서 키 → action → pick.
	rex.action({
		name = "tools",
		title = "Tools",
		description = "도구 메뉴: btop·htop·portview·lazygit·nvim·명령 실행을 floating layer 로 띄운다",
		run = function(ctx)
			local items = {}
			for _, t in ipairs(TOOLS) do
				if not t.needs or has_command(t.needs) then
					items[#items + 1] = { id = t.id, title = t.title, subtitle = t.subtitle, icon = "terminal" }
				end
			end
			local id, reason = rex.ui.pick({ title = "Tools", placeholder = "tool", items = items })
			if not id then
				return { cancelled = reason }
			end
			return open_tool(ctx, find_tool(id))
		end,
	})

	-- 메뉴 없이 도구 하나를 바로 (rex do tool name=btop)
	rex.action({
		name = "tool",
		title = "Open Tool",
		args = { name = "string" },
		run = function(ctx, args)
			local t = find_tool(args.name)
			if not t then
				return nil, "unknown tool " .. tostring(args.name)
			end
			-- 메뉴에서 빠지는 도구를 글자 키로 부르면, 바로 닫힐 빈 레이어 대신 아무것도 안 한다
			if t.needs and not has_command(t.needs) then
				return nil, t.needs .. " not found"
			end
			return open_tool(ctx, t)
		end,
	})

	rex.bind(prefix .. ">y>space", "tools")
	for _, t in ipairs(TOOLS) do
		rex.bind(prefix .. ">y>" .. t.key, "tool", { name = t.id })
	end

	-- tmux 에서 prefix 바로 뒤에 둔 도구 키도 같게 (메뉴를 거치지 않는다)
	rex.bind(prefix .. ">e", "tool", { name = "nvim" })
	rex.bind(prefix .. ">b", "tool", { name = "btop" })
	rex.bind(prefix .. ">shift+g", "tool", { name = "lazygit" }) -- G

	-- prefix a: tmux 는 agent-state 의 에이전트 모아 보기, Rex 는 자기 Activity 목록(에이전트 상태 포함)
	rex.bind(prefix .. ">a", "pane.view_activity")
end
