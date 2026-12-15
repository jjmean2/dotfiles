-- 무언가를 띄우기: 도구 메뉴, 저장소·워크트리 피커.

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

----------------------------------------------------------------------------------------------------
-- 저장소 = 세션, 워크트리 = 탭. Rex 의 "Go to ___…" 팔레트 옆에 둘을 더한다:
--   cmd+p          Go to Anything…     (Rex 기본) 이미 열린 세션·블록으로
--   shift+cmd+g    Go to Directory…    (Rex 기본) 아무 디렉토리로 — 경로 입력은 이것에 맡긴다
--   prefix S       Go to Repository…   저장소를 골라 그 세션으로
--   prefix W       Worktree → Tab…     지금 세션의 저장소에서 브랜치를 골라 그 워크트리를 탭으로
-- 디렉토리·저장소는 만들지 않는다. 상태 파일도 두지 않는다: 열린 것은 Rex 가 이미 아는 것(세션 이름, 패널 cwd)으로 알아본다.

----------------------------------------------------------------------------------------------------
-- Go to Repository: 탐색 위치 아래 메인 저장소(.git 이 디렉토리인 곳)를 골라 그 세션으로 간다.
-- 세션은 이름으로 알아본다: 저장소 이름(basename)과 이름이 같은 세션이 있으면 그리로, 없으면 그 이름으로 만든다.
-- Rex 세션에는 경로가 없어서 눈에 보이는 이름을 그대로 쓴다. 이름을 바꾼 세션은 S 가 건드리지 않는다.
-- 이름이 같은 다른 저장소(app 두 개 등)는 하나로 본다 — 드물다고 보고 다루지 않는다.
-- 목록에 없는 절대 경로(/… 또는 ~/…)를 치면 그 디렉토리를 같은 규칙으로 연다 (저장소가 아니어도 된다). 만들지는 않는다.
-- 팔레트는 목록을 한 번에 받으므로 탐색이 끝나야 뜬다 ($HOME 전체가 Mac mini 에서 1.4초).
-- 피커 없이도 부를 수 있다: rex do go_to_repository path=<경로>
--
-- 탐색 설정: ~/.config/rex/repositories.json (chezmoi 밖, 머신마다). S 를 누를 때마다 읽어 reload 가 필요 없다.
--   { "roots": ["~"], "exclude": ["/Library", "node_modules"] }   ← 파일이 없을 때의 값
--   roots    탐색을 시작할 디렉토리들
--   exclude  gitignore 문법. "/" 로 시작하면 각 root 기준 그 자리만, 아니면 어느 깊이든.
--            fd 를 root 마다 --base-directory 로 돌리고 패턴은 --ignore-file 로 넘긴다. --exclude 는 root 가 여럿이면
--            "/Library" 가 첫 root 에만 고정되고 "x/Library" 가 맞지 않았다 (2026-12-15 fd 10.5.2 실측).
--   숨김 디렉토리는 설정과 상관없이 늘 건너뛴다 (.git 만 예외).
-- 고치는 길: S 목록 맨 아래 "Search settings…" 행, 또는 명령 팔레트의 "Repository Search Settings…".

local SETTINGS_FILE = HOME .. "/.config/rex/repositories.json"
local DEFAULT_SETTINGS = { roots = { "~" }, exclude = { "/Library", "node_modules" } }

local function expand(path)
	return (path:gsub("^~", HOME))
end

