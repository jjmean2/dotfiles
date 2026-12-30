-- 이 머신의 상태: Mac 이 잠들지 않게 붙잡기 (caffeinate).
--
--   prefix A     켜고 끈다 (tmux 의 prefix A 와 같은 글자). 결과는 macOS 알림으로 보인다
--   prefix y a   지금 상태를 보고 켜고 끄는 메뉴. 명령 팔레트의 "Caffeinate…" 와 같다
--                제목이 상태다: ☕ Awake = 여기서 켠 것이 있다, 💤 Sleepy = 없다. 다른 caffeinate 가 있으면 Sleepy 여도
--                Mac 은 잠들지 않으므로 "Others…" 행에 개수를 보이고, 들어가면 골라서 끈다.
--                이모지를 글자로 넣는 까닭: rex.ui.pick 의 icon 은 정해진 이름뿐이고 컵이나 잠 모양이 없다 (Rex 1.0.1)
--
-- 켜기: caffeinate -i -w <Rex 서버 PID> 를 detach 로 띄운다.
--   detach  action 이 끝나도 살아 있다 (아니면 Rex 가 멈춘다). tty 없는 자기 세션이 되어 패널을 닫아도 상관없다.
--   -w      detach 만으로는 서버가 끝나도 남으므로 수명을 서버에 묶는다.
--   서버는 앱과 별개 프로세스라 앱을 종료해도 caffeinate 는 남을 수 있다.
-- 켜짐 여부는 따로 적어 두지 않고, 이 서버에 묶인 caffeinate 가 있는지로 안다. Turn off 와 prefix A 가
--   끄는 것도 그것뿐이라 tmux 의 prefix A · 터미널 · Claude Code 가 띄운 것은 "Others…" 에서 직접 골라야 꺼진다.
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

-- decaffeinate 의 TARGET 칸을 사람이 읽을 말로: 언제까지 도는가
local function until_text(target)
	if target == "-" then
		return "until stopped"
	end
	return (
		target
			:gsub("%-t %d+ %(([^()]+ left)%)", "%1")
			:gsub("%-w %d+ %(gone%)", "its process is gone")
			:gsub("%-w %d+ %(([^()]+)%)", "until %1 exits")
			:gsub(" %(pid [%d, ]+%)", "")
	)
end

