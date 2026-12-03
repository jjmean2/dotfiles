-- vim-slime: 에디터의 텍스트(선택 영역, 줄, motion/textobject 범위)를 다른 터미널로 보낸다.
-- 셸 명령을 옆 패널에서 돌리거나, REPL(node, python 등)에 코드를 블록째 넣을 때 쓴다.
--
-- 보내는 곳은 nvim 을 어디서 띄웠는지로 정한다.
--   tmux 안   → 같은 윈도우의 직전 패널({last}: prefix ; 로 오가는 그 패널). 묻지 않고 바로 보낸다.
--               {last} 는 보낼 때마다 다시 계산되므로 다른 패널에 갔다 오면 그 패널로 바뀐다.
--               특정 패널에 고정하려면 gzc 로 target_pane 을 :.2 같은 값으로 바꾼다.
--   tmux 밖   → nvim 안의 터미널 버퍼(<C-/>, <C-M-/> 로 연 snacks 터미널 등). 처음 보낼 때 job id 를
--               묻는데, 가장 최근 터미널이 미리 채워져 있으니 Enter 만 누르면 된다. 바꾸려면 gzc.
-- 대상 설정은 버퍼마다 따로 기억한다.
--
-- 키 (플러그인 문서의 권장 키. LazyVim·사용 중인 extras 에서 gz 는 비어 있다):
--   gz{motion}  motion/textobject 범위를 보낸다 (gzip 문단, gzap, gz3j …)
--   gzz         현재 줄
--   gz (visual) 선택 영역
--   gzc         보낼 대상 다시 고르기 (:SlimeConfig)
-- 그 밖: :SlimeSend1 ls -al  처럼 명령줄에서 바로 한 줄을 보낼 수도 있다.
--
-- bracketed paste 를 켜서 여러 줄을 한 번에 붙여 넣는다. 셸은 붙여 넣은 줄을 바로 실행하지 않고
-- 마지막 Enter 에서 실행하며, Python REPL 은 들여쓰기·빈 줄이 있는 블록도 깨지지 않는다.
-- (tmux 대상에서는 tmux paste-buffer -p, neovim 대상에서는 터미널에 ESC [200~ … ESC [201~ 로 감싸 보낸다.)

local in_tmux = vim.env.TMUX ~= nil and vim.env.TMUX ~= ""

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
  },
  init = function()
    -- 이 둘은 플러그인이 로드되기 전에 정해져 있어야 한다.
    vim.g.slime_no_mappings = true -- 기본 키(<C-c><C-c>, <C-c>v) 대신 위의 gz 키를 쓴다
    vim.g.slime_bracketed_paste = true

    if in_tmux then
      vim.g.slime_target = "tmux"
      vim.g.slime_default_config = {
        -- $TMUX 의 첫 칸은 지금 tmux 서버의 소켓 경로다. "default" 로 두면 tmux -L/-S 로 띄운 서버를 못 찾는다.
        socket_name = vim.split(vim.env.TMUX, ",")[1],
        target_pane = "{last}",
      }
      vim.g.slime_dont_ask_default = true
    else
      vim.g.slime_target = "neovim"
      vim.g.slime_suggest_default = true -- 가장 최근 터미널의 job id 를 미리 채워 둔다
      vim.g.slime_menu_config = false
      vim.g.slime_input_pid = false
      -- snacks 터미널 버퍼는 unlisted 라서, 이걸 켜면 후보에서 빠진다.
      vim.g.slime_neovim_ignore_unlisted = false
    end
  end,
}
