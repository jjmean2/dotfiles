-- 블록·창 다루기: 분할·포커스·크기.

return function(_prefix) -- 지금은 prefix 키가 없다 (cmd+r)
	-- 크기 모드: cmd+r 로 들어가 방향키로 조절, enter 로 나온다. shift 를 누르면 크게.
	rex.mode("resize", { exclusive = true })
	rex.bind("cmd+r", "client.mode.enter", { name = "resize" })

	for _, dir in ipairs({ "left", "right", "up", "down" }) do
		rex.bind("resize/" .. dir, "pane.resize", { direction = dir })
	end
	rex.bind("resize/shift+left", "pane.resize", { direction = "left", amount = 15 })
	rex.bind("resize/shift+right", "pane.resize", { direction = "right", amount = 15 })

	rex.bind("resize/=", "pane.balance")
	rex.bind("resize/enter", "client.mode.exit")
end
