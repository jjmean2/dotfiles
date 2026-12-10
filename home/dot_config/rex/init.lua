-- Rex 설정. Rex 서버가 읽는다 (Mac 은 앱마다 서버가 딸려 있어 머신마다 이 파일을 읽는다).
--
-- 범위: 키 바인딩·모드·동작·재개 규칙(rex.set). 폰트·테마·Option 키 같은 앱 설정은 여기 없고
--       앱의 Settings 창에서 정해 ~/Library/Preferences/com.superlogical.rex.plist 에 머신별로 남는다.
-- 머신별 설정: 이 파일은 모든 머신 공용이다. 한 머신에만 둘 것(rex.host, 그 머신의 경로 등)은
--       ~/.config/rex/local.lua 에 적는다. 맨 끝에서 읽으므로 여기 것을 덮어쓸 수 있다.
-- 적용: Rex 는 파일 변경을 감지하지 않는다. chezmoi apply 뒤 rex config reload. 확인은 rex config check.
--
-- 아래 머리말은 Rex 가 처음 설정을 만들 때 tmux.conf 에서 옮겨 적은 것이다.
-- Rex config, migrated from tmux (~/.config/tmux/tmux.conf).
-- Herdr, Ghostty and iTerm2 had no key bindings that migrate.

-- tmux prefix ctrl+b
-- rex.bind("ctrl+b>c", "client.tab.new")                                   -- tmux.conf:292
-- rex.bind("ctrl+b>shift+'", "pane.split", { direction = "down" })          -- tmux.conf:293
-- rex.bind("ctrl+b>shift+5", "pane.split", { direction = "right" })         -- tmux.conf:294
-- rex.bind("ctrl+b>ctrl+a", "pane.send_key", { key = "ctrl+b" })            -- tmux.conf:360

-- bind -r: plain sequences, and a repeat mode (ctrl+b r, leave with enter/escape)
-- rex.bind("ctrl+b>up", "pane.focus", { direction = "up" })                 -- tmux.conf:335
-- rex.bind("ctrl+b>down", "pane.focus", { direction = "down" })             -- tmux.conf:336
-- rex.bind("ctrl+b>left", "pane.focus", { direction = "left" })             -- tmux.conf:337
-- rex.bind("ctrl+b>right", "pane.focus", { direction = "right" })           -- tmux.conf:338

-- rex.mode("repeat", { exclusive = true })
-- rex.bind("ctrl+b>r", "client.mode.enter", { name = "repeat" })
-- rex.bind("repeat/enter", "client.mode.exit")
-- rex.bind("repeat/escape", "client.mode.exit")
-- rex.bind("repeat/up", "pane.focus", { direction = "up" })                 -- tmux.conf:335
-- rex.bind("repeat/down", "pane.focus", { direction = "down" })             -- tmux.conf:336
-- rex.bind("repeat/left", "pane.focus", { direction = "left" })             -- tmux.conf:337
-- rex.bind("repeat/right", "pane.focus", { direction = "right" })           -- tmux.conf:338

-- tmux key table "move"
-- rex.mode("move", { exclusive = true })
-- rex.bind("move/escape", "client.mode.exit")                              -- tmux.conf:515 (switch-client -T root)

rex.mode("resize", { exclusive = true })
rex.bind("cmd+r", "client.mode.enter", { name = "resize" })

rex.bind("resize/left", "pane.resize", { direction = "left" })
rex.bind("resize/right", "pane.resize", { direction = "right" })
rex.bind("resize/up", "pane.resize", { direction = "up" })
rex.bind("resize/down", "pane.resize", { direction = "down" })

-- Hold shift for bigger steps
rex.bind("resize/shift+left", "pane.resize", {
	direction = "left",
	amount = 15,
})
rex.bind("resize/shift+right", "pane.resize", {
	direction = "right",
	amount = 15,
})

rex.bind("resize/=", "pane.balance")
rex.bind("resize/enter", "client.mode.exit")

-- Rex 의 prefix: ctrl+q. 이 아래의 Rex 키는 모두 "ctrl+q > …" 로 시작한다 (tmux 의 prefix 와 같은 꼴).
-- 왜 ctrl 인가: iOS 앱에서는 cmd 를 누를 방법이 없다. 글자 키라 화면 키보드에서도 누르기 쉽다.
-- 왜 q 인가: 다른 ctrl 키는 이미 쓴다 — ctrl+b 는 Rex 안에서 쓰는 tmux 의 prefix, ctrl+g 는 fzf-git 접두,
--   ctrl+a 는 줄 처음, ctrl+t 는 fzf 파일, ctrl+s 는 LazyVim 저장, ctrl+space 는 한/영 전환.
--   ctrl+q 의 원래 뜻(zsh push-line, 흐름 제어 XON)은 거의 안 쓰고, push-line-or-edit 은 Option+q 에 있다 (shell/rc.zsh).
-- ctrl+q 를 두 번 누르면 프로그램에 ctrl+q 를 보낸다 (tmux 의 send-prefix).
local PREFIX = "ctrl+q"
rex.bind(PREFIX .. ">" .. PREFIX, "pane.send_key", { key = PREFIX })

