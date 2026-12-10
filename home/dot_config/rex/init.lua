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

-- prefix: ctrl+q. Rex 키는 모두 "ctrl+q > …" 로 시작한다 (tmux 의 prefix 와 같은 꼴).
--   ctrl 인 까닭: iOS 앱에는 cmd 가 없다.
--   q 인 까닭: ctrl+b 는 Rex 안의 tmux, ctrl+g 는 fzf-git, ctrl+a·t·s·space 도 이미 쓴다.
--   ctrl+q 의 원래 뜻(zsh push-line)은 Option+q 에 있다 (shell/rc.zsh).
-- 두 번 누르면 프로그램에 ctrl+q 를 보낸다 (tmux 의 send-prefix).
local PREFIX = "ctrl+q"
rex.bind(PREFIX .. ">" .. PREFIX, "pane.send_key", { key = PREFIX })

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
