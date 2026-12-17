# shellcheck shell=sh
# Docker Desktop: User 레벨로 설치하면 명령(docker 등)을 /usr/local/bin 대신 여기에 둔다.
if [ -d "$HOME/.docker/bin" ]; then
	PATH="$HOME/.docker/bin:$PATH"
fi
