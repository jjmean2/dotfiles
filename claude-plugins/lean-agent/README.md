# lean-agent

탐색과 수정을 나눠 Claude Code 토큰을 줄이는 플러그인. 마켓플레이스 `justwonder` 에 있다.

큰 코드베이스에서 수정 전에 하는 넓은 탐색(영향 분석)은 줄이지 않는다. 줄이는 것은 탐색하며 읽은 내용이
긴 세션에 남아 턴마다 다시 실리는 비용이다. 탐색은 싼 모델의 서브에이전트가 자기 컨텍스트에서 하고,
메인 세션은 요약만 받아 판단하고, 결과는 대화가 아니라 문서로 다음 세션에 넘긴다.

| 종류 | 이름 | 모델 | 하는 일 |
|---|---|---|---|
| 스킬 | `/lean-agent:impact <변경하려는 내용>` | 세션 모델 | `impact-scout` 를 관점별로 나란히 돌리고, 위험 지점과 수정 계획을 문서로 쓴다. 수정하지 않는다 |
| 스킬 | `/lean-agent:implement <문서 경로>` | 세션 모델 | 그 문서만 읽고 수정한다. 문서에 없는 영향을 만나거나 같은 테스트가 두 번 연속 실패하면 멈춘다 |
| 에이전트 | `lean-agent:impact-scout` | sonnet | 참조처·테스트·공유 계약을 `경로:줄번호` 목록으로 모은다. 읽기만 한다 |
| 에이전트 | `lean-agent:test-runner` | haiku | 테스트를 돌리고 실패 요약만 돌려준다. 로그가 메인 컨텍스트에 쌓이지 않게 한다 |
| 명령 | `impact-docs` | - | 문서를 찾고 연다. 스킬도 문서 자리를 이 명령에 묻는다 (아래 "impact-docs") |

두 스킬은 사용자만 부른다 (`disable-model-invocation`). 설명이 상시 컨텍스트에 실리지 않는다.

## 쓰는 순서

1. 설계·디버깅용 모델(Opus) 세션에서 `/lean-agent:impact 공제 한도 계산을 X 에서 Y 로 변경`
2. 만들어진 문서를 직접 읽고 검토한다
3. 새 세션이나 새 워크트리에서 `/lean-agent:implement <문서 경로>`. 단순한 수정이면 `/model sonnet` 뒤에 부른다
4. 세션이 길어지면 `/jw:handoff here` 로 맥락을 비우고 이어 간다

## 문서가 쌓이는 곳

`${XDG_DATA_HOME:-~/.local/share}/lean-agent/<저장소 이름>/YYYY-MM-DD-<주제>.md`. 저장소 이름은 주 워크트리의 디렉터리 이름이다.
`IMPACT_DOCS_DIR` 을 두면 `lean-agent` 디렉터리 대신 그곳을 쓴다.
저장소 밖이라 작업하는 저장소에 남는 것이 없고, 워크트리를 바꿔도 같은 문서가 보인다.
문서에는 기준 커밋이 적혀 있어서 `implement` 가 그 뒤로 수정 대상이 바뀌었는지 먼저 확인한다.
같은 영역을 다시 건드릴 때는 이전 문서가 scout 의 출발점이 된다 (정답이 아니라 힌트로 넘긴다).

### impact-docs

문서를 찾고 여는 명령. 문서가 어디에 쌓이는지는 `bin/impact-docs` 한 곳에만 있고, 스킬도 경로를 이 명령에 묻는다.

| 명령 | 하는 일 |
|---|---|
| `impact-docs [-a] [검색어…]` | 문서를 fzf 로 골라 `$EDITOR` 로 연다 (오른쪽에 미리보기) |
| `impact-docs ls [-a]` | 목록. 최신순으로 날짜 · 제목 · 기준 커밋 · 경로 |
| `impact-docs grep [-a] <패턴>` | 본문에서 찾는다 (이 파일을 건드린 분석이 있었나: `impact-docs grep 'limit\.ts'`) |
| `impact-docs path` · `root` | 이 저장소의 문서 디렉터리 · 모든 저장소의 문서가 모이는 디렉터리 |
| `impact-docs new <슬러그>` · `latest` | 오늘 쓸 문서의 경로 · 가장 최근 문서의 경로 (스킬이 쓴다) |

`-a` 는 모든 저장소의 문서를 본다. 없으면 지금 저장소의 문서만 본다. 지우는 명령은 없다.

플러그인의 `bin/` 은 Claude 의 Bash PATH 에만 놓인다. 셸에서 쓰려면 저장소 체크아웃의 파일로 심볼릭 링크를 건다.
플러그인 캐시(`~/.claude/plugins/` 아래)는 버전마다 경로가 바뀌므로 가리키지 않는다.

- 이 dotfiles 에서는 chezmoi 가 `~/.jongwan/bin/impact-docs` 로 건다 (`home/dot_jongwan/bin/symlink_impact-docs.tmpl`). `chezmoi apply` 면 된다.
- 손으로 걸 때: `ln -s <체크아웃>/claude-plugins/lean-agent/bin/impact-docs ~/.local/bin/impact-docs`

스크립트를 고치면 `claude-plugins/lean-agent/test/run` 을 돌린다.

### 정리

문서는 자동으로 지워지지 않는다. 오래된 문서가 틀린 답으로 쓰이는 일은 없다: `implement` 는 기준 커밋 뒤의 변경을
먼저 확인하고, `impact` 는 이전 문서를 힌트로만 넘긴다. 다만 그 영역이 크게 바뀐 뒤의 문서는 힌트로도 쓸모가 없으니
가끔 지운다. 플러그인을 지워도 이 디렉터리는 남는다.

```sh
# 180일 넘게 손대지 않은 문서 보기 (지우려면 끝에 -delete)
find "$(impact-docs root)" -name '*.md' -mtime +180
```

## 내장 Explore 를 싼 모델로 (선택)

내장 `Explore` 서브에이전트는 세션 모델을 물려받는다 (Opus 세션이면 Opus). 사용자·프로젝트 범위에 같은 이름의
에이전트를 두면 내장을 덮어쓰고 그 파일의 `model` 을 쓴다. 플러그인의 에이전트는 `lean-agent:` 접두가 붙어
덮어쓰지 못하므로 `extras/Explore.md` 로 따로 두었다. chezmoi 가 배포하지 않는다. 쓰려면 직접 놓는다:

```sh
mkdir -p ~/.claude/agents && cp claude-plugins/lean-agent/extras/Explore.md ~/.claude/agents/Explore.md
```

되돌리려면 그 파일을 지운다.

## 쓰기 전에 확인할 것

- **scout 가 놓치는 것**: 지난 작업 두세 건에 `impact` 를 돌려, 그때 실제로 영향받은 곳을 다 찾는지 본다.
  놓치면 `agents/impact-scout.md` 의 `model` 을 `opus` 로 올린다.
- **test-runner 의 요약**: haiku 가 실패를 틀리게 요약하면 `sonnet` 으로 올린다.
- **비용**: 같은 작업을 예전 방식과 이 흐름으로 한 번씩 해 보고 사용량을 견준다.

에이전트나 스킬 파일을 고친 뒤에는 세션에서 `/reload-plugins` 를 돌린다.
