# 도구 상자

가끔, 특수한 상황에서만 쓰지만 다시 짜기는 번거로운 스크립트를 모은다. `~/.jongwan/bin` 과 달리 PATH 에 없고,
`tb` 로 찾아 쓴다 (`~/.config/shell/functions.d/tb.sh`).

```
tb                 fzf 로 고른다. Alt-P·Ctrl-/ 는 미리보기 위치·숨김. Enter 는 `tb <이름> ` 을 프롬프트에 넣는다 (실행하지 않는다)
tb <이름> [인자]   실행
tb -l              목록
```

## 도구 하나를 더할 때

- 파일 하나에 도구 하나. 저장소의 `home/dot_jongwan/toolbox/executable_<이름>` 에 둔다 (`executable_` 이 실행 권한을 준다).
- 이름은 분야를 앞에 붙인다 (`font-…`, `term-…`, `git-…`). 피커와 `tb -l` 에서 같은 분야가 모인다.
- 앞 5줄 안에 `# tb: <한 줄 설명>` 을 적는다. 피커와 목록이 이 줄을 보여 준다. 셸 스크립트·Python 모두 shebang 바로 다음 줄.
- 파일 머리에 쓰는 법을 적는다. 피커 미리보기가 파일 앞 80줄을 보여 준다.
- 의존성은 파일 안에 적는다. Python 은 PEP 723 머리(`# /// script`)와 `#!/usr/bin/env -S uv run --script` 로,
  파일 하나만 있으면 어느 머신에서나 돈다 (uv 필요). 셸 도구는 필요한 명령을 머리 주석에 적는다.
- 매일 쓰게 되면 `~/.jongwan/bin` 으로 옮긴다 (그쪽은 `-h`·`--help` man 페이지 꼴, `docs/conventions.md`).
