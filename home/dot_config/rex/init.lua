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
