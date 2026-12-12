-- Rex 설정 진입점. Rex 서버가 읽는다 (Mac 은 앱마다 서버가 딸려 있어 머신마다 이 파일을 읽는다).
--
-- 범위: 키 바인딩·모드·동작·재개 규칙(rex.set). 폰트·테마·Option 키 같은 앱 설정은 앱의 Settings 창에서 정하고
--       ~/Library/Preferences/com.superlogical.rex.plist 에 머신별로 남는다.
-- 적용: 파일 변경을 감지하지 않는다. chezmoi apply 뒤 rex config reload, 확인은 rex config check · rex keymap.
--
-- 파일 구성: 기능이 아니라 "무엇을 다루는가" 로 나눈 카테고리 파일. 새 기능은 맞는 카테고리에 넣는다.
--   layout.lua  블록·창 다루기 (분할·포커스·크기)
--   launch.lua  무언가를 띄우기 (도구 메뉴, 이후 워크트리·세션 피커)
--   local.lua   이 머신에만 (chezmoi 밖, 맨 끝에 읽어 위의 것을 덮어쓸 수 있다)
-- 카테고리가 커지면 그 카테고리만 디렉토리로 바꾼다: require("launch") 는 launch/init.lua 도 찾는다.
-- 각 카테고리는 prefix 를 받는 함수를 돌려준다 (전역 변수 없이 공용 값을 넘기려고).

-- 키 바인딩은 두 갈래다.
--   tmux 식: 모두 PREFIX(cmd+b) 뒤에 둔다. 글자는 tmux 의 prefix 키와 같게 (~/.config/tmux/tmux.conf).
--   Rex 식: 그 밖의 단축키. Rex 기본 단축키는 하나도 가리지 않는다 — 같은 기능에 두 갈래 키가 다 있어도 된다.
-- 왜 cmd+b 인가: cmd 는 터미널이 프로그램에 보내지 않는 키라 zsh·nvim·tmux 어디와도 겹치지 않는다
--   (ctrl 은 어느 키든 셸이나 nvim 이 이미 쓴다). b 는 tmux 의 C-b 와 같은 자리이고 Rex 기본 단축키가 없다.
--   Rex 안에서 진짜 tmux 를 띄워도 그쪽은 ctrl+b, Rex 는 cmd+b 라 부딪히지 않는다.
-- 예전 prefix ctrl+q 는 iOS 앱 때문이었지만 iOS 앱은 키 시퀀스가 듣지 않는 듯해(2026-12-11 실측) 없앴다.
-- tmux 의 send-prefix(두 번 누르기)는 없다: 터미널 프로그램은 cmd+b 를 받을 수 없다.
local PREFIX = "cmd+b"

require("layout")(PREFIX)
require("launch")(PREFIX)

-- 머신별 설정. 없으면 넘어가고, 읽다 실패하면 로그만 남겨 위의 공용 설정은 그대로 쓴다.
local local_config = os.getenv("HOME") .. "/.config/rex/local.lua"
local f = io.open(local_config, "r")
if f then
	f:close()
	local ok, err = pcall(dofile, local_config)
	if not ok then
		rex.log("local.lua: " .. tostring(err))
	end
end
