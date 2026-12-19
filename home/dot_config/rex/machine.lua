-- 이 머신의 상태: Mac 이 잠들지 않게 붙잡기 (caffeinate).
--
--   prefix A     켜고 끈다 (tmux 의 prefix A 와 같은 글자). 결과는 macOS 알림으로 보인다
--   prefix y a   지금 상태를 보고 켜고 끄는 메뉴. 명령 팔레트의 "Caffeinate…" 와 같다
--
-- 켜기: caffeinate -i -w <Rex 서버 PID> 를 detach 로 띄운다.
--   detach  action 이 끝나도 살아 있다 (아니면 Rex 가 멈춘다). tty 없는 자기 세션이 되어 패널을 닫아도 상관없다.
--   -w      detach 만으로는 서버가 끝나도 남으므로 수명을 서버에 묶는다.
--   서버는 앱과 별개 프로세스라 앱을 종료해도 caffeinate 는 남을 수 있다.
-- 켜짐 여부는 따로 적어 두지 않고, 이 서버에 묶인 caffeinate 가 있는지로 안다. 끄는 것도 그것뿐이라
--   tmux 의 prefix A · 터미널 · Claude Code 가 띄운 것은 건드리지 않는다 (그것들은 decaffeinate 로 끈다).
-- Rex 에는 tmux 상태바의 커피잔처럼 늘 보이는 자리가 없어 메뉴가 그 대신이다.
--
-- 붙잡는 것은 보고 있는 세션의 머신이다: 멈추면 안 되는 작업은 거기서 돈다 (ssh 로 붙은 tmux 의 prefix A 와 같다).
--   Mac 앱은 다른 호스트의 세션을 보고 있어도 액션을 자기 Mac 의 서버에서 돌린다. 그때는 ctx.server 에 그 호스트의 이름이
--   오므로, 그쪽 설정의 caffeinate_host 액션을 불러 시킨다. 그 호스트에도 이 dotfiles 가 적용돼 있어야 한다.
--   iOS 앱은 자체 서버가 없어 액션이 처음부터 세션의 서버에서 돈다 (ctx.server 가 없다).
--   메뉴와 알림은 어느 쪽이든 액션을 시작한 서버가 낸다.

local CAFFEINATE = "/usr/bin/caffeinate"
local DECAFFEINATE = os.getenv("HOME") .. "/.jongwan/bin/decaffeinate"

local function available()
	local f = io.open(CAFFEINATE)
	if f then
		f:close()
	end
	return f ~= nil
end

-- 이 Lua 를 돌리는 서버의 PID. rex.exec 로 띄운 명령의 부모가 그것이다.
-- rex.call("server.status") 는 쓰지 않는다: rex.call 은 보고 있는 세션의 서버로 가므로 다른 호스트의 PID 가 올 수 있다.
local function server_pid()
	local r = assert(rex.exec({ "/bin/sh", "-c", "echo $PPID" }, { timeout = 5 }))
	local pid = assert(r.stdout:match("^%d+"), "could not find the Rex server's PID")
	return pid -- assert 를 바로 돌려주면 메시지까지 두 값이 되어 caffeinate 의 인자로 붙는다
end