-- 도구 메뉴: tmux 의 prefix y (tmux.conf 의 display-menu 와 scripts/float-tool) 를 옮긴 것.
--   ctrl+q y <글자> → 그 도구를 지금 창의 floating layer 로 띄운다. 글자는 tmux 메뉴와 같다:
--     b btop · h htop · p portview · g lazygit · e nvim · r 명령 실행
--   ctrl+q y space → 명령 팔레트에 도구 목록 (rex.ui.pick). tmux 메뉴처럼 글자가 화면에 보이지 않으므로 잊었을 때 쓴다.
--   같은 도구를 다시 고르면 float-tool 과 같은 3단계: 없으면 띄우고, 떠 있으면 그리로 (최소화돼 있으면 복원),
--   이미 그 도구에 있으면 최소화. 단 nvim 과 "명령 실행" 은 tmux 처럼 매번 새로 띄운다.
-- 도구는 블록 label "tool:<이름>" 으로 알아본다 (Rex 의 창·블록에는 tmux 의 @사용자 옵션 같은 메타데이터가 없다).
-- 범위는 창: tmux 와 같이 창마다 하나씩.
-- 프로그램이 끝나면 레이어는 저절로 닫힌다 (실측). 레이어를 최소화하면 포커스는 타일 블록으로 돌아간다.
-- rex.ui.pick 은 action 의 run 안에서만 된다 (키에 함수를 직접 묶으면 안 됨). 그래서 키 → action → pick.
local SHELL_FLAVOR = "com.superlogical.terminal.shell"
local HOME = os.getenv("HOME")
local USER_SHELL = os.getenv("SHELL") or "/bin/zsh"

-- tag 가 있으면 창마다 하나 (토글), 없으면 매번 새로.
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
		needs = "portview",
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

-- Rex 서버는 launchd 가 띄운 앱이라 PATH 가 시스템 기본값뿐이다 (/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin, 실측).
-- 블록은 이 환경을 물려받으므로, 도구는 사용자 login 셸을 거쳐 띄운다: .zprofile(shell/profile.sh)이 brew·mise·개인 도구
-- PATH 를 잡은 뒤 exec 로 도구가 셸 자리를 넘겨받는다. 명령 실행(float-run)의 "$SHELL -ic" 도 이 PATH 를 물려받는다.
-- tmux 에서는 tmux 서버가 이미 login 셸 안에서 떠서 이 일이 필요 없다.
local function login_command(argv)
	local cmd = { USER_SHELL, "-lc", 'exec "$0" "$@"' }
	for _, a in ipairs(argv) do
		cmd[#cmd + 1] = a
	end
	return cmd
end

-- 사용자 login 셸에서 명령이 있는지 본다 (위와 같은 이유로 Rex 서버의 PATH 로는 못 찾는다).
-- 메뉴를 열 때마다 본다: 나중에 깔아도 설정을 다시 읽지 않고 나오게 (tmux 쪽 @has-portview 와 같은 이유).
local function has_command(name)
	local r = rex.exec({ USER_SHELL, "-lc", "command -v " .. name }, { timeout = 5 })
	return r and r.ok
end

-- 지금 블록이 있는 창과 레이어. 블록을 모르면 보이는 창.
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

-- 새 도구를 열 디렉토리: 지금 블록에서 돌고 있는 프로그램의 디렉토리 (tmux 의 pane_current_path 에 해당).
-- pwd 는 셸이 OSC 7 로 알려 줘야 채워져서, 프로세스의 실제 cwd 를 쓴다.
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
		-- 2. 이 창에 떠 있다 → 그리로 (최소화돼 있으면 복원)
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

local function find_tool(id)
	for _, t in ipairs(TOOLS) do
		if t.id == id then
			return t
		end
	end
end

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

-- 메뉴 없이 도구 하나를 바로 (rex do tool name=btop, 또는 키에 묶기)
rex.action({
	name = "tool",
	title = "Open Tool",
	args = { name = "string" },
	run = function(ctx, args)
		local t = find_tool(args.name)
		if not t then
			return nil, "unknown tool " .. tostring(args.name)
		end
		-- 메뉴에서 빠지는 도구(portview 없음)를 글자 키로 부르면, 바로 닫히는 빈 레이어 대신 아무것도 안 한다
		if t.needs and not has_command(t.needs) then
			return nil, t.needs .. " not found"
		end
		return open_tool(ctx, t)
	end,
})

rex.bind(PREFIX .. ">y>space", "tools")
for _, t in ipairs(TOOLS) do
	rex.bind(PREFIX .. ">y>" .. t.key, "tool", { name = t.id })
end

-- 머신별 설정 (chezmoi 가 관리하지 않는다). 없으면 조용히 넘어간다.
-- 문법 오류 등으로 읽다 실패하면 로그만 남기고, 위의 공용 설정은 그대로 쓴다.
local local_config = os.getenv("HOME") .. "/.config/rex/local.lua"
local f = io.open(local_config, "r")
if f then
	f:close()
	local ok, err = pcall(dofile, local_config)
	if not ok then
		rex.log("local.lua: " .. tostring(err))
	end
end
