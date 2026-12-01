-- emmet 약어 펼치기 (div.foo>ul>li*3 같은 것). LazyVim 에는 emmet extra 가 없어서 직접 켠다.
--
-- emmet-language-server 를 LSP 로 붙인다. 서버는 Mason 이 자동 설치한다 (nvim 전용 도구라 mise 가 아니다).
-- 약어를 치면 blink.cmp 자동완성 목록에 펼친 결과가 후보로 뜨고, 고르면 펼쳐진다.
-- emmet-vim 의 <C-y>, 같은 별도 키는 없다.
-- 켜지는 파일: html, css·scss·sass·less, javascriptreact·typescriptreact, vue, svelte, astro 등
--   (nvim-lspconfig 의 기본 filetypes 를 그대로 쓴다).
-- 확인: html 파일에서 :LspInfo 에 emmet_language_server 가 붙어 있어야 한다.
return {
  "neovim/nvim-lspconfig",
  opts = {
    servers = {
      emmet_language_server = {},
    },
  },
}
