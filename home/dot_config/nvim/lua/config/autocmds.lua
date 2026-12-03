-- Autocmds are automatically loaded on the VeryLazy event
-- Default autocmds that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/autocmds.lua
--
-- Add any additional autocmds here
-- with `vim.api.nvim_create_autocmd`
--
-- Or remove existing autocmds by their group name (which is prefixed with `lazyvim_` for the defaults)
-- e.g. vim.api.nvim_del_augroup_by_name("lazyvim_wrap_spell")

-- 셸 스크립트 탭 들여쓰기(shell_tabs)는 nvim-lite 와 함께 쓰는 ~/.config/nvim-lite/lua/jw/options.lua 에 있다.

-- 터미널 버퍼의 셸 프롬프트 마크 (OSC 133).
--
-- 셸이 프롬프트·출력 경계에 OSC 133 을 찍으면 (~/.config/shell/terminal/osc133.{zsh,bash}, nvim 안에서는 $NVIM 으로 켜진다)
-- nvim 은 그 시퀀스를 버퍼 텍스트에 넣지 않고 TermRequest 이벤트로 넘긴다. 그래서 / 로는 찾을 수 없고, 받은 자리에
-- extmark 를 남겨 두고 그 extmark 로 이동한다. 받은 순간의 커서 위치(ev.data.cursor)는 nvim 0.11 부터 온다.
--
--   [[ / ]]  이전/다음 프롬프트 (A).  nvim 0.11 기본 매핑이 따로 마크해 둔 것을 쓴다. 여기서는 건드리지 않는다
--   [o / ]o  이전/다음 명령 출력의 시작 (C). 카운트를 받는다. Visual·operator-pending 에서도 된다
--            (예: ]o 로 간 뒤 V]]k 로 그 출력만 고른다)
--   사인     프롬프트 줄에 ❯, 그 줄에서 실행한 명령이 0 이 아닌 코드로 끝났으면 ✘ (D 의 종료 코드)
--
-- 사인 칸은 마크를 처음 받은 터미널 창에만 연다. nvim 이 터미널 버퍼에 signcolumn=no 를 걸고, lazygit 같은
-- 마크 없는 터미널까지 칸을 열면 폭만 줄어든다. 칸이 열리며 폭이 바뀌어 셸이 프롬프트를 한 번 다시 그린다.
-- 마크는 스크롤백(scrollback)에서 밀려난 줄과 함께 사라진다.
if vim.fn.has("nvim-0.11") == 1 then
  local ns_prompt = vim.api.nvim_create_namespace("jw.term.prompt")
  local ns_output = vim.api.nvim_create_namespace("jw.term.output")
  local group = vim.api.nvim_create_augroup("jw_term_osc133", { clear = true })
  local last_prompt = {} ---@type table<integer, integer> 버퍼 → 마지막 프롬프트 extmark id

  local function show_signs(buf)
    for _, win in ipairs(vim.fn.win_findbuf(buf)) do
      vim.api.nvim_set_option_value("signcolumn", "yes:1", { scope = "local", win = win })
    end
  end

  -- 같은 줄에 이미 마크가 있으면 그것을 쓴다. 프롬프트를 다시 그릴 때(비동기 git 상태, 창 크기 변경) A 가 또 온다.
  local function mark(buf, ns, row, opts)
    local found = vim.api.nvim_buf_get_extmarks(buf, ns, { row, 0 }, { row, -1 }, { limit = 1 })
    if found[1] then
      return found[1][1]
    end
    return vim.api.nvim_buf_set_extmark(buf, ns, row, 0, opts or {})
  end

  vim.api.nvim_create_autocmd("TermRequest", {
    group = group,
    desc = "OSC 133 프롬프트·출력 마크",
    callback = function(ev)
      local data = ev.data
      if type(data) ~= "table" or not data.cursor then
        return
      end
      local kind, rest = data.sequence:match("^\027%]133;(%a)(.*)")
      if not kind then
        return
      end
      local buf, row = ev.buf, data.cursor[1] - 1
      if kind == "A" then
        last_prompt[buf] = mark(buf, ns_prompt, row, { sign_text = "❯", sign_hl_group = "NonText" })
        if not vim.b[buf].jw_osc133 then
          vim.b[buf].jw_osc133 = true
          show_signs(buf)
        end
      elseif kind == "C" then
        mark(buf, ns_output, row)
      elseif kind == "D" then
        local status = tonumber(rest:match("^;(%d+)"))
        local id = last_prompt[buf]
        if status and status ~= 0 and id then
          local pos = vim.api.nvim_buf_get_extmark_by_id(buf, ns_prompt, id, {})
          if pos[1] then
            vim.api.nvim_buf_set_extmark(buf, ns_prompt, pos[1], 0, {
              id = id,
              sign_text = "✘",
              sign_hl_group = "DiagnosticSignError",
            })
          end
        end
      end
    end,
  })

  -- 마크를 받은 터미널 버퍼를 다른 창에 띄우면 그 창에도 사인 칸을 연다
  vim.api.nvim_create_autocmd("BufWinEnter", {
    group = group,
    callback = function(ev)
      if vim.bo[ev.buf].buftype == "terminal" and vim.b[ev.buf].jw_osc133 then
        show_signs(ev.buf)
      end
    end,
  })

  vim.api.nvim_create_autocmd("BufWipeout", {
    group = group,
    callback = function(ev)
      last_prompt[ev.buf] = nil
    end,
  })

  -- 커서 줄 앞/뒤로 count 번째 마크 줄로 간다. 마크가 그보다 적으면 가장 먼 마크로 간다.
  local function jump(ns, dir)
    local row = vim.api.nvim_win_get_cursor(0)[1] - 1
    local marks = vim.api.nvim_buf_get_extmarks(0, ns, 0, -1, {})
    local n, target = vim.v.count1, nil
    local first, last, step = 1, #marks, 1
    if dir < 0 then
      first, last, step = #marks, 1, -1
    end
    for i = first, last, step do
      local r = marks[i][2]
      if (dir > 0 and r > row) or (dir < 0 and r < row) then
        target, n = r, n - 1
        if n == 0 then
          break
        end
      end
    end
    if target then
      if vim.api.nvim_get_mode().mode == "n" then
        vim.cmd("normal! m'")
      end
      vim.api.nvim_win_set_cursor(0, { target + 1, 0 })
    end
  end

  vim.api.nvim_create_autocmd("TermOpen", {
    group = group,
    callback = function(ev)
      local function map(lhs, dir, desc)
        vim.keymap.set({ "n", "x", "o" }, lhs, function()
          jump(ns_output, dir)
        end, { buffer = ev.buf, desc = desc })
      end
      map("]o", 1, "Next command output")
      map("[o", -1, "Prev command output")
    end,
  })
end
