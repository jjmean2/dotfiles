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
--   prefix y space   명령 팔레트에 도구 목록 — 글자를 잊었을 때 (설명 앞에 글자를 보여 준다: "y b · 자원 모니터").
--                    안내일 뿐이다: 목록에서 글자를 치면 검색어가 된다
--   prefix y ,       이 머신의 명령(아래 LOCAL_FILE)을 고친다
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

-- 이 머신의 명령: ~/.config/rex/tools.local (chezmoi 밖). 형식과 예시는 tools.local.example.
-- tmux 의 tools.local 과 형식·규칙은 같지만(scripts/tools-menu) 파일은 따로다: Rex 와 tmux 에서 쓰는 명령이 다를 수 있다.
-- 목록과 실행은 부를 때마다 파일을 읽는다. 글자 키만 설정을 읽을 때 묶이므로 새 글자는 reload 가 필요하고,
-- "Edit commands…" 로 연 편집기를 닫으면 저절로 한다 (EDIT_SH).
local LOCAL_FILE = HOME .. "/.config/rex/tools.local"
local RESERVED = { a = true } -- machine.lua 의 prefix y a
for _, t in ipairs(TOOLS) do
	RESERVED[t.key] = true
end

local function trim(text)
	return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- 이름과 명령으로 만든 짧은 번호. toggle 의 이름표에 붙여, 명령을 고치면 예전 것으로 가지 않고 새로 띄우게 한다
local function short_hash(text)
	local h = 7
	for i = 1, #text do
		h = (h * 131 + text:byte(i)) % 16777216
	end
	return string.format("%06x", h)
end

