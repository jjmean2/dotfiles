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
-- 붙잡는 것은 이 Lua 가 도는 머신이다 (launch.lua 의 "호스트" 에서 말하는 "실행"): Mac 앱은 다른 호스트의 세션을
--   보고 있어도 자기 Mac, iOS 앱은 자체 서버가 없어 보고 있는 세션의 서버.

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
local function announce(text)
	local script = string.format("display notification %q with title %q", text, "Caffeinate")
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

local function menu()
	local mine = running()
	local on = #mine > 0
	local age, others = details(mine)
	local items = {
		on and { id = "off", title = "Turn off", subtitle = "Let this Mac sleep again" }
			or { id = "on", title = "Turn on", subtitle = "Keep this Mac awake until you turn it off or the Rex server exits" },
	}
	if others then
		-- 보여 주기만 하는 행: 고르면 그냥 닫힌다
		items[2] = { id = "others", title = "Also running: " .. others, subtitle = "Not started here · stop with decaffeinate" }
	end
	local picked, reason = rex.ui.pick({
		title = "Caffeinate: " .. (on and ("on" .. (age and " for " .. age or "")) or "off"),
		items = items,
	})
	-- 메뉴가 떠 있는 동안 prefix A 로 바뀌었어도 고른 쪽이 되도록 토글하지 않고 켜기·끄기를 따로 부른다
	if picked == "on" then
		turn_on()
		announce("On")
	elseif picked == "off" then
		turn_off()
		announce("Off")
	elseif not picked then
		return { cancelled = reason }
	end
end

return function(prefix)
	rex.action({
		name = "toggle_caffeinate",
		title = "Toggle Caffeinate",
		description = "Mac 이 잠들지 않게 붙잡는 caffeinate 를 켜고 끈다",
		keywords = "caffeinate awake sleep keep",
		run = function()
			if not available() then
				return nil, "caffeinate is not available on this machine"
			end
			local was_on = #running() > 0
			if was_on then
				turn_off()
			else
				turn_on()
			end
			announce(was_on and "Off" or "On")
			return { on = not was_on }
		end,
	})
	rex.action({
		name = "caffeinate",
		title = "Caffeinate…",
		description = "caffeinate 가 켜져 있는지 보고 켜고 끈다",
		keywords = "caffeinate awake sleep keep status",
		run = function()
			if not available() then
				return nil, "caffeinate is not available on this machine"
			end
			return menu()
		end,
	})

	rex.bind(prefix .. ">shift+a", "toggle_caffeinate") -- A
	rex.bind(prefix .. ">y>a", "caffeinate") -- 도구 메뉴(launch.lua)의 글자와 겹치지 않게 a(wake)
end