-- 이 머신의 모든 caffeinate: { pid, by, tty, age, ends } 의 목록. 누가 띄웠는지 가리는 규칙은 decaffeinate 에만 둔다.
-- 그 도구가 없으면 nil 이고, 메뉴에는 켜짐/꺼짐만 나온다.
local function list_all()
	local r = rex.exec({ DECAFFEINATE, "-l" }, { timeout = 5 })
	if not r or r.timed_out or r.code > 1 then -- 1 은 "없음"
		return nil
	end
	local list = {}
	for line in r.stdout:gmatch("[^\n]+") do
		-- PID  BY  TTY  AGE  PREVENTS  TARGET: 칸은 공백 둘 이상으로 갈리고, BY 와 PREVENTS 안에는 공백 하나가 있을 수 있다
		local pid, by, tty, age, target = line:match("^(%d+)%s+(.-)%s%s+(%S+)%s+(%S+)%s+.-%s%s+(.+)$")
		if pid then
			list[#list + 1] = { pid = pid, by = by, tty = tty ~= "-" and tty or nil, age = age, ends = until_text(target) }
		end
	end
	return list
end

local function status_here()
	local is_mine = {}
	for _, pid in ipairs(running()) do
		is_mine[pid] = true
	end
	local state = { on = next(is_mine) ~= nil, list = {} }
	for _, c in ipairs(list_all() or {}) do
		if is_mine[c.pid] then
			state.age = state.age or c.age
		else
			state.list[#state.list + 1] = c
		end
	end
	return state
end

-- 고른 것들을 끝낸다 (SIGTERM, caffeinate 는 그것으로 잠자기 방지를 풀고 끝난다). 감싼 명령은 계속 돈다.
-- decaffeinate 는 하나라도 caffeinate 가 아니면 아무것도 끄지 않으므로, 목록을 보는 사이 끝난 것을 먼저 뺀다.
local function stop_here(pids)
	local wanted = {}
	for _, pid in ipairs(pids or {}) do
		wanted[tostring(pid)] = true
	end
	local argv, left = { DECAFFEINATE, "-q" }, {}
	for _, c in ipairs(list_all() or {}) do
		if wanted[c.pid] then
			argv[#argv + 1] = c.pid
			left[#left + 1] = c.pid
		end
	end
	if #left > 0 then
		local r, e = rex.exec(argv, { timeout = 5 })
		if not r or not r.ok then
			return nil, r and r.stderr:gsub("%s+$", "") or e
		end
		-- 이어서 다시 그리는 메뉴에 남아 보이지 않게, 끝날 때까지 잠깐(길어야 1초) 기다린다
		-- 좀비(Z)는 끝난 것으로 본다: 감싼 명령이 도는 동안 남아 있다
		local wait = 'i=0; while [ $i -lt 20 ] && ps -o stat= -p "$1" | grep -qv "^Z"; do sleep 0.05; i=$((i+1)); done'
		rex.exec({ "/bin/sh", "-c", wait, "sh", table.concat(left, ",") }, { timeout = 5 })
	end
	return { stopped = #left }
end

-- 이 머신에서 할 일.
--   status            { on, age, list }   list 는 여기서 켠 것이 아닌 caffeinate 들
--   on · off · toggle { on }              한 뒤의 상태
--   stop (pids)       { stopped }         끝낸 개수
local function caffeinate_here(op, pids)
	if not available() then
		return nil, "caffeinate is not available on this host (macOS only)"
	elseif op == "status" then
		return status_here()
	elseif op == "stop" then
		return stop_here(pids)
	elseif op == "toggle" then
		op = #running() > 0 and "off" or "on"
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
local function ask(ctx, op, pids)
	if not ctx.server then
		return caffeinate_here(op, pids)
	end
	local outdated = "update the dotfiles on " .. ctx.server .. " first"
	local r, e = rex.server(ctx.server).call("client.action", { action = "caffeinate_host", args = { op = op, pids = pids } })
	if not r then
		e = tostring(e)
		if e:find("defines no action", 1, true) or e:find("unknown op", 1, true) then
			e = outdated
		end
		return nil, e
	elseif type(r.result) ~= "table" then
		return nil, "unexpected answer from " .. ctx.server
	elseif op == "status" and not r.result.list then
		return nil, outdated -- list 대신 글자로 된 others 를 주던 첫 판
	end
	return r.result
end

-- 다른 호스트면 이름을 붙인다: "☕ Awake @ Mac Mini"
local function at_host(ctx, text)
	return text .. (ctx.server and " @ " .. ctx.server or "")
end

local function heading(ctx, on)
	return at_host(ctx, on and "☕ Awake" or "💤 Sleepy")
end

-- 실패는 놓치지 않게 알림 대신 항목 하나짜리 팔레트로 보인다 (launch.lua 의 notify 와 같은 모양)
local function fail(ctx, err)
	local title = at_host(ctx, "Caffeinate")
	rex.log("warn", title .. ": " .. tostring(err))
	rex.ui.pick({ title = title, items = { { id = "ok", title = tostring(err) } } })
	return nil, err
end

local function change(ctx, op)
	local state, err = ask(ctx, op)
	if not state then
		return fail(ctx, err)
	end
	announce(heading(ctx, state.on), state.on and "Caffeinate is on" or "Caffeinate is off")
	return state
end

-- Others…: 여기서 켠 것이 아닌 caffeinate 를 여러 개 골라 끝낸다. 체크가 곧 확인이라 더 묻지 않는다.
-- 첫 메뉴로 돌아가면 nil, 그대로 끝내야 하면(앱이 없거나 시간이 다 됨) 이유를 돌려준다.
local function stop_others(ctx, list)
	local items = {}
	for _, c in ipairs(list) do
		items[#items + 1] = {
			id = c.pid,
			title = c.by,
			subtitle = c.ends .. " · pid " .. c.pid .. (c.tty and " · " .. c.tty or ""),
			detail = c.age,
		}
	end
	local picked, reason = rex.ui.pick({
		title = at_host(ctx, "Others"),
		placeholder = "caffeinate to stop",
		items = items,
		multiple = true,
		confirm = "Stop",
	})
	if not picked then
		return reason ~= "cancelled" and reason or nil
	elseif #picked > 0 then
		local done, err = ask(ctx, "stop", picked)
		if not done then
			fail(ctx, err)
		end
	end
end

local function menu(ctx)
	while true do
		local state, err = ask(ctx, "status")
		if not state then
			return fail(ctx, err)
		end
		local items = {
			state.on and { id = "off", title = "Turn off", detail = state.age and "on for " .. state.age or "now on" }
				or { id = "on", title = "Turn on", detail = "now off" },
		}
		if #state.list > 0 then
			items[2] = { id = "others", title = "Others…", detail = #state.list .. " running" }
		end
		local picked, reason = rex.ui.pick({ title = heading(ctx, state.on), items = items })
		if not picked then
			return { cancelled = reason }
		elseif picked ~= "others" then
			-- 메뉴가 떠 있는 동안 prefix A 로 바뀌었어도 고른 쪽이 되도록 toggle 이 아니라 on · off 를 시킨다
			return change(ctx, picked)
		end
		reason = stop_others(ctx, state.list)
		if reason then
			return { cancelled = reason }
		end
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
		description = "보고 있는 세션의 Mac 에서 caffeinate 가 켜져 있는지 보고 켜고 끈다. 다른 caffeinate 도 골라서 끈다",
		keywords = "caffeinate awake sleep keep status",
		run = menu,
	})
	rex.action({
		name = "caffeinate_host",
		title = "Caffeinate Host (internal)",
		description = "다른 호스트의 Caffeinate 가 이 머신의 일을 시키는 통로. 직접 고를 일은 없다",
		category = "Internal",
		args = { op = "string", pids = "array?" },
		run = function(_, args)
			return caffeinate_here(args.op, args.pids)
		end,
	})

	rex.bind(prefix .. ">shift+a", "toggle_caffeinate") -- A
	rex.bind(prefix .. ">y>a", "caffeinate") -- 도구 메뉴(launch.lua)의 글자와 겹치지 않게 a(wake). 거기 RESERVED 에도 적혀 있다
end