-- 파일을 읽어 도구 목록(TOOLS 와 같은 꼴)과 틀린 곳의 설명 목록을 돌려준다. 파일이 없으면 둘 다 빈 목록.
-- 틀린 곳이 있는 항목은 도구에서 빼고 첫 번째 까닭만 알린다. 설정을 읽는 중에도 부르므로 예외를 내지 않는다.
local function local_tools()
	local tools, problems, used = {}, {}, {}
	local f = io.open(LOCAL_FILE)
	local text = f and f:read("*a") or ""
	if f then
		f:close()
	end

	local item -- 지금 읽는 항목. bad 면 이미 알렸다
	local function problem(line, why)
		if not (item and item.bad) then
			problems[#problems + 1] = "line " .. line .. ": " .. why
		end
		item = item or {} -- 첫 [이름] 앞의 것
		item.bad = true
	end
	local function finish()
		if item and not item.bad and not item.kind then
			problem(item.line, "no run or toggle")
		end
		if not item or item.bad then
			return
		end
		local key, taken = item.key, nil
		if key and (RESERVED[key] or used[key]) then
			key, taken = nil, key -- 겹친 글자는 앞의 것이 갖는다 (기본 도구, 그다음은 파일 순서)
		elseif key then
			used[key] = true
		end
		local tool = {
			id = "local#" .. #tools + 1 .. " " .. item.name, -- 목록에서만 쓴다. run 은 블록 이름표도 된다
			key = key,
			title = item.name,
			subtitle = (taken and "key " .. taken .. " is taken · " or "") .. item.command,
		}
		if item.kind == "toggle" then
			tool.tag = "local:" .. item.name .. "#" .. short_hash(item.name .. "\n" .. item.command)
			tool.command = { USER_SHELL, "-ic", item.command }
		else
			tool.command = { HOME .. "/.config/tmux/scripts/float-run", item.command }
		end
		tools[#tools + 1] = tool
	end

	local n = 0
	for raw in (text .. "\n"):gmatch("([^\n]*)\n") do
		n = n + 1
		local line = trim(raw)
		local name = line:match("^%[(.*)%]$")
		local field, value = line:match("^([^=]*)=(.*)$")
		field, value = trim(field or ""), trim(value or "")
		if line == "" or line:sub(1, 1) == "#" then
			-- 빈 줄과 주석
		elseif name then
			finish()
			item = { line = n, name = trim(name) }
			if item.name == "" then
				problem(n, "empty name")
			end
		elseif not item then
			problem(n, "expected [name] first")
		elseif not line:find("=", 1, true) then
			problem(n, "expected 'field = value'")
		elseif field == "key" then
			if item.key then
				problem(n, "key is given twice")
			elseif not value:match("^%w$") then
				problem(n, "key must be one letter or digit")
			else
				item.key = value
			end
		elseif field == "run" or field == "toggle" then
			if item.kind then
				problem(n, "use only one of run and toggle")
			elseif value == "" then
				problem(n, "empty command")
			else
				item.kind, item.command = field, value
			end
		else
			problem(n, "unknown field '" .. field .. "'")
		end
	end
	finish()
	return tools, problems
end

-- 명령 파일을 여는 도구. 처음이면 예시를 베껴 시작한다 (모두 주석이라 아무것도 늘지 않는다).
-- 닫으면 새 글자 키가 듣게 설정을 다시 읽는다. rex 는 login 셸의 PATH 에 없어 Rex 가 블록에 주는 REX_BIN_DIR 로 부른다.
local EDIT_SH = [[
[ -e "$1" ] || [ ! -r "$1.example" ] || cat "$1.example" >"$1"
nvim "$1"
out=$("$REX_BIN_DIR/rex" config reload 2>&1) && exit
printf '%s\n\nrex config reload failed. Press Enter to close.' "$out"
read -r _
]]
local EDIT_TOOL = {
	id = "edit",
	key = ",",
	title = "Edit commands…",
	tag = "tools.local",
	command = { "/bin/sh", "-c", EDIT_SH, "sh", LOCAL_FILE },
}

-- 이름(id)으로 찾는다. "local:<글자>" 는 지금 파일에서 그 글자를 가진 명령이다: 키를 묶은 뒤 파일이 바뀌었어도
-- 목록에 보이는 것과 같은 것이 돈다.
local function find_tool(id)
	for _, t in ipairs(TOOLS) do
		if t.id == id then
			return t
		end
	end
	if id == EDIT_TOOL.id then
		return EDIT_TOOL
	end
	local key = tostring(id):match("^local:(%w)$")
	for _, t in ipairs(key and local_tools() or {}) do
		if t.key == key then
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
-- 새 떠 있는 셸 (tmux 의 prefix * · +). Rex 내장 pane.new_floating 은 디렉토리도 자리도 받지 않아 직접 띄운다.
--   main     저장소의 메인 워크트리 루트. Rex 세션에는 tmux 의 "세션 시작 디렉토리" 가 없고, 저장소 = 세션이라 이것이 가장 가깝다
--   current  지금 블록의 디렉토리

-- 메인 루트는 새 블록이 스스로 찾아 옮긴 뒤 셸에 자리를 넘긴다: 블록은 세션의 호스트에서 돌아 원격에서도 그대로 되고,
-- 거기에 wtr 이나 이 dotfiles 가 없어도 git 과 sh 면 된다. (rex.exec 는 이 설정이 있는 머신에서 돌고, 세션의 호스트에서
-- 도는 rex.exec.session 은 문서에는 있지만 Rex 1.0.1 에 없다.)
-- 저장소 밖이거나 git 이 없으면 시작한 곳(지금 블록의 디렉토리)에 남는다.
-- 서브모듈은 목록의 첫 줄이 .git/modules 안이라 그 작업 트리의 루트로 간다.
local MAIN_ROOT_SH = [[
root=$(git worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p')
case $root in */.git/modules/*) root=$(git rev-parse --show-toplevel 2>/dev/null) ;; esac
[ -n "$root" ] && cd "$root" 2>/dev/null
exec "${SHELL:-/bin/sh}" -l
]]
local TOP_RIGHT = { 0.5, 0, 0.5, 0.5 } -- 오른쪽 위 사분면 (tmux 와 같다. prefix g 의 alt+2 자리)

local function new_float(ctx, dir)
	local win = locate(assert(rex.session.view({})), ctx.block_id)
	if not win then
		return nil, "no window"
	end
	local options = { cwd = current_dir(ctx) }
	if dir == "main" then
		options.shell = "none" -- 마지막에 login 셸이 되므로 시작 파일을 두 번 읽지 않게
		options.command = { "/bin/sh", "-c", MAIN_ROOT_SH }
	end
	return rex.session.new_layer({
		window_id = win.window_id,
		bounds = TOP_RIGHT,
		focus = true,
		layout = rex.layout.block({ flavor = SHELL_FLAVOR, options = options }),
	})
end

----------------------------------------------------------------------------------------------------
-- 저장소 = 세션, 워크트리 = 탭. Rex 의 "Go to ___…" 팔레트 옆에 둘을 더한다:
--   cmd+p          Go to Anything…     (Rex 기본) 이미 열린 세션·블록으로
--   shift+cmd+g    Go to Directory…    (Rex 기본) 아무 디렉토리를 탭으로
--   prefix S       Go to Repository…   저장소나 디렉토리를 골라 그 세션으로
--   prefix W       Go to Worktree…     지금 세션의 저장소에서 브랜치를 골라 그 워크트리를 탭으로 (맨 아래 행은 워크트리 지우기)
-- 디렉토리·저장소는 만들지 않는다. 무엇이 열려 있는지는 파일에 적지 않고 Rex 가 이미 아는 것(세션 이름, 패널 cwd)으로 알아본다.

----------------------------------------------------------------------------------------------------
-- Go to Repository: 탐색 위치 아래 메인 저장소(.git 이 디렉토리인 곳)를 골라 그 세션으로 간다.
-- 세션은 이름으로 알아본다: 저장소 이름(basename)과 이름이 같은 세션이 있으면 그리로, 없으면 그 이름으로 만든다.
-- Rex 세션에는 경로가 없어서 눈에 보이는 이름을 그대로 쓴다. 이름을 바꾼 세션은 S 가 건드리지 않는다.
-- 이름이 같은 다른 저장소(app 두 개 등)는 하나로 본다 — 드물다고 보고 다루지 않는다.
-- 저장소가 아닌 디렉토리는 "Go to Directory…" 행에서 고르거나 절대 경로(/… 또는 ~/…)를 친다. 디렉토리를 만들지는 않는다.
-- 열린 세션 사이를 옮겨 다니는 일은 Rex 기본 기능(prefix s · prefix w)에 맡긴다.
-- 팔레트는 목록을 한 번에 받고 떠 있는 동안 더할 수 없다 (Rex 1.0.1). 탐색을 기다리면 $HOME 전체가 Mac mini 에서 1.4초라,
-- 지난 탐색 결과(캐시)를 바로 띄우고 다음 번을 위해 뒤에서 다시 탐색해 둔다. 기다리며 탐색하는 때는 셋:
--   캐시가 없을 때, 탐색 설정이 캐시를 만든 때와 다를 때, 목록의 "Rescan…" 행을 골랐을 때 (방금 만든 저장소).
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

local function basename(path)
	return path:match("([^/]+)/*$") or path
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

-- 파일 내용을 통째로 바꾼다. 옆의 임시 파일에 다 썼을 때만 바꾸므로 실패하면 예전 파일이 그대로 남는다.
-- 디스크가 차면 write·close 는 예외 없이 nil 을 돌려준다: 둘 다 봐야 한다. true 또는 nil 과 이유.
local function replace_file(path, text)
	local tmp = path .. ".tmp"
	local f, err = io.open(tmp, "w")
	if not f then
		return nil, err
	end
	local ok, e = f:write(text)
	local closed, close_err = f:close()
	if ok and not closed then
		ok, e = closed, close_err
	end
	if ok then
		ok, e = os.rename(tmp, path)
	end
	if not ok then
		os.remove(tmp)
		return nil, e
	end
	return true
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
	return replace_file(SETTINGS_FILE, text .. "\n")
end

-- 있는 디렉토리면 실제 경로(심볼릭 링크를 푼 것), 아니면 nil
local function real_dir(path)
	local r = rex.exec({ "/bin/sh", "-c", 'cd "$1" 2>/dev/null && pwd -P', "sh", expand(path) }, { timeout = 5 })
	if r and r.ok and r.stdout ~= "" then
		return (r.stdout:gsub("%s+$", ""))
	end
end

-- 탐색 결과 캐시. 첫 줄은 탐색에 쓴 설정, 둘째 줄은 탐색을 시작한 때(epoch), 그 뒤는 찾은 .git 디렉토리들.
-- 지워도 된다: 없으면 다시 탐색한다.
local CACHE_FILE = HOME .. "/.cache/rex/repositories"

-- 설정을 한 줄로. 캐시의 첫 줄과 다르면 그 캐시는 쓰지 않는다. 저장할 때 캐시를 지우는 대신 읽을 때 비교하므로
-- 파일을 직접 고쳐도 걸린다.
local function settings_key(settings)
	return table.concat(settings.roots, "\t") .. "\t\t" .. table.concat(settings.exclude, "\t")
end

-- 탐색은 셸 스크립트 하나가 캐시 쓰기까지 한다: 뒤에서 도는 탐색은 action 이 끝난 뒤에 끝나 Lua 가 결과를 받을 수 없다.
-- 모든 root 가 성공했을 때만 캐시를 바꾼다. 찾은 것은 실패했을 때도 stdout 으로 낸다.
-- 인자: 캐시 파일, 설정 키, exclude 패턴들(줄바꿈으로), root...
local SCAN_SH = [[
cache=$1 key=$2 exclude=$3
shift 3
mkdir -p "${cache%/*}" || exit 1
ignore=$(mktemp "$cache.XXXXXX") && out=$(mktemp "$cache.XXXXXX") || exit 1
trap 'rm -f "$ignore" "$out"' EXIT
printf '%s\n' "$exclude" >"$ignore"
printf '%s\n' "$key" "$(date +%s)" >"$out"
rc=0
for root; do
	fd --base-directory "$root" --absolute-path --type d --hidden --no-ignore \
		--prune --glob .git --ignore-file "$ignore" \
		--exclude '.[!g]*' --exclude '.g[!i]*' --exclude '.gi[!t]*' --exclude '.git?*' >>"$out" || rc=1
done
cat "$out"
[ "$rc" = 0 ] && mv -f "$out" "$cache"
exit "$rc"
]]

local function scan_command(settings)
	local argv = { "/bin/sh", "-c", SCAN_SH, "sh", CACHE_FILE, settings_key(settings), table.concat(settings.exclude, "\n") }
	for _, root in ipairs(settings.roots) do
		argv[#argv + 1] = expand(root)
	end
	return login_command(argv)
end

-- 캐시 형식의 글 → 저장소 목록, 탐색한 때. 설정이 다르면 nil.
local function parse_scan(text, settings)
	local key, at, body = text:match("^([^\n]*)\n(%d+)\n(.*)$")
	if key ~= settings_key(settings) then
		return nil
	end
	local repos, seen = {}, {}
	for line in body:gmatch("[^\n]+") do
		local repo = line:gsub("/%.git/?$", "")
		if not seen[repo] then -- root 가 겹치면 (~ 와 ~/dev) 한 번만
			seen[repo] = true
			repos[#repos + 1] = repo
		end
	end
	table.sort(repos)
	return repos, tonumber(at)
end

local function cached_repos(settings)
	local f = io.open(CACHE_FILE)
	if not f then
		return nil
	end
	local text = f:read("*a")
	f:close()
	return parse_scan(text, settings)
end

-- 탐색이 끝날 때까지 기다린다. 저장소 목록, 탐색한 때, 오류(일부 root 만 실패해도)
local function scan_repos(settings)
	local r, e = rex.exec(scan_command(settings), { timeout = 30 })
	local repos, at = parse_scan(r and r.stdout or "", settings)
	local err
	if not r then
		err = tostring(e)
	elseif r.timed_out then
		err = "search timed out"
	elseif not r.ok then
		err = r.stderr ~= "" and r.stderr:gsub("%s+$", "") or "search failed"
	end
	return repos or {}, at, err
end

-- 기다리지 않고 캐시만 새로 만든다. detach 가 아니면 action 이 끝날 때 Rex 가 멈춘다.
local function refresh_cache(settings)
	return rex.exec.start(scan_command(settings), { detach = true, stdout = false, stderr = false })
end

local function ago(at)
	local s = math.max(0, os.time() - (at or os.time()))
	if s < 60 then
		return "just now"
	elseif s < 3600 then
		return math.floor(s / 60) .. "m ago"
	elseif s < 86400 then
		return math.floor(s / 3600) .. "h ago"
	end
	return math.floor(s / 86400) .. "d ago"
end

-- S 목록에서 고른 저장소의 기록. 한 줄에 "<epoch>\t<호스트>\t<경로>", 최근 것이 위. 이 머신의 저장소는 호스트가 "-".
-- 같은 저장소는 한 줄만 두고 HISTORY_MAX 줄로 자르므로 고를수록 커지지 않는다. 지워도 된다: 최근 묶음만 빠진다.
-- 피커를 띄운 머신에 남긴다: 다른 호스트의 저장소도 여기 적으므로 호스트끼리 주고받는 모양은 그대로다.
-- Rex 의 세션 목록(prefix s)으로 옮겨 간 것은 남지 않는다. session.list 는 이름과 id 만 준다 (Rex 1.0.1).
local HISTORY_DIR = HOME .. "/.local/state/rex"
local HISTORY_FILE = HISTORY_DIR .. "/repository-history"
local HISTORY_MAX = 200

-- 기록의 줄들. 있는 파일을 읽지 못했으면 nil (로그를 남긴다). 파일이 없는 것은 빈 기록이다.
-- f:lines() 는 읽기 오류를 예외로 던져 S 목록까지 막으므로 쓰지 않는다.
local function history_lines()
	local f, err = io.open(HISTORY_FILE)
	local text
	if f then
		text, err = f:read("*a")
		f:close()
	elseif err:find("no such file", 1, true) then -- 오류 번호는 무엇이든 1 이라 글로 가른다 (Rex 1.0.1)
		return {}
	end
	if not text then
		rex.log("warn", HISTORY_FILE .. ": " .. tostring(err))
		return nil
	end
	local lines = {}
	for line in text:gmatch("[^\n]+") do
		lines[#lines + 1] = line
	end
	return lines
end

local function history_key(host, path)
	return (host.remote and host.name or "-") .. "\t" .. path
end

-- 실패해도 순서에만 영향이 있으므로 로그만 남긴다
local function record_repo(host, path)
	local old_lines = history_lines()
	if not old_lines then
		return -- 읽지 못한 기록을 새 기록으로 덮지 않는다
	end
	local key = history_key(host, path)
	local lines = { os.time() .. "\t" .. key }
	for _, line in ipairs(old_lines) do
		if #lines == HISTORY_MAX then
			break
		end
		local old = line:match("^%d+\t(.+)$") -- 깨진 줄은 nil: 옮겨 적지 않는다
		if old and old ~= key then
			lines[#lines + 1] = line
		end
	end
	local text = table.concat(lines, "\n") .. "\n"
	local ok, err = replace_file(HISTORY_FILE, text)
	if not ok then -- 처음 한 번: 디렉토리가 없다
		rex.exec({ "/bin/mkdir", "-p", HISTORY_DIR }, { timeout = 5 })
		ok, err = replace_file(HISTORY_FILE, text)
	end
	if not ok then
		rex.log("warn", HISTORY_FILE .. ": " .. tostring(err))
	end
end

-- S 목록의 순서: 열린 세션 → 최근 고른 것 → 나머지. 열린 것끼리도 최근 고른 순, 기록에 없으면 받은 순서(경로순).
local function order_repos(host, repos, sessions)
	local rank, index = {}, {}
	for i, line in ipairs(history_lines() or {}) do
		local key = line:match("^%d+\t(.+)$")
		if key then
			rank[key] = rank[key] or i
		end
	end
	local out = {}
	for i, repo in ipairs(repos) do
		out[i], index[repo] = repo, i
	end
	table.sort(out, function(a, b)
		local open_a, open_b = sessions[basename(a)] ~= nil, sessions[basename(b)] ~= nil
		if open_a ~= open_b then
			return open_a
		end
		local rank_a = rank[history_key(host, a)] or math.huge
		local rank_b = rank[history_key(host, b)] or math.huge
		if rank_a ~= rank_b then
			return rank_a < rank_b
		end
		return index[a] < index[b]
	end)
	return out
end

-- call: 그 서버를 부르는 함수 (아래 "호스트")
local function sessions_by_label(call)
	local by_label = {}
	local r = call("session.list", {})
	for _, s in ipairs((r and r.sessions) or {}) do
		by_label[s.label] = by_label[s.label] or s.session_id
	end
	return by_label
end

-- 호스트가 여럿일 때. S 와 W 에는 네 환경이 얽힌다 (resolve_env):
--   화면  액션을 부른 앱. 세션을 보여 줄 곳
--   실행  이 Lua 가 도는 머신. 맥·윈도우 앱은 자기 컴퓨터, iOS 앱은 자체 서버가 없어 보고 있는 세션의 서버
--   현재  보고 있는 세션의 서버. ctx.server, 없으면 실행과 같다. rex.call 은 늘 여기로 간다
--   대상  일을 할 서버. S 는 저장소를 찾고 세션을 만들 곳: 처음에는 현재이고 "Other host…" 행으로 바꾼다.
--         W 는 늘 현재다: 워크트리는 보고 있는 세션의 탭이다
-- 조합마다 나누지 않고 두 가지를 따로 정한다: 대상에 만드는 법(create_method)과 화면에 보이는 법(show_method).
-- 안 되는 조합은 만들기 전에 이유를 알린다. 만들 수는 있고 보일 수 없으면 만든 뒤 Rex 의 세션 목록을 연다.
--
-- 다른 호스트의 일은 그쪽 설정 파일의 repository_host 액션이 한다. 그쪽 Lua 가 자기 캐시·설정으로 답하므로
-- 그 호스트에도 이 dotfiles 가 적용돼 있어야 한다. 한 번의 호출은 10초 안에 끝나야 한다 (Rex 의 제한).
-- 액션을 따로 둔 까닭: Rex 는 모르는 인자를 조용히 버린다. go_to_repository 에 인자를 더하면 옛 dotfiles 인 호스트는
-- 답하는 대신 자기 피커를 띄운다 (2026-12-19 실측). 없는 액션은 바로 not_found 로 실패한다.
-- op: info(쓸 수 있는지) · list(저장소·세션 목록) · dirs(하위 디렉토리) · open(세션을 찾거나 만들고 ID 만 돌려준다)
--     · wtr(W 의 wtr 명령). op 를 더하기만 하면 PROTOCOL 은 그대로 둔다: 모르는 op 는 실패하고 안내가 뜬다.
-- 주고받는 모양을 바꾸면 PROTOCOL 을 올린다: 한쪽만 업데이트한 호스트를 info 가 걸러 낸다.
local PROTOCOL = 1
local WINDOWS = package.config:sub(1, 1) == "\\"
local NO_WINDOWS = "Windows is not supported"

local function file_exists(path)
	local f = io.open(path)
	return f ~= nil and f:close()
end

local function resolve_env(ctx)
	local env = { current = ctx.server, mac = file_exists("/usr/bin/osascript") }
	if ctx.server then
		-- 실행과 현재가 다르면 자체 서버를 가진 앱이 부른 것이다: 앱이 이 머신에 있다
		env.client, env.app_here = true, true
	elseif ctx.client_id then
		local c = rex.call("client.inspect", { client_id = ctx.client_id })
		c = c and (c.client or c)
		local info = c and c.info or {}
		env.client = info.kind == "app"
		env.app_here = env.client
			and info.platform ~= "ios"
			and c.principal ~= nil
			and c.principal.transport == "unix"
	end
	if env.app_here then
		env.name = env.mac and "This Mac" or "This Computer"
	else
		env.name = "This Host" -- 화면과 다른 머신 (아이폰에서 볼 때)
	end
	return env
end

-- 대상(원격이면 remote)에 세션을 만드는 법. 없으면 nil 과 이유
local function create_method(env, remote)
	if WINDOWS then
		return nil, NO_WINDOWS
	elseif remote then
		return "remote"
	elseif not env.current then
		return "server"
	elseif env.mac then
		return "app" -- 다른 호스트를 보는 중에 이 머신의 서버를 부르는 Lua API 가 없다 (Rex 1.0.1)
	end
	return nil, "Rex cannot reach this computer's sessions while showing " .. env.current
end

-- 대상의 세션을 화면에 보이는 법.
--   select    session.select. 이 액션을 돌린 서버의 세션만 찾는다: 다른 호스트를 보는 중에 그 호스트의 세션을 골라도
--             "was not found on this server" 로 실패한다 (Rex 1.0.1, 2026-12-19 실측)
--   app       앱의 AppleScript. 맥 전용 우회법이고 Rex 문서에는 없다. session.select 가 호스트를 받게 되면 걷어낸다.
--             실행 머신의 앱을 움직이므로 화면이 그 앱일 때만 쓴다 (아니면 엉뚱한 화면이 바뀐다)
--   switcher  Rex 의 세션 목록을 열어 직접 고르게 한다
--   none      부른 앱이 없다 (rex do). 세션 ID 만 돌려준다
local function show_method(env, remote)
	if not env.client then
		return "none"
	elseif not remote and not env.current then
		return "select"
	elseif env.app_here and env.mac then
		return "app"
	end
	return "switcher"
end

-- 다른 호스트의 repository_host 를 부른다. 결과 표, 또는 nil 과 사람이 읽을 이유
local function ask_host(label, args)
	local r, e = rex.server(label).call("client.action", { action = "repository_host", args = args })
	if not r then
		e = tostring(e)
		if e:find("defines no action", 1, true) or e:find("unknown op", 1, true) then
			e = "update the dotfiles on " .. label .. " first"
		end
		return nil, e
	end
	if type(r.result) ~= "table" then
		return nil, "unexpected answer from " .. label
	end
	return r.result
end

-- Worktree → Tab: 지금 블록이 있는 저장소의 브랜치를 고르면 그 워크트리를 지금 세션의 탭으로 연다.
-- 목록은 지금 세션에 탭이 열린 워크트리 먼저, 나머지는 `wtr ls -a` 의 순서: 워크트리(메인 먼저, 최근 커밋 순) →
-- 워크트리 없는 로컬 브랜치 → 원격에만 있는 브랜치. 열린 것끼리도 그 순서다.
-- 목록에 없는 이름을 치면(allow_other) 한 번 묻고 새 브랜치를 만든다. 워크트리를 확보하는 일은 모두 `wtr add` 가 한다:
-- 있으면 그 경로, 로컬 브랜치면 그대로, 원격에만 있으면 추적 브랜치, 처음 보는 이름이면 베이스에서 새로.
-- 이미 열려 있으면 새로 열지 않고 그리로 간다: 지금 세션에서 패널의 foreground cwd 가 그 워크트리 안인 탭.
-- wtr 은 보고 있는 세션의 호스트에서 돌린다. 패널 조회·탭 만들기·패널 닫기(rex.call, rex.session)는 원래 그 서버로 간다.
-- 피커 없이도 부를 수 있다: rex do worktree_tab branch=<브랜치> [dir=<저장소 안 경로>]

-- 이 머신에서 wtr 을 돌린다. detach 면 기다리지 않는다.
local function wtr_here(dir, args, timeout, detach)
	local argv = { "wtr", "-C", dir }
	for _, a in ipairs(args) do
		argv[#argv + 1] = a
	end
	if detach then
		rex.exec.start(login_command(argv), { detach = true, stdout = false, stderr = false })
		return { ok = true, stdout = "", stderr = "" }
	end
	return rex.exec(login_command(argv), { timeout = timeout or 30 })
end

-- 보고 있는 세션의 호스트에서 wtr 을 돌리는 함수. rex.exec 과 같은 모양의 결과를 준다.
-- 다른 호스트는 10초 안에 답해야 한다. 넘으면 그쪽에서는 계속 돌고 있을 수 있다.
local function wtr_runner(env)
	if not env.current then
		return wtr_here
	end
	return function(dir, args, timeout, detach)
		local r, e = ask_host(env.current, { op = "wtr", path = dir, argv = args, timeout = timeout, detach = detach })
		if not r and (e:find("timed out", 1, true) or e:find("timeout", 1, true) or e:find("deadline", 1, true)) then
			e = "no answer in time · it may still be running on " .. env.current
		end
		return r, e
	end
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

-- dir 이 root 와 같거나 그 아래인지
local function under(dir, root)
	return dir == root or dir:sub(1, #root + 1) == root .. "/"
end

-- "-" 는 빈 칸
local function field(f, i)
	return f[i] ~= "-" and f[i] or nil
end

-- `wtr ls --porcelain` 의 행들. 칸: kind path branch head flags managed commit_time dirty state upstream ...
-- which: "-a" (워크트리 없는 브랜치까지) 또는 "--status" (dirty·state 를 채운다. 느리다: 워크트리 28개에 1.2초)
local function list_worktrees(wtr, dir, which)
	local r, err = wtr(dir, { "ls", which, "--porcelain" })
	if not r then
		return nil, err
	end
	if not r.ok then
		return nil, (r.stderr ~= "" and r.stderr or "wtr ls failed")
	end
	local rows = {}
	for line in r.stdout:gmatch("[^\n]+") do
		local f = split_tabs(line)
		rows[#rows + 1] = {
			kind = f[1],
			path = field(f, 2),
			branch = field(f, 3),
			flags = field(f, 5) or "",
			dirty = field(f, 8),
			state = field(f, 9),
		}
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

-- 세션의 패널들과 각각이 있는 워크트리 (foreground cwd 로 본다. 워크트리 밖이면 path 가 nil)
local function owned_blocks(view, rows)
	local out = {}
	for _, w in ipairs(view.windows or {}) do
		for _, l in ipairs(w.layers or {}) do
			for _, b in ipairs(l.blocks or {}) do
				local p = rex.call(
					"block.method",
					{ session_id = view.session_id, block_id = b.block_id, method = "process" }
				)
				local cwd = p and p.foreground and p.foreground.cwd
				out[#out + 1] = {
					block_id = b.block_id,
					window_id = w.window_id,
					path = cwd and owner_of(cwd, rows),
				}
			end
		end
	end
	return out
end

-- 지금 세션에서 워크트리별로 그것을 연 탭 (패널 하나라도 그 안에 있으면)
local function open_tabs(view, rows)
	local tabs = {}
	for _, b in ipairs(owned_blocks(view, rows)) do
		if b.path and not tabs[b.path] then
			tabs[b.path] = b.window_id
		end
	end
	return tabs
end

-- 실패를 사람에게 보인다: 항목 하나짜리 팔레트 (Rex 에는 알림 창이 없다)
local function notify(title, text)
	rex.log("warn", title .. ": " .. text)
	rex.ui.pick({ title = title, items = { { id = "ok", title = text:gsub("%s+$", "") } } })
end

-- 고를 대상이 아니라 동작인 행. 피커에는 구분선도 묶음도 없어(Rex 1.0.1) 이름 앞의 ">" 와 아이콘으로 가른다.
local function action_row(id, title, subtitle)
	return { id = id, title = "> " .. title, subtitle = subtitle, icon = "gear" }
end

local function shell_layout(path)
	return rex.layout.block({ flavor = SHELL_FLAVOR, options = { cwd = path } })
end

-- 워크트리가 아직 없는 브랜치의 탭: 탭을 먼저 열고, 그 안에서 `wtr add` 로 만든 뒤 그 자리에서 셸이 된다.
-- 만들기를 기다렸다가 탭을 열면 그동안 아무 반응이 없고, 늦게 화면을 옮기거나 옮기지 못한다. 여기서는 오래 걸려도
-- (wtr.setup) 시간 제한에 걸리지 않고, 막힌 이유도 탭에 남는다.
-- 실패하거나 ctrl+c 로 멈추면 저장소에서 셸이 된다. 블록은 세션의 호스트에서 돌므로 셸도 그쪽 $SHELL 을 쓴다.
local CREATE_SH = [[
trap : INT
printf 'Creating worktree %s…\n' "$1"
path=$("${SHELL:-/bin/sh}" -lc 'exec wtr add -q "$1"' sh "$1") && [ -n "$path" ] && cd "$path" ||
	printf 'Could not finish worktree %s. This shell is in the repository.\n' "$1"
exec "${SHELL:-/bin/sh}" -l
]]

local function create_layout(repo, branch)
	return rex.layout.block({
		flavor = SHELL_FLAVOR,
		options = {
			cwd = repo,
			shell = "none", -- 마지막에 login 셸이 되므로 시작 파일을 두 번 읽지 않게
			command = { "/bin/sh", "-c", CREATE_SH, "sh", branch },
		},
	})
end

-- Remove worktrees…: 지울 워크트리를 여러 개 골라 브랜치와 함께 지우고, 지금 세션에서 그 안에 있던 패널을 닫는다.
-- rex.ui.pick 은 어떤 키로 골랐는지 알려 주지 않아(Rex 1.0.1) tmux 의 ctrl-x 대신 W 목록의 행으로 들어온다.
-- 무엇을 지워도 되는지는 모두 `wtr rm` 이 정한다: dirty·잠긴 것은 막고, 머지 안 된 브랜치는 남기고, 지우는 브랜치는
-- 먼저 보관한다. 강제로 지우는 길은 여기 없다 (터미널에서 wtr rm -f).
-- 탭이 아니라 패널 단위로 닫는다: 한 탭에 다른 워크트리의 패널이 같이 있을 수 있다. 다른 세션의 패널은 건드리지 않는다.

local function plural(n, word)
	return n .. " " .. word .. (n == 1 and "" or "s")
end

-- 저장소 이름. 다른 호스트면 어디인지도
local function repo_title(env, repo)
	return basename(repo) .. (env.current and " · " .. env.current or "")
end

local function remove_target(w)
	return w.branch or w.path -- detached 워크트리는 경로로
end

-- `wtr rm --porcelain` 을 돌린다. 막힌 것이 있으면 1 로 끝나므로 종료 코드가 아니라 나온 행으로 본다.
local function run_rm(wtr, repo, flag, targets)
	local argv = { "rm", flag, "--porcelain", "--" }
	for _, t in ipairs(targets) do
		argv[#argv + 1] = t
	end
	local r, err = wtr(repo, argv, 300)
	local results = {}
	for line in ((r and r.stdout) or ""):gmatch("[^\n]+") do
		local f = split_tabs(line)
		results[#results + 1] = {
			target = f[1],
			result = f[2],
			branch = field(f, 3),
			path = field(f, 4),
			unmerged = field(f, 7),
			branch_kept = field(f, 8),
			detail = field(f, 9),
		}
	end
	if #results < #targets then
		local why = not r and tostring(err) or r.timed_out and "timed out" or r.stderr
		return results, why ~= "" and why or "wtr rm failed"
	end
	return results
end

-- 워크트리 → 그 안에 있는 패널들
local function blocks_in(blocks, path)
	local out = {}
	for _, b in ipairs(blocks) do
		if b.path == path then
			out[#out + 1] = b
		end
	end
	return out
end

-- 확인 목록. 안전한 행이 맨 위, 그 아래에 대상마다 어떻게 될지. 지우기로 했으면 true.
local function confirm_remove(plan, blocks)
	local info, removable, panes = {}, 0, 0
	for i, p in ipairs(plan) do
		local what
		if p.result == "blocked" then
			what = "will not be removed · " .. (p.detail or "blocked")
		else
			removable = removable + 1
			if p.branch_kept then
				what = "worktree only · keeps the branch (" .. (p.unmerged and "+" .. p.unmerged or "not merged") .. ")"
			else
				what = p.branch and "worktree and branch" or "worktree"
			end
			if p.result == "pruned" then
				what = what .. " · directory is already gone"
			end
			local n = p.path and #blocks_in(blocks, p.path) or 0
			if n > 0 then
				panes = panes + n
				what = what .. " · closes " .. plural(n, "pane")
			end
		end
		info[#info + 1] = {
			id = "info:" .. i,
			title = tilde(p.target),
			subtitle = what,
			icon = p.result == "blocked" and "tag" or "folder",
		}
	end
	local items = { { id = "keep", title = "Keep", subtitle = "back to the list" } }
	if removable > 0 then
		items[2] = {
			id = "remove",
			title = "Remove " .. plural(removable, "worktree"),
			subtitle = panes > 0 and "also ends the programs in " .. plural(panes, "pane") or nil,
		}
	end
	for _, item in ipairs(info) do
		items[#items + 1] = item
	end
	while true do
		local act = rex.ui.pick({
			title = removable > 0 and "Remove " .. plural(removable, "worktree") .. "?" or "Nothing can be removed",
			items = items,
		})
		if act == "remove" then
			return true
		elseif not act or act == "keep" then
			return false
		end
		-- 설명 행을 골랐다: 다시 묻는다
	end
end

-- 보고 있는 세션에서 그 탭을 화면에 올린다. 서버의 활성 탭과 별개로 화면의 탭은 앱이 정한다.
-- 다른 호스트의 세션은 session.select 가 찾지 못한다(show_method). 대신 이미 보고 있는 세션이므로 번호로 간다:
-- 앱의 종류를 가리지 않고 AppleScript 도 필요 없다.
-- fresh: 방금 만든 탭. 앱이 아직 모르는 번호로 가라고 하면 조용히 무시된다 (2026-12-19 Mac mini 세션에서 실측: 탭은
-- 생기고 화면은 그대로). 앱과 서버가 한 컴퓨터에 있을 때의 session.select 도 열려 있던 탭으로는 가고 새 탭으로는
-- 가지 않아 (2026-12-30) 같은 까닭으로 본다. 앱이 탭을 받았는지 물어볼 길이 없어 잠깐 기다린다 (Rex 1.0.1).
local NEW_TAB_DELAY = "0.8" -- 0.4 로는 가끔 이동하지 않았다

local function show_tab(env, window_id, fresh)
	if not env.client then
		return
	end
	if fresh then
		rex.exec({ "/bin/sleep", NEW_TAB_DELAY }, { timeout = 2 })
	end
	local view = assert(rex.session.view({}))
	if not env.current then
		rex.client.queue("session.select", { session_id = view.session_id, window_id = window_id })
		return
	end
	for i, w in ipairs(view.windows or {}) do
		if w.window_id == window_id then
			rex.client.queue("client.tab.goto", { index = i })
		end
	end
end

-- 패널을 닫는다. 세션의 패널이 모두 닫힐 참이면 메인 체크아웃 탭을 먼저 열어 세션이 남게 한다.
local function close_blocks(env, view, blocks, closing, repo)
	if #closing == 0 then
		return
	end
	local kept
	if #closing == #blocks then
		kept = assert(rex.session.new_window({ window_label = basename(repo), layout = shell_layout(repo) })).window_id
	end
	for _, b in ipairs(closing) do
		local ok, err = rex.call("block.close", { session_id = view.session_id, block_id = b.block_id })
		if not ok then
			rex.log("warn", "block.close: " .. tostring(err)) -- 그사이 스스로 끝났다
		end
	end
	if kept then
		show_tab(env, kept, true) -- 탭 번호가 바뀌므로 닫은 뒤에
	end
end

-- 지웠으면 결과, 그냥 물러났으면 "back"
local function remove_worktrees(env, dir)
	local wtr = wtr_runner(env)
	local all, err = list_worktrees(wtr, dir, "--status")
	if not all then
		return notify("Remove worktrees", err)
	end
	if #all == 0 then
		return notify("Remove worktrees", tilde(dir) .. " is not in a git repository")
	end
	local repo = all[1].path

	-- 메인 체크아웃과 베이스 브랜치는 지울 수 없으니 뺀다. 상태가 없는 브랜치가 있을 때만 베이스인지 물어본다.
	local base
	local rows = {}
	for _, w in ipairs(all) do
		if w.kind == "linked" then
			if w.branch and not w.state and not base then
				local r = wtr(repo, { "info", "--porcelain" })
				base = r and ("\n" .. r.stdout):match("\nbase\t([^\n]*)") or ""
			end
			if not w.branch or w.branch ~= base then
				rows[#rows + 1] = w
			end
		end
	end
	if #rows == 0 then
		return notify("Remove worktrees", "no worktrees to remove in " .. basename(repo))
	end

	local ticked = {}
	while true do
		local view = assert(rex.session.view({}))
		local blocks = owned_blocks(view, all)
		local items = {}
		for _, w in ipairs(rows) do
			local marks = {}
			if w.flags:find("locked", 1, true) then
				marks[#marks + 1] = "locked"
			end
			if w.flags:find("missing", 1, true) then
				marks[#marks + 1] = "missing"
			end
			if w.dirty and w.dirty ~= "0" then
				marks[#marks + 1] = "dirty"
			end
			if w.state then
				marks[#marks + 1] = w.state:match("^[^:]+") -- merged:rebase → merged
			end
			if #blocks_in(blocks, w.path) > 0 then
				marks[#marks + 1] = "open"
			end
			local id = remove_target(w)
			items[#items + 1] = {
				id = id,
				title = w.branch or ("(detached) " .. basename(w.path)),
				subtitle = tilde(w.path),
				icon = "folder",
				detail = #marks > 0 and table.concat(marks, " · ") or nil,
				selected = ticked[id],
			}
		end
		local picked = rex.ui.pick({
			title = "Remove worktrees · " .. repo_title(env, repo),
			placeholder = "tick worktrees to remove",
			confirm = "Remove…",
			multiple = true,
			items = items,
		})
		if not picked or #picked == 0 then
			return "back"
		end
		ticked = {}
		for _, id in ipairs(picked) do
			ticked[id] = true
		end

		local plan, plan_err = run_rm(wtr, repo, "--dry-run", picked)
		if plan_err then
			return notify("wtr rm", plan_err)
		end
		if confirm_remove(plan, blocks) then
			-- 막힌 것은 빼고 부른다: 확인 화면에서 지우지 않는다고 한 것이 그사이 풀려도 지우지 않게
			local targets = {}
			for _, p in ipairs(plan) do
				if p.result ~= "blocked" then
					targets[#targets + 1] = p.target
				end
			end
			-- 확인하는 동안 바뀌었을 수 있어 패널을 다시 본다. 지운 뒤에는 cwd 로 알아볼 수 없으니 지우기 전에.
			view = assert(rex.session.view({}))
			blocks = owned_blocks(view, all)
			-- --defer 는 휴지통으로 옮기기만 해 바로 끝난다. 실제 삭제는 뒤에서 wtr gc 가 한다.
			local results, rm_err = run_rm(wtr, repo, "--defer", targets)
			wtr(repo, { "gc" }, nil, true)

			local closing, problems = {}, {}
			for _, r in ipairs(results) do
				if r.result == "blocked" or r.branch_kept == "failed" then
					problems[#problems + 1] = r.target .. ": " .. (r.detail or r.result)
				end
				if r.result ~= "blocked" and r.path then
					for _, b in ipairs(blocks_in(blocks, r.path)) do
						closing[#closing + 1] = b
					end
				end
			end
			problems[#problems + 1] = rm_err
			close_blocks(env, view, blocks, closing, repo)
			if #problems > 0 then
				notify("Remove worktrees", table.concat(problems, " · "))
			end
			return { removed = #results, closed = #closing, problems = problems }
		end
	end
end

-- 브랜치 이름에는 ":" 가 들어갈 수 없어 겹치지 않는다
local REMOVE_ROW = "rex:remove"

-- 목록에 없는 이름을 쳤을 때: 오타로 브랜치와 워크트리가 생기지 않게 묻는다. Esc 면 목록으로 돌아간다.
-- (목록에서 친 글자를 쓰는 행의 문구는 고정 글자라 이름을 넣을 수 없어 여기서 보여 준다.)
local function confirm_create(branch)
	return rex.ui.pick({
		title = "No branch named '" .. branch .. "'",
		items = {
			{
				id = "create",
				title = 'Create branch "' .. branch .. '"',
				subtitle = "with its own worktree, in a new tab",
				icon = "branch",
			},
			{ id = "back", title = "Back to the list" },
		},
	}) == "create"
end

local go_to_repository -- 아래에서 정한다

local function pick_worktree(ctx, args)
	if WINDOWS then
		return notify("Go to Worktree", NO_WINDOWS)
	end
	local env = resolve_env(ctx)
	local wtr = wtr_runner(env)
	local dir = args.dir or current_dir(ctx)
	local rows, err = list_worktrees(wtr, dir, "-a")
	if not rows then
		return notify("Go to Worktree", err)
	end
	if #rows == 0 then
		if args.branch then
			return notify("Go to Worktree", tilde(dir) .. " is not in a git repository")
		end
		-- 막다른 안내 대신 저장소를 고르러 갈 수 있게
		local next_step = rex.ui.pick({
			title = tilde(dir) .. " is not in a git repository",
			items = {
				{ id = "repository", title = "Go to Repository…", subtitle = "choose one to work in", icon = "folder" },
			},
		})
		return next_step and go_to_repository(ctx, {}) or { cancelled = "not a repository" }
	end
	local repo = rows[1].path -- 첫 행은 메인 체크아웃

	local view = assert(rex.session.view({}))
	local tabs = open_tabs(view, rows)

	local branch = args.branch
	local typed -- 만들지 않기로 한 이름: 목록으로 돌아올 때 입력칸에 되살린다
	while not branch do
		local items, seen = {}, {}
		local rest = {} -- 탭이 없는 것. 열린 것 뒤에 붙인다
		local linked = false
		for _, w in ipairs(rows) do
			linked = linked or w.kind == "linked"
			local id = w.branch or w.path -- detached 워크트리는 경로로
			if not seen[id] then
				seen[id] = true
				local opened = w.path and tabs[w.path]
				local group = opened and items or rest
				group[#group + 1] = {
					id = id,
					title = w.branch or ("(detached) " .. basename(w.path)),
					subtitle = w.path and tilde(w.path) or (w.kind == "remote" and "remote only" or "no worktree"),
					icon = w.path and "folder" or (w.kind == "remote" and "globe" or "branch"),
					detail = opened and "open" or nil,
				}
			end
		end
		for _, item in ipairs(rest) do
			items[#items + 1] = item
		end
		if linked then
			items[#items + 1] =
				action_row(REMOVE_ROW, "Remove worktrees…", "choose worktrees to delete with their branches")
		end
		local picked, reason = rex.ui.pick({
			title = "Go to Worktree · " .. repo_title(env, repo),
			placeholder = "branch (type a new name to create it)",
			value = typed,
			items = items,
			allow_other = true,
		})
		if not picked then
			return { cancelled = reason }
		end
		if picked == REMOVE_ROW then
			local done = remove_worktrees(env, repo)
			if done ~= "back" then
				return done
			end
			typed = nil
		elseif type(picked) == "string" then
			branch = picked
		else
			typed = picked.text:gsub("^%s+", ""):gsub("%s+$", "")
			if seen[typed] then
				branch = typed
			elseif typed ~= "" and confirm_create(typed) then
				branch = typed
			end
		end
	end

	-- 워크트리가 이미 있는 행(메인 체크아웃·detached 포함)은 그 경로, 아니면 새 탭이 wtr add 로 만든다.
	-- 메인 체크아웃의 브랜치는 wtr add 가 거절하므로 먼저 목록에서 찾는다.
	local path
	for _, w in ipairs(rows) do
		if w.path and (w.branch == branch or w.path == branch) then
			path = w.path
			break
		end
	end
	local name = branch:sub(1, 1) == "/" and basename(branch) or branch

	local opened = path and tabs[path]
	local wid = opened
	if opened then
		assert(rex.session.focus_window({ window_id = wid }))
	else
		local layout = path and shell_layout(path) or create_layout(repo, branch)
		wid = assert(rex.session.new_window({ window_label = name, layout = layout })).window_id
	end
	show_tab(env, wid, not opened)
	return { window_id = wid, path = path } -- 만드는 중이면 path 는 없다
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
		if not ctx.server then -- 다른 호스트의 세션에서는 nvim 이 그쪽 파일을 연다
			items[#items + 1] = { id = "edit", title = "Edit file…", subtitle = tilde(SETTINGS_FILE), icon = "document" }
		end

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

-- 앱의 AppleScript 를 돌려 출력을 받는다. 앱은 모든 호스트의 세션을 안다 (Remote Control 설정과 무관).
-- rex CLI 는 Rex 터미널 밖에서는 PATH 에 없어 쓰지 않는다.
-- 여기서 세션 id 는 "<호스트 id>/session:…" 이다.
local function app_script(script, ...)
	local r, e = rex.exec({ "/usr/bin/osascript", "-", ... }, { stdin = script, timeout = 10 })
	if not r then
		return nil, e
	elseif r.timed_out then
		return nil, "Rex did not answer"
	elseif not r.ok then
		return nil, r.stderr
	end
	return r.stdout
end

local LOCAL_SESSIONS_SCRIPT = [[
tell application id "com.superlogical.rex"
	set out to ""
	repeat with s in (every session whose remote is false)
		set out to out & (id of s) & tab & (name of s) & linefeed
	end repeat
	return out
end tell
]]

local NEW_SESSION_SCRIPT = [[
on run argv
	tell application id "com.superlogical.rex"
		return id of (new session named (item 1 of argv) at (item 2 of argv))
	end tell
end run
]]

-- 방금 만든 세션은 앱이 아직 모를 수 있어 잠깐 기다린다
local SHOW_SCRIPT = [[
on run argv
	set wanted to "/" & (item 1 of argv)
	repeat 30 times
		tell application id "com.superlogical.rex"
			set found to (every session whose id ends with wanted)
			if found is not {} then
				show (item 1 of found)
				return
			end if
		end tell
		delay 0.1
	end repeat
	error "Rex does not list the session yet"
end run
]]

-- 이 맥의 세션들: 이름 → ID (sessions_by_label 과 같은 모양)
local function app_sessions()
	local by_label = {}
	for line in (app_script(LOCAL_SESSIONS_SCRIPT) or ""):gmatch("[^\n]+") do
		local sid, label = line:match("(session:[^\t]+)\t(.*)$")
		if sid then
			by_label[label] = by_label[label] or sid
		end
	end
	return by_label
end

local refreshing -- 마지막으로 뒤에서 돌린 탐색

-- 저장소 목록과 열린 세션. rescan 이면 캐시를 건너뛰고 기다리며 탐색한다.
local function list_here(sessions, rescan)
	local settings, broken = load_settings()
	if refreshing then
		pcall(refreshing.kill, refreshing) -- 옛 설정·옛 결과로 새 캐시를 덮어쓰지 않게. 이미 끝났을 수 있다
		refreshing = nil
	end
	local repos, at, err
	if not rescan then
		repos, at = cached_repos(settings)
	end
	if repos then
		refreshing = refresh_cache(settings)
	else
		repos, at, err = scan_repos(settings)
	end
	return {
		repos = repos,
		at = at,
		err = err,
		home = HOME,
		roots = settings.roots,
		broken = broken and true or nil,
		sessions = sessions,
	}
end

-- 디렉토리의 실제 경로와 하위 디렉토리 이름들 (링크 포함, 숨김은 뒤에). 디렉토리가 아니면 path 가 없다.
local DIRS_SH = [[
cd "$1" 2>/dev/null || exit 0
pwd -P
for d in */ .[!.]*/; do
	[ -d "$d" ] && printf '%s\n' "${d%/}"
done
exit 0
]]

local function dirs_here(path)
	local r, e = rex.exec({ "/bin/sh", "-c", DIRS_SH, "sh", expand(path) }, { timeout = 5 })
	if not r or not r.ok then
		return nil, e or "could not read " .. path
	end
	local out = { dirs = {} }
	for line in r.stdout:gmatch("[^\n]+") do
		if not out.path then
			out.path = line
		else
			out.dirs[#out.dirs + 1] = line
		end
	end
	return out
end

local function open_here(call, path, label)
	local sid = sessions_by_label(call)[label]
	if sid then
		return { session_id = sid }
	end
	local r, e = call("session.create", {
		label = label,
		initial_windows = { { window_label = label, layout = shell_layout(path) } },
	})
	return r and { session_id = r.session_id }, e
end

local function local_host(env)
	local host = { name = env.name, dirs = dirs_here }
	local method, reason = create_method(env, false)
	function host.check()
		return method ~= nil, reason
	end
	if method == "app" then
		function host.list(rescan)
			return list_here(app_sessions(), rescan)
		end
		function host.open(path, label)
			local sid = app_sessions()[label]
			if sid then
				return { session_id = sid }
			end
			local out, e = app_script(NEW_SESSION_SCRIPT, label, path)
			sid = out and out:match("session:%S+")
			return sid and { session_id = sid }, e or "unexpected answer from Rex"
		end
	else
		function host.list(rescan)
			return list_here(sessions_by_label(rex.call), rescan)
		end
		function host.open(path, label)
			return open_here(rex.call, path, label)
		end
	end
	return host
end

local function remote_host(label)
	local function ask(args)
		return ask_host(label, args)
	end
	return {
		name = label,
		remote = true,
		check = function()
			local info, e = ask({ op = "info" })
			if not info then
				return false, e
			elseif info.protocol ~= PROTOCOL then
				return false, "the dotfiles on " .. label .. " and here are different versions"
			end
			return not info.unsupported, info.unsupported
		end,
		list = function(rescan)
			return ask({ op = "list", rescan = rescan or false })
		end,
		dirs = function(path)
			return ask({ op = "dirs", path = path })
		end,
		open = function(path, session_label)
			return ask({ op = "open", path = path, label = session_label })
		end,
	}
end

-- 지금 연결된 다른 호스트들 (끊어 둔 호스트는 Rex 가 빼고 준다)
local function other_hosts(env)
	local out, seen = {}, {}
	local labels = rex.servers()
	labels[#labels + 1] = env.current
	for _, label in ipairs(labels) do
		if not seen[label] then
			seen[label] = true
			out[#out + 1] = label
		end
	end
	return out
end

-- 화면을 그 세션으로 옮긴다
local function show_session(env, host, session_id)
	local method = show_method(env, host.remote)
	if method == "select" then
		rex.client.queue("session.select", { session_id = session_id })
	elseif method == "app" then
		local ok, e = app_script(SHOW_SCRIPT, session_id)
		if not ok then
			notify("Could not show the session", tostring(e) .. " · choose it from the session list")
			method = "switcher"
		end
	end
	if method == "switcher" then
		rex.client.queue("session.switch")
	end
	return method
end

-- 직전 pane·탭·세션으로 간다. 다시 부르면 돌아온다 (tmux 의 last-pane·last-window·switch-client -l).
-- client.navigate.back 은 부를수록 더 과거로 가서 두 곳을 오갈 수 없다. focus_history.reverse 는 cursor 를
-- 넘기지 않으면 늘 지금 포커스에서 시작하고, 그 이동도 기록에 남아서 다음 호출이 제자리로 돌아온다.
-- 직전 기록이 없으면 순서상 다음 것으로 간다 (끝이면 처음으로). tmux 는 pane 이 둘일 때만 이렇게 하고
-- 나머지는 "no last window" 로 끝난다. 다른 것이 아예 없으면 아무 일도 안 한다.
-- reverse 는 서버의 포커스만 옮긴다. 화면의 탭은 앱이 따로 정하므로(show_tab) 옮긴 뒤 화면도 그리로 보낸다.
local function focus_last(ctx, scope)
	local env = resolve_env(ctx)
	local view = assert(rex.session.view({}))
	local sid, win = view.session_id, locate(view, ctx.block_id)
	local wid = win.window_id
	-- CLI 나 에이전트가 서버의 탭만 옮겨 두었으면 화면과 어긋나 있다. 보고 있는 자리에서 시작한다.
	if ctx.block_id and wid ~= view.active_window_id then
		assert(rex.session.focus_block({ block_id = ctx.block_id }))
	end
	local where = ({
		pane = { session_id = sid, window_id = wid },
		tab = { session_id = sid, not_window_id = wid },
		session = { not_session_id = sid },
	})[scope]
	if not where then
		error("unknown scope " .. tostring(scope), 0)
	end
	-- 드물게 지금 pane 을 그대로 돌려준다 (2026-12-22 실측: 같은 사용자의 다른 연결이 동시에 포커스를
	-- 옮길 때 봤다). 그때는 cursor 로 더 거슬러 간다.
	local here = ctx.block_id or win.focused_block_id
	local r
	repeat
		r = assert(rex.call("focus_history.reverse", where))
		where.cursor = r.cursor
	until not r.reversed or r.block_id ~= here

	if scope == "pane" then
		return r.reversed and r or assert(rex.session.focus_next_pane({ wrap = true }))
	elseif scope == "tab" then
		if not r.reversed then
			assert(rex.session.focus_next_window({ wrap = true }))
		end
		show_tab(env, r.window_id or assert(rex.session.view({})).active_window_id)
		return r
	end
	local target = r.session_id
	if not target then
		local list = assert(rex.call("session.list")).sessions
		for i, s in ipairs(list) do
			if s.session_id == sid and #list > 1 then
				target = list[i % #list + 1].session_id
			end
		end
	end
	if target then
		show_session(env, { remote = env.current ~= nil }, target)
	end
	return r
end

-- 대상 바꾸기. 지금 대상이 맨 위. 쓸 수 없는 호스트도 이유와 함께 보인다. Esc 면 그대로.
local function pick_host(env, current)
	local hosts, why, items = {}, {}, {}
	local function add(host)
		if hosts[host.name] then
			return
		end
		hosts[host.name] = host
		local ok, reason = host.check()
		why[host.name] = not ok and (reason or "not available") or nil
		items[#items + 1] = {
			id = host.name,
			title = host.name,
			subtitle = why[host.name]
				or (show_method(env, host.remote) == "switcher" and "opens the session list to finish" or nil),
			icon = host.remote and "server" or "terminal",
			detail = host.name == current.name and "current" or (not ok and "unavailable" or nil),
		}
	end
	add(current)
	add(local_host(env))
	for _, label in ipairs(other_hosts(env)) do
		add(remote_host(label))
	end
	while true do
		local picked = rex.ui.pick({ title = "Go to Repository on…", placeholder = "host", items = items })
		if not picked or picked == current.name then
			return current
		elseif not why[picked] then
			return hosts[picked]
		end
		notify(picked, why[picked])
	end
end

local function trim(text)
	return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function host_tilde(path, home)
	if home and under(path, home) then
		return "~" .. path:sub(#home + 1)
	end
	return path
end

-- 목록의 id 는 절대 경로라 이 행들과 겹치지 않는다
local DIRECTORY_ROW = "rex:directory"
local HOST_ROW = "rex:host"
local RESCAN_ROW = "rex:rescan"
local SETTINGS_ROW = "rex:settings"
local OPEN_ROW = "rex:open"
local UP_ROW = "rex:up"
local MAX_DIRS = 1900 -- rex.ui.pick 은 2000 개까지

-- 디렉토리를 한 단계씩 들어가 고른다. Rex 의 Go to Directory 는 탭으로 열고 고른 값을 돌려주지 않으며, rex.ui.pick 은
-- 떠 있는 동안 목록을 바꿀 수 없다 (Rex 1.0.1). 그래서 치는 대로가 아니라 enter 마다 목록이 바뀐다.
-- 경로를 쳐도 된다: 있으면 그리로 들어가고, 마지막 이름이 덜 쳐졌으면 그 앞까지 들어가 나머지로 거른다.
-- 고른 절대 경로. Esc 면 nil (저장소 목록으로 돌아간다).
local function pick_directory(host, home)
	local dir, typed = "~", nil
	while true do
		local here, e = host.dirs(dir)
		if not here or not here.path then
			notify("Go to Directory", e or (dir .. " is not a directory"))
			return nil
		end
		dir = here.path
		local items = {
			action_row(OPEN_ROW, "Open here", host_tilde(dir, home)),
		}
		if dir ~= "/" then
			items[#items + 1] = { id = UP_ROW, title = "..", icon = "folder" }
		end
		for i, name in ipairs(here.dirs) do
			if i > MAX_DIRS then
				break
			end
			items[#items + 1] = { id = name, title = name, icon = "folder" }
		end
		local picked = rex.ui.pick({
			title = "Go to Directory · " .. host.name .. " · " .. host_tilde(dir, home),
			placeholder = "folder to enter, or a path",
			confirm = "Go to this path",
			value = typed,
			items = items,
			allow_other = true,
		})
		typed = nil
		local base = dir == "/" and "/" or dir .. "/"
		if not picked then
			return nil
		elseif picked == OPEN_ROW then
			return dir
		elseif picked == UP_ROW then
			dir = dir:match("^(.+)/[^/]+$") or "/"
		elseif type(picked) == "string" then
			dir = base .. picked
		else
			local text = trim(picked.text)
			if text ~= "" then
				local target = text:match("^[/~]") and text or base .. text
				local found = host.dirs(target)
				if found and found.path then
					dir = found.path
				else
					local parent, rest = target:match("^(.*/)([^/]*)$")
					found = parent and host.dirs(parent)
					if found and found.path then
						dir, typed = found.path, rest
					else
						notify("Go to Directory", text .. " is not a directory")
						typed = text
					end
				end
			end
		end
	end
end

-- 저장소가 아닌 디렉토리의 세션 이름. src·docs 처럼 흔한 이름이 이미 열려 있으면 같은 곳인지 알 수 없으므로 묻는다:
-- 그 세션으로 갈지, "부모/이름" 으로 새로 만들지. Esc 면 nil.
local function directory_label(path, sessions)
	local name = basename(path)
	local parent = path:match("([^/]+)/[^/]+$")
	local long = parent and parent .. "/" .. name
	if not sessions[name] or not long then
		return name
	end
	return (rex.ui.pick({
		title = "Session '" .. name .. "' is already open",
		items = {
			{ id = name, title = "Go to " .. name, subtitle = "the open session", icon = "terminal" },
			{
				id = long,
				title = (sessions[long] and "Go to " or "New session ") .. long,
				subtitle = path,
				icon = sessions[long] and "terminal" or "plus",
			},
		},
	}))
end

-- 다른 호스트의 S 에 답한다: 묻지 않고 이 머신의 일만 한다
local function repository_host(args)
	if args.op == "info" then
		return { protocol = PROTOCOL, unsupported = WINDOWS and NO_WINDOWS or nil }
	elseif args.op == "list" then
		return list_here(sessions_by_label(rex.call), args.rescan)
	elseif args.op == "dirs" then
		return dirs_here(args.path or "~")
	elseif args.op == "open" then
		local path = args.path and real_dir(args.path)
		if not path then
			error(tostring(args.path) .. " is not a directory", 0)
		end
		local opened, e = open_here(rex.call, path, args.label or basename(path))
		return opened or error(tostring(e), 0)
	elseif args.op == "wtr" then
		local r, e = wtr_here(args.path or HOME, args.argv or {}, args.timeout, args.detach)
		return r or error(tostring(e), 0)
	end
	error("unknown op " .. tostring(args.op), 0)
end

function go_to_repository(ctx, args)
	if WINDOWS then
		return notify("Go to Repository", NO_WINDOWS)
	end
	local env = resolve_env(ctx)
	local host = env.current and remote_host(env.current) or local_host(env)
	local function show(path, label)
		local opened, e = host.open(path, label)
		if not opened then
			return notify("Open " .. label .. " on " .. host.name, tostring(e))
		end
		local shown = show_session(env, host, opened.session_id)
		return { session_id = opened.session_id, path = path, host = host.name, shown = shown }
	end

	if args.path then
		local here, e = host.dirs(args.path)
		if not here or not here.path then
			return notify("Go to Repository", e or (args.path .. " is not a directory"))
		end
		return show(here.path, basename(here.path))
	end

	local rescan = false -- 캐시를 건너뛰고 탐색한다
	local typed -- 열지 못한 글자: 목록으로 돌아올 때 입력칸에 되살린다
	while true do
		local found, failed = host.list(rescan)
		rescan = false
		found = found or { err = failed }
		local repos, sessions = found.repos or {}, found.sessions or {}
		local is_repo = {}
		local items = {}
		for _, repo in ipairs(order_repos(host, repos, sessions)) do
			is_repo[repo] = true
			items[#items + 1] = {
				id = repo,
				title = basename(repo),
				subtitle = host_tilde(repo, found.home),
				icon = "folder",
				detail = sessions[basename(repo)] and "open" or nil,
			}
		end
		items[#items + 1] = action_row(DIRECTORY_ROW, "Go to Directory…", "open any folder as a session")
		if #other_hosts(env) > 0 then
			items[#items + 1] = action_row(HOST_ROW, "Other host…", "now: " .. host.name)
		end
		items[#items + 1] = action_row(
			RESCAN_ROW,
			"Rescan…",
			found.err and ("error: " .. found.err) or ("search again now · last searched " .. ago(found.at))
		)
		-- 설정은 이 맥의 파일이고 편집기는 지금 세션에 뜬다. 둘 다 이 맥일 때만 보인다
		if not host.remote and not env.current then
			items[#items + 1] = action_row(
				SETTINGS_ROW,
				"Search settings…",
				(found.broken and "repositories.json is broken, using defaults · " or "")
					.. "roots: "
					.. table.concat(found.roots or {}, ", ")
			)
		end
		local picked, reason = rex.ui.pick({
			title = "Go to Repository · " .. host.name,
			placeholder = "repository, or an absolute path to open",
			confirm = "Open this path",
			value = typed,
			items = items,
			allow_other = true,
		})
		typed = nil
		local path
		if not picked then
			return { cancelled = reason }
		elseif picked == RESCAN_ROW then
			rescan = true
		elseif picked == HOST_ROW then
			host = pick_host(env, host)
		elseif picked == SETTINGS_ROW then
			if repository_settings(ctx) == "edit" then
				return { edit = SETTINGS_FILE }
			end
		elseif picked == DIRECTORY_ROW then
			path = pick_directory(host, found.home)
		else
			-- 열 수 없으면 알리고, 안내를 닫으면(enter·Esc 모두) 친 글자 그대로 목록으로 돌아간다
			local text = type(picked) == "table" and trim(picked.text) or picked
			if not text:match("^[/~]") then
				notify("Go to Repository", "no match for '" .. text .. "' · choose Rescan… if it is new, or type an absolute path (/… or ~/…)")
				typed = text
			else
				local here, e = host.dirs(text)
				path = here and here.path
				if is_repo[picked] and path then
					record_repo(host, picked)
					return show(picked, basename(picked))
				elseif path then
					-- 친 경로
				elseif here and is_repo[picked] then
					-- 캐시에는 있지만 그사이 지워졌거나 옮겨졌다
					notify("Go to Repository", host_tilde(picked, found.home) .. " no longer exists · searching again")
					rescan = true
				else
					notify("Go to Repository", e or (text .. " is not a directory (directories are not created)"))
					typed = type(picked) == "table" and text or nil
				end
			end
		end
		if path then
			local label = is_repo[path] and basename(path) or directory_label(path, sessions)
			if label then
				return show(path, label)
			end
		end
	end
end

return function(prefix)
	-- rex.ui.pick 은 action 의 run 안에서만 된다. 그래서 키 → action → pick.
	rex.action({
		name = "tools",
		title = "Tools",
		description = "도구 메뉴: btop·htop·portview·lazygit·nvim·명령 실행과 이 머신의 명령(tools.local)을 floating layer 로 띄운다",
		run = function(ctx)
			local items, by_id = {}, {}
			for _, t in ipairs(TOOLS) do
				by_id[t.id] = t
				if not t.needs or has_command(t.needs) then
					local hint = "y " .. t.key .. (t.subtitle and " · " .. t.subtitle or "")
					items[#items + 1] = { id = t.id, title = t.title, subtitle = hint, icon = "terminal" }
				end
			end
			local mine, problems = local_tools()
			for _, t in ipairs(mine) do
				by_id[t.id] = t
				local hint = (t.key and "y " .. t.key .. " · " or "") .. t.subtitle
				items[#items + 1] = { id = t.id, title = t.title, subtitle = hint, icon = "terminal" }
			end
			-- 다른 호스트의 세션을 보고 있으면 블록이 그 호스트에서 떠 거기 파일을 열게 된다. 그래서 고치는 행은 뺀다.
			-- 틀린 곳을 알리는 행은 고르면 파일을 연다
			for i, why in ipairs(problems) do
				local id = "problem#" .. i
				by_id[id] = not ctx.server and EDIT_TOOL or nil
				items[#items + 1] = { id = id, title = "⚠ tools.local " .. why, icon = "document" }
			end
			if not ctx.server then
				by_id[EDIT_TOOL.id] = EDIT_TOOL
				items[#items + 1] = { id = EDIT_TOOL.id, title = EDIT_TOOL.title, subtitle = "y ,", icon = "document" }
			end
			local id, reason = rex.ui.pick({ title = "Tools", placeholder = "tool", items = items })
			if not id then
				return { cancelled = reason }
			end
			if not by_id[id] then
				return -- 다른 호스트에서 고른 ⚠ 행
			end
			-- 앱은 피커를 닫으며 고른 지 약 0.2초 뒤에 포커스를 원래 블록으로 되돌린다 (Rex 1.0.1, 2026-12-20 실측).
			-- 바로 띄우면 새 레이어가 포커스를 빼앗기므로 그 뒤에 띄운다: 0.1초는 실패, 0.2초는 경계, 0.3초는 통했다.
			-- 띄운 뒤 다시 포커스하면 그 사이에 친 키가 원래 블록으로 간다. 설정의 action 에는 rex.sleep 이 없다.
			rex.exec({ "sleep", "0.3" }, { timeout = 2 })
			return open_tool(ctx, by_id[id])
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
			if t == EDIT_TOOL and ctx.server then
				return notify("Edit commands", "switch to a session on this Mac first: " .. LOCAL_FILE)
			end
			return open_tool(ctx, t)
		end,
	})

	rex.bind(prefix .. ">y>space", "tools")
	for _, t in ipairs(TOOLS) do
		rex.bind(prefix .. ">y>" .. t.key, "tool", { name = t.id })
	end
	rex.bind(prefix .. ">y>" .. EDIT_TOOL.key, "tool", { name = EDIT_TOOL.id })
	for _, t in ipairs((local_tools())) do
		if t.key then
			local key = t.key:match("%u") and "shift+" .. t.key:lower() or t.key
			rex.bind(prefix .. ">y>" .. key, "tool", { name = "local:" .. t.key })
		end
	end

	-- tmux 에서 prefix 바로 뒤에 둔 도구 키도 같게 (메뉴를 거치지 않는다)
	rex.bind(prefix .. ">e", "tool", { name = "nvim" })
	rex.bind(prefix .. ">b", "tool", { name = "btop" })
	rex.bind(prefix .. ">shift+g", "tool", { name = "lazygit" }) -- G

	rex.action({
		name = "new_float",
		title = "New Floating Shell",
		description = "오른쪽 위 사분면에 셸을 띄운다. dir: main(메인 워크트리 루트)·current(지금 블록의 디렉토리, 기본)",
		args = { dir = "string?" },
		run = function(ctx, args)
			local dir = (args or {}).dir or "current"
			if dir ~= "main" and dir ~= "current" then
				return nil, "unknown dir " .. tostring(dir)
			end
			return new_float(ctx, dir)
		end,
	})
	rex.bind(prefix .. ">shift+8", "new_float", { dir = "main" }) -- *
	rex.bind(prefix .. ">shift+=", "new_float", { dir = "current" }) -- +

	-- 저장소·워크트리 피커. args 를 주면 묻지 않는다 (rex do worktree_tab branch=… dir=…)
	rex.action({
		name = "worktree_tab",
		title = "Go to Worktree…",
		description = "브랜치를 골라 그 워크트리를 지금 세션의 탭으로 연다 (없으면 wtr add 로 만든다)",
		keywords = "go to worktree branch git tab open new",
		args = { branch = "string?", dir = "string?" },
		run = function(ctx, args)
			return pick_worktree(ctx, args or {})
		end,
	})
	rex.action({
		name = "remove_worktrees",
		title = "Remove Worktrees…",
		description = "지금 저장소의 워크트리를 골라 브랜치와 함께 지우고 그 안의 패널을 닫는다 (wtr rm)",
		keywords = "worktree remove delete clean branch git",
		args = { dir = "string?" },
		run = function(ctx, args)
			if WINDOWS then
				return notify("Remove worktrees", NO_WINDOWS)
			end
			local done = remove_worktrees(resolve_env(ctx), (args or {}).dir or current_dir(ctx))
			return done ~= "back" and done or nil
		end,
	})
	rex.action({
		name = "go_to_repository",
		title = "Go to Repository…",
		description = "호스트의 git 저장소나 디렉토리를 골라 그 이름의 세션으로 간다 (없으면 만든다)",
		keywords = "go to repository repo git project session open switch directory folder host",
		args = { path = "string?" },
		run = function(ctx, args)
			return go_to_repository(ctx, args or {})
		end,
	})
	rex.action({
		name = "repository_host",
		title = "Repository Host (internal)",
		description = "다른 호스트의 Go to Repository · Go to Worktree 가 이 머신의 일을 시키는 통로. 직접 고를 일은 없다",
		category = "Internal",
		args = {
			op = "string",
			path = "string?",
			label = "string?",
			rescan = "boolean?",
			argv = "array?",
			timeout = "number?",
			detach = "boolean?",
		},
		run = function(_, args)
			return repository_host(args)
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
	rex.action({
		name = "focus_last",
		title = "Toggle Last Pane, Tab, or Session",
		description = "직전에 있던 곳과 지금 자리를 오간다. scope: pane(지금 탭 안)·tab(지금 세션 안)·session",
		keywords = "last previous toggle alternate back switch",
		args = { scope = "string" },
		run = function(ctx, args)
			return focus_last(ctx, args.scope)
		end,
	})
	rex.bind(prefix .. ">shift+w", "worktree_tab") -- W
	rex.bind(prefix .. ">shift+s", "go_to_repository") -- S

	-- prefix a: tmux 는 agent-state 의 에이전트 모아 보기, Rex 는 자기 Activity 목록(에이전트 상태 포함)
	rex.bind(prefix .. ">a", "pane.view_activity")
end
