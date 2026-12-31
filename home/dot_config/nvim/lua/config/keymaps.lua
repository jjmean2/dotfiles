-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here

-- 플러그인에 기대지 않는 키맵(<leader>y 경로 복사)은 nvim-lite 와 함께 쓴다.
-- 원본은 ~/.config/nvim-lite/lua/jw/keymaps.lua (options.lua 의 dofile 과 같은 방식).
dofile(vim.fs.joinpath(vim.fs.dirname(vim.fn.stdpath("config")), "nvim-lite", "lua", "jw", "keymaps.lua"))

-- which-key 메뉴의 그룹 이름 (<leader> 누르고 멈추면 보인다)
require("which-key").add({ { "<leader>y", group = "yank path", mode = { "n", "x" } } })

-- --------------------------------------------------
-- <leader>ub  줄 blame 토글 / <leader>uB  다크 배경 토글
-- --------------------------------------------------
-- LazyVim 은 <leader>ub 가 Dark Background 토글이다. 배경 토글은 거의 안 쓰므로 <leader>uB (LazyVim 코어·extras
-- 가 안 쓰는 키) 로 옮기고, <leader>ub 에는 gitsigns 의 current line blame 토글을 둔다 (기본 켜짐:
-- lua/plugins/git-blame.lua). 이 파일은 LazyVim 키맵 다음에 읽히므로 같은 키를 다시 매핑하면 덮어쓴다.
-- gitsigns 쪽 opts 함수에서 매핑하지 않는 이유: gitsigns 는 LazyFile 에 로드되어 VeryLazy 보다 먼저일 수
-- 있고, 그러면 LazyVim 의 <leader>ub 가 나중에 덮어쓴다.
Snacks.toggle.option("background", { off = "light", on = "dark", name = "Dark Background" }):map("<leader>uB")
Snacks.toggle({
  name = "Git Line Blame",
  get = function()
    return require("gitsigns.config").config.current_line_blame
  end,
  set = function(state)
    require("gitsigns").toggle_current_line_blame(state)
  end,
}):map("<leader>ub")

-- --------------------------------------------------
-- <C-M-/>  cwd 기준 플로팅 터미널 토글
-- --------------------------------------------------
-- LazyVim 의 <C-/> 는 Root Dir(LazyVim.root()) 기준 터미널이다. 같은 꼴로 수식키 하나를 더한 키에 cwd 기준
-- 터미널을 둔다. Ctrl+Alt+/ 는 LazyVim·설치된 플러그인·tmux·Ghostty 어디에도 묶여 있지 않다(2026-11-16 확인).
-- Snacks.terminal.focus 는 그 터미널이 이미 포커스돼 있으면 숨기므로, n·t 두 모드에 걸면 같은 키로 열고 닫는다.
-- 터미널은 cmd·cwd·env·count 로 구분되므로 cwd 와 root 가 같으면 <C-/> 와 같은 터미널이 열린다.
-- <C-M-_> 는 확장 키(Kitty protocol / tmux extended-keys csi-u)가 안 통하는 경로에서 Ctrl+/ 가 <C-_> 로
-- 오는 것과 같은 이유로 함께 건다 (LazyVim 이 <c-/> 와 <c-_> 를 같이 거는 것과 같은 방식).
local function terminal_cwd()
  Snacks.terminal.focus(nil, { cwd = vim.fn.getcwd() })
end
vim.keymap.set({ "n", "t" }, "<C-M-/>", terminal_cwd, { desc = "Terminal (cwd)" })
vim.keymap.set({ "n", "t" }, "<C-M-_>", terminal_cwd, { desc = "which_key_ignore" })

-- --------------------------------------------------
-- <C-w>]  정의를 세로로 나눈 새 창에서 열기
-- --------------------------------------------------
-- 내장 <C-w>] 는 가로(위아래)로 나눈다. 세로로 여는 내장 키가 없어서 이 키를 세로로 바꾼다.
-- 가로로 나누는 쪽은 같은 일을 하는 내장 키 <C-w><C-]> 로 남는다.
-- 'switchbuf' 의 vsplit 으로도 되지만 quickfix 에서 여는 창까지 바뀌어서 쓰지 않는다.
vim.keymap.set("n", "<C-w>]", "<cmd>vertical wincmd ]<cr>", { desc = "Definition in Vertical Split" })

-- --------------------------------------------------
-- <leader>m  멀티 커서 (nvim 0.13 내장)
-- --------------------------------------------------
-- 0.13 은 멀티 커서를 내장하고 <C-LeftMouse> 를 커서 토글로 바꿨다(옛 태그 점프는 g<LeftMouse> 로 남음).
-- <C-LeftMouse> 는 그대로 쓴다. 커서 지우기의 내장 키 <C-L> 은 LazyVim 의 창 이동(<C-w>l)이 덮어써서 안 되므로
-- <leader>mc 를 둔다. 나머지는 내장 키(Q·gQ·q=·zq)와 같은 동작인데, which-key 에 목록이 뜨게 하려고 함께 둔다.
-- :help multicursor
-- 0.12 이하에서는 Q·gQ 가 다른 명령(매크로 재실행·Ex 모드)이고 zq·'follow' 가 없으므로 0.13 이상에서만 건다.
if vim.fn.has("nvim-0.13") == 1 then
  require("which-key").add({ { "<leader>m", group = "multicursor" } })
  vim.keymap.set("n", "<leader>mc", function()
    vim.api.nvim_buf_clear_namespace(0, vim.api.nvim_create_namespace("nvim.multicursor"), 0, -1)
  end, { desc = "Clear Cursors (CTRL-L)" })
  vim.keymap.set("n", "<leader>mr", "gQ", { desc = "Restore Cursors (gQ)" })
  vim.keymap.set("n", "<leader>ma", "Q", { desc = "Toggle Cursor Here (Q)" })
  vim.keymap.set("n", "<leader>mz", "zq", { desc = "Cursors at Motion Targets (zq)" })
  -- 'follow' 는 버퍼별 옵션이라 Snacks.toggle.option 의 기본(local scope)과 맞는다. which-key 에 켜짐·꺼짐이 보인다.
  Snacks.toggle.option("follow", { name = "Cursor Follow Mode (q=)" }):map("<leader>mf")
end

-- 이 머신만의 키맵. 관리 밖 파일 keymaps.local.lua 가 있으면 맨 끝에서 읽어 위의 키를 덮어쓴다 (docs/tool-scope.md 의 C-4).
local local_keymaps = vim.fn.stdpath("config") .. "/lua/config/keymaps.local.lua"
if vim.uv.fs_stat(local_keymaps) then
  dofile(local_keymaps)
end
