-- 마크다운 버퍼 렌더링을 문서에 가깝게 (render-markdown.nvim).
--
-- LazyVim 의 lang.markdown extra 가 이 플러그인을 담백하게 설정해 둔다(제목 아이콘 없음, 코드 블록은 글자 폭,
-- 체크박스 안 그림). lazy.nvim 이 opts 를 그 기본값과 병합하므로 여기서는 바꿀 것만 적는다.
--
-- 편집을 방해하지 않는 것만 켠다. 일부러 그대로 둔 것:
--   anti_conceal   켜 둠(기본값). 커서가 있는 줄은 원문(#, ```, |)이 보인다
--   render_modes   기본값 n·c·t. insert 모드에서는 원문으로 돌아가 쓰는 자리가 흔들리지 않는다
--   indent         끔(기본값). 켜면 본문 전체가 가상 들여쓰기로 밀려 화면 칸과 실제 칸이 어긋난다
--   heading.position = overlay(기본값). 아이콘이 # 자리를 덮을 뿐이라 글자 위치가 원문과 같다
--
-- 토글: <leader>um (LazyVim 이 extra 에서 Snacks.toggle 로 건다, 모든 버퍼에 적용).
-- 브라우저 미리보기: <leader>cp (같은 extra 의 markdown-preview.nvim).
return {
  "MeanderingProgrammer/render-markdown.nvim",
  opts = {
    heading = {
      -- LazyVim 이 {} 로 비운 것을 플러그인 기본 아이콘으로 되돌린다
      icons = { "󰲡 ", "󰲣 ", "󰲥 ", "󰲧 ", "󰲩 ", "󰲫 " },
      -- 제목 배경은 글자 폭 + 여백만. 창 끝까지 칠하면 띠처럼 보여 문서보다 에디터 같다
      width = "block",
      right_pad = 2,
      -- 위아래 테두리로 절을 나눈다. 제목 앞뒤에 빈 줄이 있으면 그 줄에 그리므로 줄 수가 늘지 않는다
      border = true,
    },
    code = {
      -- 언어 이름 줄과 아래 끝을 코드 배경과 같은 색의 두꺼운 테두리로 그려 상자처럼 보이게 한다
      border = "thick",
      left_pad = 1,
      right_pad = 2,
      min_width = 60,
    },
    pipe_table = { preset = "round" },
    checkbox = { enabled = true },
  },
}
