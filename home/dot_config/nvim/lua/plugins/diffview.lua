-- diffview: 변경된 파일 목록과 diff 를 한 탭에서 훑어본다 (작업 트리, 커밋 범위, 파일 이력, merge 충돌).
-- 원본 sindrets/diffview.nvim 은 2024-06 이후 멈춰 있어서, 활발히 관리되는 포크 diffview-plus 를 쓴다.
-- 모듈 이름(require("diffview"))과 명령(:DiffviewOpen 등)은 원본과 같다. LazyVim 에는 diffview extra 가 없다.
--
-- 키 (LazyVim·snacks·사용 중인 extras 가 <leader>g 에서 안 쓰는 v·V):
--   <leader>gv  작업 트리 diff 열기/닫기 (:DiffviewOpen. 범위를 보려면 :DiffviewOpen main...HEAD)
--   <leader>gV  현재 파일의 이력 (:DiffviewFileHistory %). 저장소 전체 이력은 :DiffviewFileHistory
-- diffview 탭 안에서는 q 로 닫는다. 그 밖의 키는 g? 로 본다.
-- 커밋 목록을 고르는 일은 snacks 의 <leader>gl gf (보기 전용으로 바꿔 둔 것, snacks.lua) 가 하고,
-- 여기서는 여러 파일을 한 번에 넘겨 보는 일을 한다.
-- 셸에서 바로 열기: git nview [범위] (git/config.darwin 의 alias).

local function toggle_diffview()
  if require("diffview.lib").get_current_view() then
    vim.cmd("DiffviewClose")
  else
    vim.cmd("DiffviewOpen")
  end
end

local close = { "n", "q", "<cmd>DiffviewClose<cr>", { desc = "Close Diffview" } }

return {
  "dlyongemallo/diffview-plus.nvim",
  cmd = {
    "DiffviewOpen",
    "DiffviewClose",
    "DiffviewToggleFiles",
    "DiffviewFocusFiles",
    "DiffviewRefresh",
    "DiffviewFileHistory",
    "DiffviewDiffFiles",
    "DiffviewMergeFiles",
    "DiffviewDiffDirs",
  },
  keys = {
    { "<leader>gv", toggle_diffview, desc = "Diffview (toggle)" },
    { "<leader>gV", "<cmd>DiffviewFileHistory %<cr>", desc = "Diffview File History" },
  },
  opts = {
    -- merge 충돌은 3-way(가운데가 결과)로 보여 준다. git 설정의 conflictstyle = diff3 과 같은 정보다.
    view = { merge_tool = { layout = "diff3_mixed" } },
    keymaps = {
      view = { close },
      file_panel = { close },
      file_history_panel = { close },
    },
  },
}
