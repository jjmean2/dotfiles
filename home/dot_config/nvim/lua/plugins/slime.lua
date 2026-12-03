-- vim-slime: 에디터의 텍스트(선택 영역, 줄, motion/textobject 범위)를 다른 터미널로 보낸다.
-- 셸 명령을 옆 패널에서 돌리거나, REPL(node, python 등)에 코드를 블록째 넣을 때 쓴다.
--
-- 보내는 곳의 기본값은 nvim 을 어디서 띄웠는지로 정한다.
--   tmux 안   → 같은 윈도우의 직전 패널({last}: prefix ; 로 오가는 그 패널). 묻지 않고 바로 보낸다.
--               {last} 는 보낼 때마다 다시 계산되므로 다른 패널에 갔다 오면 그 패널로 바뀐다.
--               특정 패널에 고정하려면 gzc 로 target_pane 을 :.2 같은 값으로 바꾼다.
--   tmux 밖   → nvim 안의 터미널 버퍼(<C-/>, <C-M-/> 로 연 snacks 터미널 등). 처음 보낼 때 열린 터미널
--               목록이 번호로 뜨고, 고른 것을 기억한다. 바꾸려면 gzc.
-- tmux 안에서도 gzt 로 지금 버퍼의 대상을 nvim 터미널로 바꿀 수 있다(다시 누르면 tmux 패널로 돌아간다).
-- gzc 로 tmux 패널을 고정해 뒀다면, 메뉴를 취소하거나 nvim 터미널에서 돌아올 때 그 패널이 유지된다.
-- 대상과 그 설정은 버퍼마다 따로 기억하고, nvim 을 다시 띄우면 기본값으로 돌아간다.
-- 고른 터미널이 닫히면 그 설정도 지워져서 다음에 보낼 때 다시 고른다.
--
-- 키 (gz 는 플러그인 문서의 권장 키. LazyVim·사용 중인 extras 에서 gz 는 비어 있다):
--   gz{motion}  motion/textobject 범위를 보낸다 (gzip 문단, gzap, gz3j …)
--   gzz         현재 줄
--   gz (visual) 선택 영역
--   gzc         보낼 대상 다시 고르기 (:SlimeConfig)
--   gzt         지금 버퍼의 대상을 tmux 패널 ↔ nvim 터미널로 바꾸기 (이 파일에서 만든 키, tmux 안에서만)
-- 그 밖: :SlimeSend1 ls -al  처럼 명령줄에서 바로 한 줄을 보낼 수도 있다.
--
-- bracketed paste 를 켜서 여러 줄을 한 번에 붙여 넣는다. 셸은 붙여 넣은 줄을 바로 실행하지 않고
-- 마지막 Enter 에서 실행하며, Python REPL 은 들여쓰기·빈 줄이 있는 블록도 깨지지 않는다.
-- tmux 대상에서는 tmux paste-buffer -p 라서 패널의 프로그램이 bracketed paste 를 켰을 때만 감싼다.
-- nvim 터미널 대상에서는 항상 ESC [200~ … ESC [201~ 로 감싸므로, 이를 모르는 프로그램(cat 등)에는
-- [200~ 같은 글자가 섞인다.

local in_tmux = vim.env.TMUX ~= nil and vim.env.TMUX ~= ""

local tmux_config = in_tmux
    and {
      -- $TMUX 의 첫 칸은 지금 tmux 서버의 소켓 경로다. "default" 로 두면 tmux -L/-S 로 띄운 서버를 못 찾는다.
      socket_name = vim.split(vim.env.TMUX, ",")[1],
      target_pane = "{last}",
    }
  or nil

-- 변수를 지운다. vim.b.x = nil 은 변수가 없으면 에러가 날 수 있어 unlet! 을 쓴다.
local function unlet(name)
  vim.cmd("unlet! " .. name)
end

local function current_target()
  return vim.b.slime_target or vim.g.slime_target
end

-- vim-slime 은 기본 설정(g:slime_default_config)과 "묻지 않기"(g:slime_dont_ask_default)를 전역으로만 읽는다.
-- 둘 다 tmux 대상에 맞춘 값이라, 대상이 nvim 터미널인 버퍼에서는 꺼 둬야 한다. 켜 두면 고른 터미널이 닫혀
-- 설정이 지워졌을 때 다시 묻지 않고 빈 설정으로 보내려다 에러가 난다. 그래서 버퍼에 들어갈 때마다 맞춘다.
local function sync_globals()
  local tmux = current_target() == "tmux"
  if tmux then
    vim.g.slime_default_config = tmux_config
  else
    unlet("g:slime_default_config")
  end
  vim.g.slime_dont_ask_default = tmux
end

local function has_terminal()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[buf].buftype == "terminal" and vim.bo[buf].channel > 0 then
      return true
    end
  end
  return false
end

local function notify(msg, level)
  vim.notify(msg, level or vim.log.levels.INFO, { title = "Slime" })
end

local function toggle_target()
  if not in_tmux then
    notify("tmux 밖이라 nvim 터미널로만 보낼 수 있다", vim.log.levels.WARN)
    return
  end
  if current_target() == "neovim" then
    vim.b.slime_target = "tmux"
    -- nvim 터미널로 가기 전에 gzc 로 고정해 둔 tmux 패널이 있으면 되살린다. 없으면 기본 설정({last})을 쓴다.
    local saved = vim.b.slime_tmux_config
    unlet("b:slime_tmux_config")
    if saved then
      vim.b.slime_config = saved
    else
      unlet("b:slime_config")
    end
    sync_globals()
    notify("보낼 곳: tmux " .. (saved and ("패널 " .. saved.target_pane) or "직전 패널"))
    return
  end
  if not has_terminal() then
    notify("열린 nvim 터미널이 없다. <C-/> 로 먼저 연다", vim.log.levels.WARN)
    return
  end
  -- 지금의 tmux 설정(gzc 로 고정한 패널일 수 있다)을 남겨 두고, 취소하면 그대로, 돌아올 때 되살린다.
  local prev_target = vim.b.slime_target
  local prev_config = vim.b.slime_config
  vim.b.slime_target = "neovim"
  unlet("b:slime_config")
  sync_globals()
  vim.cmd("SlimeConfig") -- 터미널 목록에서 고른다
  if vim.b.slime_config == nil then -- 고르지 않고 취소했다
    if prev_target then
      vim.b.slime_target = prev_target
    else
      unlet("b:slime_target")
    end
    if prev_config then
      vim.b.slime_config = prev_config
    end
    sync_globals()
    notify("취소했다. 보낼 곳은 그대로")
    return
  end
  if prev_config then
    vim.b.slime_tmux_config = prev_config
  end
  notify("보낼 곳: nvim 터미널 (jobid " .. vim.b.slime_config.jobid .. ")")
end

local function map(mode, lhs, rhs, desc)
  return { lhs, rhs, mode = mode, remap = true, silent = false, desc = desc }
end

return {
  "jpalardy/vim-slime",
  cmd = { "SlimeConfig", "SlimeSend", "SlimeSend0", "SlimeSend1", "SlimeSendCurrentLine" },
  keys = {
    map("n", "gz", "<Plug>SlimeMotionSend", "Slime Send (motion)"),
    map("n", "gzz", "<Plug>SlimeLineSend", "Slime Send Line"),
    map("x", "gz", "<Plug>SlimeRegionSend", "Slime Send Selection"),
    map("n", "gzc", "<Plug>SlimeConfig", "Slime Config (target)"),
    { "gzt", toggle_target, desc = "Slime Toggle Target (tmux / nvim terminal)" },
  },
  init = function()
    -- 이 둘은 플러그인이 로드되기 전에 정해져 있어야 한다.
    vim.g.slime_no_mappings = true -- 기본 키(<C-c><C-c>, <C-c>v) 대신 위의 gz 키를 쓴다
    vim.g.slime_bracketed_paste = true

    vim.g.slime_target = in_tmux and "tmux" or "neovim"

    -- nvim 터미널 대상: job id 를 직접 치는 대신 열린 터미널 목록에서 번호로 고른다.
    -- 목록 한 줄은 "jobid 5, <터미널 제목>, term://…" 꼴이다. 제목에 지금 돌고 있는 프로그램이 보인다.
    vim.g.slime_menu_config = true
    vim.g.slime_neovim_menu_order = { { jobid = "jobid " }, { term_title = "" }, { name = "" } }
    -- snacks 터미널 버퍼는 unlisted 라서, 이걸 켜면 후보에서 빠진다.
    vim.g.slime_neovim_ignore_unlisted = false

    sync_globals()
    vim.api.nvim_create_autocmd("BufEnter", {
      group = vim.api.nvim_create_augroup("slime_sync_target", { clear = true }),
      callback = sync_globals,
    })
  end,
  config = function()
    -- vim-slime 은 터미널을 TermOpen 때 목록에 넣는다. 플러그인이 늦게 로드되므로 그 전에 연 터미널을 넣어 둔다.
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      if vim.bo[buf].buftype == "terminal" then
        vim.fn["slime#targets#neovim#SlimeAddChannel"](buf)
      end
    end
  end,
}