-- 이 서버에 묶인 caffeinate 의 PID 들. 꺼져 있으면 빈 목록.
local function running()
	local r = assert(rex.exec({ "/usr/bin/pgrep", "-f", "^" .. CAFFEINATE .. " -i -w " .. server_pid() .. "$" }, { timeout = 5 }))
	if r.code > 1 or r.timed_out then -- 1 은 "없음"
		error("pgrep failed: " .. r.stderr)
	end
	local pids = {}
	for pid in r.stdout:gmatch("%d+") do
		pids[#pids + 1] = pid
	end
	return pids
end

local function turn_on()
	if #running() == 0 then
		assert(rex.exec.start({ CAFFEINATE, "-i", "-w", server_pid() }, { detach = true, stdout = false, stderr = false }))
	end
end

local function turn_off()
	local pids = running()
	if #pids > 0 then
		-- 그사이 스스로 끝난 것이 있으면 kill 이 실패하지만 결과는 같다
		rex.exec({ "/bin/kill", unpack(pids) }, { timeout = 5 })
	end
end

-- 알림은 기다리지 않는다
local function announce(title, text)
	local script = string.format("display notification %q with title %q", text, title)
	rex.exec.start({ "/usr/bin/osascript", "-e", script }, { detach = true, stdout = false, stderr = false })
end

-- decaffeinate 의 목록에서 우리 것이 켜져 있은 시간과, 나머지를 누가 띄웠는지("claude ×2, shell (zsh)")를 얻는다.
-- 누가 띄웠는지 가리는 규칙은 그 도구에만 둔다. 도구가 없으면 둘 다 nil 이고 메뉴에는 켜짐/꺼짐만 나온다.
local function details(mine)
	local r = rex.exec({ DECAFFEINATE, "-l" }, { timeout = 5 })
	if not r or not r.ok then
		return nil, nil
	end
	local is_mine = {}
	for _, pid in ipairs(mine) do
		is_mine[pid] = true
	end
	local age, names, count = nil, {}, {}
	for line in r.stdout:gmatch("[^\n]+") do
		-- PID  BY  TTY  AGE ... : 칸은 공백 둘 이상으로 갈리고 BY 안에는 공백 하나가 있을 수 있다
		local pid, by, a = line:match("^(%d+)%s+(.-)%s%s+%S+%s+(%S+)")
		if pid and is_mine[pid] then
			age = age or a
		elseif pid then
			if not count[by] then
				names[#names + 1] = by
			end
			count[by] = (count[by] or 0) + 1
		end
	end
	for i, by in ipairs(names) do
		names[i] = count[by] > 1 and (by .. " ×" .. count[by]) or by
	end
	return age, #names > 0 and table.concat(names, ", ") or nil
end

-- 이 머신에서 할 일. op: status · on · off · toggle. 한 뒤의 상태를 돌려주고, 자세한 것(age, others)은 status 만 준다.
local function caffeinate_here(op)
	if not available() then
		return nil, "caffeinate is not available on this host (macOS only)"
	end
	local mine = running()
	local on = #mine > 0
	if op == "status" then
		local age, others = details(mine)
		return { on = on, age = age, others = others }
	elseif op == "toggle" then
		op = on and "off" or "on"
	end
	if op == "on" then
		turn_on()
	elseif op == "off" then
		turn_off()
	else
		return nil, "unknown op " .. tostring(op)
	end
	return { on = op == "on" }
end

-- 보고 있는 세션의 머신에 시킨다. 다른 호스트면 그쪽 caffeinate_host 를 부른다.
local function ask(ctx, op)
	if not ctx.server then
		return caffeinate_here(op)
	end
	local r, e = rex.server(ctx.server).call("client.action", { action = "caffeinate_host", args = { op = op } })
	if not r then
		e = tostring(e)
		if e:find("defines no action", 1, true) then
			e = "update the dotfiles on " .. ctx.server .. " first"
		end
		return nil, e
	elseif type(r.result) ~= "table" then
		return nil, "unexpected answer from " .. ctx.server
	end
	return r.result
end

local function heading(ctx)
	return "Caffeinate" .. (ctx.server and " on " .. ctx.server or "")
end

-- 실패는 놓치지 않게 알림 대신 항목 하나짜리 팔레트로 보인다 (launch.lua 의 notify 와 같은 모양)
local function fail(ctx, err)
	rex.log("warn", heading(ctx) .. ": " .. tostring(err))
	rex.ui.pick({ title = heading(ctx), items = { { id = "ok", title = tostring(err) } } })
	return nil, err
end

local function change(ctx, op)
	local state, err = ask(ctx, op)
	if not state then
		return fail(ctx, err)
	end
	announce(heading(ctx), state.on and "On" or "Off")
	return state
end

local function menu(ctx)
	local state, err = ask(ctx, "status")
	if not state then
		return fail(ctx, err)
	end
	local host = ctx.server or "this Mac"
	local items = {
		state.on and { id = "off", title = "Turn off", subtitle = "Let " .. host .. " sleep again" }
			or { id = "on", title = "Turn on", subtitle = "Keep " .. host .. " awake until you turn it off or its Rex server exits" },
	}
	if state.others then
		-- 보여 주기만 하는 행: 고르면 그냥 닫힌다
		items[2] = { id = "others", title = "Also running: " .. state.others, subtitle = "Not started here · stop with decaffeinate" }
	end
	local status = state.on and ("on" .. (state.age and " for " .. state.age or "")) or "off"
	local picked, reason = rex.ui.pick({ title = heading(ctx) .. ": " .. status, items = items })
	if not picked then
		return { cancelled = reason }
	elseif picked ~= "others" then
		-- 메뉴가 떠 있는 동안 prefix A 로 바뀌었어도 고른 쪽이 되도록 toggle 이 아니라 on · off 를 시킨다
		return change(ctx, picked)
	end
end

return function(prefix)
	rex.action({
		name = "toggle_caffeinate",
		title = "Toggle Caffeinate",
		description = "보고 있는 세션의 Mac 이 잠들지 않게 붙잡는 caffeinate 를 켜고 끈다",
		keywords = "caffeinate awake sleep keep",
		run = function(ctx)
			return change(ctx, "toggle")
		end,
	})
	rex.action({
		name = "caffeinate",
		title = "Caffeinate…",
		description = "보고 있는 세션의 Mac 에서 caffeinate 가 켜져 있는지 보고 켜고 끈다",
		keywords = "caffeinate awake sleep keep status",
		run = menu,
	})
	rex.action({
		name = "caffeinate_host",
		title = "Caffeinate Host (internal)",
		description = "다른 호스트의 Caffeinate 가 이 머신의 일을 시키는 통로. 직접 고를 일은 없다",
		category = "Internal",
		args = { op = "string" },
		run = function(_, args)
			return caffeinate_here(args.op)
		end,
	})

	rex.bind(prefix .. ">shift+a", "toggle_caffeinate") -- A
	rex.bind(prefix .. ">y>a", "caffeinate") -- 도구 메뉴(launch.lua)의 글자와 겹치지 않게 a(wake)
end