local function strings(list)
	local out = {}
	for _, v in ipairs(type(list) == "table" and list or {}) do
		if type(v) == "string" and v ~= "" then
			out[#out + 1] = v
		end
	end
	return out
end

-- 파일이 없거나 깨졌으면 기본값. 깨진 것은 로그에 남기고 덮어쓰지 않는다 (고칠 때까지 기본값으로 돈다).
local function load_settings()
	-- 기본값은 복사해서 준다: 설정 화면이 목록을 고쳐도 DEFAULT_SETTINGS 는 그대로
	local function defaults()
		return { roots = strings(DEFAULT_SETTINGS.roots), exclude = strings(DEFAULT_SETTINGS.exclude) }
	end
	local f = io.open(SETTINGS_FILE)
	if not f then
		return defaults()
	end
	local text = f:read("*a")
	f:close()
	local data, err = rex.json.decode(text)
	if type(data) ~= "table" then
		rex.log("warn", SETTINGS_FILE .. ": " .. tostring(err))
		return defaults(), err
	end
	local roots = strings(data.roots)
	return { roots = #roots > 0 and roots or defaults().roots, exclude = strings(data.exclude) }
end

local function save_settings(settings)
	-- 빈 표는 JSON 객체 {} 가 된다(rex.json). exclude 가 비면 읽을 때 빈 목록으로 다루므로 그대로 둔다.
	local text = assert(rex.json.encode({ roots = settings.roots, exclude = settings.exclude }, { indent = true }))
	local f, err = io.open(SETTINGS_FILE, "w")
	if not f then
		return nil, err
	end
	f:write(text, "\n")
	f:close()
	return true
end

-- 있는 디렉토리면 실제 경로(심볼릭 링크를 푼 것), 아니면 nil
local function real_dir(path)
	local r = rex.exec({ "/bin/sh", "-c", 'cd "$1" 2>/dev/null && pwd -P', "sh", expand(path) }, { timeout = 5 })
	if r and r.ok and r.stdout ~= "" then
		return (r.stdout:gsub("%s+$", ""))
	end
end

local function scan_repos(settings)
	local ignore = os.tmpname()
	local f = assert(io.open(ignore, "w"))
	f:write(table.concat(settings.exclude, "\n"), "\n")
	f:close()

	local jobs = {}
	for _, root in ipairs(settings.roots) do
		jobs[#jobs + 1] = rex.exec.start(login_command({
			"fd", "--base-directory", expand(root), "--absolute-path", "--type", "d", "--hidden", "--no-ignore",
			"--prune", "--glob", ".git", "--ignore-file", ignore,
			"--exclude", ".[!g]*", "--exclude", ".g[!i]*", "--exclude", ".gi[!t]*", "--exclude", ".git?*",
		}))
	end
	local repos, seen, errors = {}, {}, {}
	for i, job in ipairs(jobs) do
		local r = job:wait(30)
		if r and r.ok then
			for line in r.stdout:gmatch("[^\n]+") do
				local repo = line:gsub("/%.git/?$", "")
				if not seen[repo] then -- root 가 겹치면 (~ 와 ~/dev) 한 번만
					seen[repo] = true
					repos[#repos + 1] = repo
				end
			end
		else
			errors[#errors + 1] = settings.roots[i] .. ": " .. ((r and r.stderr ~= "" and r.stderr) or "fd failed")
		end
	end
	os.remove(ignore)
	table.sort(repos)
	return repos, (#errors > 0 and table.concat(errors, "; ") or nil)
end

local function sessions_by_label()
	local by_label = {}
	local r = rex.call("session.list", {})
	for _, s in ipairs((r and r.sessions) or {}) do
		by_label[s.label] = by_label[s.label] or s.session_id
	end
	return by_label
end

-- Worktree → Tab: 지금 블록이 있는 저장소의 브랜치를 고르면 그 워크트리를 지금 세션의 탭으로 연다.
-- 목록은 `wtr ls -a`: 워크트리(메인 먼저, 최근 커밋 순) → 워크트리 없는 로컬 브랜치 → 원격에만 있는 브랜치.
-- 목록에 없는 이름을 치면(allow_other) 새 브랜치다. 워크트리를 확보하는 일은 모두 `wtr add` 가 한다:
-- 있으면 그 경로, 로컬 브랜치면 그대로, 원격에만 있으면 추적 브랜치, 처음 보는 이름이면 베이스에서 새로.
-- 이미 열려 있으면 새로 열지 않고 그리로 간다: 지금 세션에서 패널의 foreground cwd 가 그 워크트리 안인 탭.
-- 피커 없이도 부를 수 있다: rex do worktree_tab branch=<브랜치> [dir=<저장소 안 경로>]

local function wtr(dir, args)
	local argv = { "wtr", "-C", dir }
	for _, a in ipairs(args) do
		argv[#argv + 1] = a
	end
	return rex.exec(login_command(argv), { timeout = 30 })
end

local function split_tabs(line)
	local f = {}
	for field in (line .. "\t"):gmatch("([^\t]*)\t") do
		f[#f + 1] = field
	end
	return f
end

local function tilde(path)
	if path:sub(1, #HOME) == HOME then
		return "~" .. path:sub(#HOME + 1)
	end
	return path
end

local function basename(path)
	return path:match("([^/]+)/*$") or path
end

-- dir 이 root 와 같거나 그 아래인지
local function under(dir, root)
	return dir == root or dir:sub(1, #root + 1) == root .. "/"
end

-- `wtr ls -a --porcelain` 의 행들. 칸: kind path branch head flags managed commit_time dirty state upstream ...
local function list_worktrees(dir)
	local r, err = wtr(dir, { "ls", "-a", "--porcelain" })
	if not r then
		return nil, err
	end
	if not r.ok then
		return nil, (r.stderr ~= "" and r.stderr or "wtr ls failed")
	end
	local rows = {}
	for line in r.stdout:gmatch("[^\n]+") do
		local f = split_tabs(line)
		rows[#rows + 1] = { kind = f[1], path = f[2] ~= "-" and f[2] or nil, branch = f[3] ~= "-" and f[3] or nil }
	end
	return rows
end

-- 경로가 어느 워크트리의 것인지: 가장 길게 맞는 워크트리 경로 (메인 체크아웃 아래에 워크트리가 있을 수 있다)
local function owner_of(dir, rows)
	local best
	for _, w in ipairs(rows) do
		if w.path and under(dir, w.path) and (not best or #w.path > #best) then
			best = w.path
		end
	end
	return best
end

-- 지금 세션에서 워크트리별로 그것을 연 탭 (패널 하나라도 그 안에 있으면)
local function open_tabs(view, rows)
	local tabs = {}
	for _, w in ipairs(view.windows or {}) do
		for _, l in ipairs(w.layers or {}) do
			for _, b in ipairs(l.blocks or {}) do
				local p = rex.call(
					"block.method",
					{ session_id = view.session_id, block_id = b.block_id, method = "process" }
				)
				local cwd = p and p.foreground and p.foreground.cwd
				local path = cwd and owner_of(cwd, rows)
				if path and not tabs[path] then
					tabs[path] = w.window_id
				end
			end
		end
	end
	return tabs
end

-- 실패를 사람에게 보인다: 항목 하나짜리 팔레트 (Rex 에는 알림 창이 없다)
local function notify(title, text)
	rex.log("warn", title .. ": " .. text)
	rex.ui.pick({ title = title, items = { { id = "ok", title = text:gsub("%s+$", "") } } })
end

local function shell_layout(path)
	return rex.layout.block({ flavor = SHELL_FLAVOR, options = { cwd = path } })
end

local function pick_worktree(ctx, args)
	local dir = args.dir or current_dir(ctx)
	local rows, err = list_worktrees(dir)
	if not rows then
		return notify("Worktrees", err)
	end
	if #rows == 0 then
		return notify("Worktrees", tilde(dir) .. " is not in a git repository")
	end
	local repo = rows[1].path -- 첫 행은 메인 체크아웃

	local view = assert(rex.session.view({}))
	local tabs = open_tabs(view, rows)

	local branch = args.branch
	if not branch then
		local items, seen = {}, {}
		for _, w in ipairs(rows) do
			local id = w.branch or w.path -- detached 워크트리는 경로로
			if not seen[id] then
				seen[id] = true
				local opened = w.path and tabs[w.path]
				items[#items + 1] = {
					id = id,
					title = w.branch or ("(detached) " .. basename(w.path)),
					subtitle = w.path and tilde(w.path) or (w.kind == "remote" and "remote only" or "no worktree"),
					icon = w.path and "folder" or (w.kind == "remote" and "globe" or "branch"),
					detail = opened and "open" or nil,
				}
			end
		end
		local picked, reason = rex.ui.pick({
			title = "Worktree → tab · " .. basename(repo),
			placeholder = "branch (type a new name to create it)",
			items = items,
			allow_other = true,
		})
		if not picked then
			return { cancelled = reason }
		end
		branch = type(picked) == "table" and picked.text or picked
	end

	-- 워크트리가 이미 있는 행(메인 체크아웃·detached 포함)은 그 경로, 아니면 wtr add 로 확보.
	-- 메인 체크아웃의 브랜치는 wtr add 가 거절하므로 먼저 목록에서 찾는다.
	local path
	for _, w in ipairs(rows) do
		if w.path and (w.branch == branch or w.path == branch) then
			path = w.path
			break
		end
	end
	if not path then
		local r, e = wtr(repo, { "add", "-q", branch })
		if not r or not r.ok or r.stdout == "" then
			return notify("wtr add " .. branch, (r and r.stderr) or e or "failed")
		end
		path = r.stdout:gsub("%s+$", "")
	end
	local name = branch:sub(1, 1) == "/" and basename(branch) or branch

	-- 목록을 다시 읽지 않아도 된다: 새로 만든 워크트리는 열린 탭이 없다
	local wid = tabs[path]
	if wid then
		assert(rex.session.focus_window({ window_id = wid }))
	else
		wid = assert(rex.session.new_window({ window_label = name, layout = shell_layout(path) })).window_id
	end
	-- 위의 둘은 서버의 활성 탭만 바꾼다. 화면의 탭은 앱이 정하므로 부른 앱에 따로 시킨다.
	rex.client.queue("session.select", { session_id = view.session_id, window_id = wid })
	return { window_id = wid, path = path }
end

-- 탐색 설정 고치기. 고르면 그 일을 하고 이 목록으로 돌아온다. Esc 는 한 단계 뒤:
-- 하위 단계에서는 이 목록으로, 이 목록에서는 부른 곳으로 (S 에서 왔으면 S 목록, 팔레트에서 왔으면 닫기).
-- "편집" 은 파일을 nvim 으로 열고 끝난다 (돌아갈 목록이 없다): 반환값 "edit".
local function repository_settings(ctx)
	while true do
		local settings = load_settings()
		local items = {}
		for i, root in ipairs(settings.roots) do
			items[#items + 1] = { id = "root:" .. i, title = root, icon = "folder", detail = "root" }
		end
		for i, pat in ipairs(settings.exclude) do
			items[#items + 1] = { id = "exclude:" .. i, title = pat, icon = "tag", detail = "exclude" }
		end
		items[#items + 1] = { id = "add-root", title = "Add root…", subtitle = "a directory to search from", icon = "plus" }
		items[#items + 1] = { id = "add-exclude", title = "Add exclude…", subtitle = "gitignore pattern", icon = "plus" }
		items[#items + 1] = { id = "edit", title = "Edit file…", subtitle = tilde(SETTINGS_FILE), icon = "document" }

		local picked = rex.ui.pick({ title = "Repository Search Settings", placeholder = "setting", items = items })
		if not picked then
			return "back"
		end

		local kind, index = picked:match("^(%a+):(%d+)$")
		if kind then
			local list = kind == "root" and settings.roots or settings.exclude
			local value = list[tonumber(index)]
			if kind == "root" and #settings.roots == 1 then
				notify("Remove root", "keep at least one root")
			else
				-- 안전한 행을 맨 위에: enter 를 연달아 눌러도 지워지지 않는다
				local act = rex.ui.pick({
					title = value,
					items = {
						{ id = "keep", title = "Keep" },
						{ id = "remove", title = "Remove " .. value, icon = kind == "root" and "folder" or "tag" },
					},
				})
				if act == "remove" then
					table.remove(list, tonumber(index))
					local ok, err = save_settings(settings)
					if not ok then
						notify("Save settings", tostring(err))
					end
				end
			end
		elseif picked == "add-root" then
			local text = rex.ui.input({ title = "Add root", placeholder = "~/dev", value = "~/", confirm = "Add" })
			if text and text ~= "" then
				if not text:match("^[/~]") then
					notify("Add root", "type an absolute path (/… or ~/…)")
				elseif not real_dir(text) then
					notify("Add root", text .. " is not a directory")
				else
					local root = tilde(expand(text):gsub("/+$", ""))
					table.insert(settings.roots, root)
					local ok, err = save_settings(settings)
					if not ok then
						notify("Save settings", tostring(err))
					end
				end
			end
		elseif picked == "add-exclude" then
			local text = rex.ui.input({ title = "Add exclude", placeholder = "node_modules  or  /Library", confirm = "Add" })
			if text and text:match("%S") then
				table.insert(settings.exclude, (text:gsub("^%s+", ""):gsub("%s+$", "")))
				local ok, err = save_settings(settings)
				if not ok then
					notify("Save settings", tostring(err))
				end
			end
		elseif picked == "edit" then
			local f = io.open(SETTINGS_FILE)
			if f then
				f:close()
			else
				save_settings(settings) -- 지금 값(기본값)으로 파일을 만들어 연다
			end
			open_tool(ctx, { id = "repositories-json", command = { "nvim", SETTINGS_FILE } })
			return "edit"
		end
	end
end

local SETTINGS_ROW = "rex:settings" -- 저장소 id 는 절대 경로라 겹치지 않는다

local function go_to_repository(ctx, args)
	local path = args.path
	local repos, err, scanned -- scanned: repos 를 찾을 때 쓴 설정
	local typed -- 열지 못한 글자: 목록으로 돌아올 때 입력칸에 되살린다
	while not path do
		-- 목록으로 돌아올 때마다 설정은 다시 읽되, 탐색은 설정이 달라졌을 때만 한다
		local settings, broken = load_settings()
		local key = table.concat(settings.roots, "\n") .. "\n\n" .. table.concat(settings.exclude, "\n")
		if key ~= scanned then
			repos, err = scan_repos(settings)
			scanned = key
		end
		local sessions = sessions_by_label()
		local items = {}
		for _, repo in ipairs(repos) do
			items[#items + 1] = {
				id = repo,
				title = basename(repo),
				subtitle = tilde(repo),
				icon = "folder",
				detail = sessions[basename(repo)] and "open" or nil,
			}
		end
		items[#items + 1] = {
			id = SETTINGS_ROW,
			title = "Search settings…",
			subtitle = (broken and "repositories.json is broken, using defaults · " or "")
				.. (err and ("error: " .. err) or ("roots: " .. table.concat(settings.roots, ", "))),
			icon = "gear",
		}
		local picked, reason = rex.ui.pick({
			title = "Go to Repository",
			placeholder = "repository, or an absolute path to open",
			value = typed,
			items = items,
			allow_other = true,
		})
		if not picked then
			return { cancelled = reason }
		end
		if picked == SETTINGS_ROW then
			if repository_settings(ctx) == "edit" then
				return { edit = SETTINGS_FILE }
			end
			typed = nil
		elseif type(picked) == "table" then
			local text = picked.text:gsub("^%s+", ""):gsub("%s+$", "")
			-- 열 수 없으면 알리고, 안내를 닫으면(enter·Esc 모두) 친 글자 그대로 목록으로 돌아간다
			typed = text
			if not text:match("^[/~]") then
				notify("Go to Repository", "no match for '" .. text .. "' · type an absolute path (/… or ~/…) to open a directory")
			else
				path = real_dir(text)
				if not path then
					notify("Go to Repository", text .. " is not a directory (directories are not created)")
				end
			end
		else
			path = picked
		end
	end
	path = expand(path):gsub("/+$", "")

	local name = basename(path)
	local sid = sessions_by_label()[name]
	if not sid then
		local r, e = rex.call("session.create", {
			label = name,
			initial_windows = { { window_label = name, layout = shell_layout(path) } },
		})
		if not r then
			return notify("session.create", tostring(e))
		end
		sid = r.session_id
	end
	rex.client.queue("session.select", { session_id = sid })
	return { session_id = sid, path = path }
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

	-- 저장소·워크트리 피커. args 를 주면 묻지 않는다 (rex do worktree_tab branch=… dir=…)
	rex.action({
		name = "worktree_tab",
		title = "Worktree → Tab…",
		description = "브랜치를 골라 그 워크트리를 지금 세션의 탭으로 연다 (없으면 wtr add 로 만든다)",
		keywords = "worktree branch git tab open new",
		args = { branch = "string?", dir = "string?" },
		run = function(ctx, args)
			return pick_worktree(ctx, args or {})
		end,
	})
	rex.action({
		name = "go_to_repository",
		title = "Go to Repository…",
		description = "git 저장소(또는 친 절대 경로의 디렉토리)를 골라 그 이름의 세션으로 간다 (없으면 만든다)",
		keywords = "go to repository repo git project session open switch",
		args = { path = "string?" },
		run = function(ctx, args)
			return go_to_repository(ctx, args or {})
		end,
	})
	rex.action({
		name = "repository_settings",
		title = "Repository Search Settings…",
		description = "Go to Repository 가 저장소를 찾을 곳(roots)과 뺄 곳(exclude)을 고친다: ~/.config/rex/repositories.json",
		keywords = "repository repo search roots exclude ignore settings go to",
		run = function(ctx)
			repository_settings(ctx)
		end,
	})
	rex.bind(prefix .. ">shift+w", "worktree_tab") -- W
	rex.bind(prefix .. ">shift+s", "go_to_repository") -- S

	-- prefix a: tmux 는 agent-state 의 에이전트 모아 보기, Rex 는 자기 Activity 목록(에이전트 상태 포함)
	rex.bind(prefix .. ">a", "pane.view_activity")
end
