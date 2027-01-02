# software-design-critique

[English](README.md)

소프트웨어 아키텍처, 알고리즘, 정책 설계를 검토하는 [Agent Skill](https://agentskills.io)입니다. 지적마다 반례, 실행 결과, 증명 중 하나와 지적을 철회할 조건을 붙입니다. 요구사항을 깨는 문제가 없으면 억지로 반론을 만들지 않고 없다고 답합니다.

공개 형식인 `SKILL.md`를 따르며 특정 벤더에 의존하지 않습니다. 지침은 영어로 작성했고, 답변은 사용자의 언어를 따릅니다.

## 하는 일

1. 설계를 사실, 가정, 규범, 지켜야 할 속성으로 정리합니다.
2. 동시 실행, 재시도, 오래된 상태, 속성 누락, 경계값, 규칙 충돌에서 실패할 경우를 찾습니다.
3. 문제에 맞는 도구로 속성을 검사합니다.
4. 검사 결과를 결론의 근거로 연결하고 검증 수준을 표시합니다.
5. 반박을 받으면 새 근거가 있는지에 따라 지적을 유지하거나 철회합니다.

| 대상 | 기본 도구 |
|---|---|
| 정책 규칙과 정책 변경 | Z3 |
| 실제 Rego 정책 | Z3와 OPA 대조 |
| 동시성, 재시도, 장애 | Quint(TLC 백엔드) |
| 역할 상속과 위임 | Alloy |
| 구현된 알고리즘 | 속성 기반 테스트 |
| 핵심 알고리즘 | Dafny |

도구는 선택 사항이며 필요할 때만 설치합니다. 코드를 실행할 수 없는 환경에서는 손으로 추론하고 그 판단을 '미검증(Unverified)'으로 표시합니다.

## 설치

Node.js 22.20 이상이 있으면 외부 설치 도구인 [skills](https://github.com/vercel-labs/skills)로 설치합니다. 실행하면 어떤 에이전트에 설치할지 묻습니다.

```bash
npx skills add brody-0125/software-design-critique-skill
```

`-g`를 붙이면 현재 프로젝트가 아니라 사용자 계정에 설치합니다.

직접 설치하려면 `skills/software-design-critique` 폴더를 에이전트가 읽는 스킬 폴더에 복사합니다. 폴더 이름은 바꾸지 않습니다.

| 에이전트 | 프로젝트 폴더 | 개인 폴더 |
|---|---|---|
| Cursor | `.agents/skills/` 또는 `.cursor/skills/` | `~/.agents/skills/` 또는 `~/.cursor/skills/` |
| ChatGPT 데스크톱 앱, Codex CLI와 IDE 확장 | `.agents/skills/` | `~/.agents/skills/` |
| 그 밖의 Agent Skills 지원 도구 | 해당 도구의 문서 참고 | 해당 도구의 문서 참고 |

Cursor와 Codex에서 함께 쓰려면 다음과 같이 설치합니다.

```bash
git clone https://github.com/brody-0125/software-design-critique-skill.git
mkdir -p ~/.agents/skills
cp -r software-design-critique-skill/skills/software-design-critique ~/.agents/skills/
```

웹과 모바일의 ChatGPT는 플러그인으로 스킬을 불러오므로 폴더만으로는 쓰지 못할 수 있습니다. 스킬을 지원하지 않는 도구에서는 `SKILL.md`를 대화에 첨부하고 그대로 따르도록 요청합니다. 이때 나머지 파일은 함께 첨부해야 쓸 수 있습니다.

## 사용

```text
software-design-critique로 docs/payment-retry.md 설계를 검토해줘
```

## 필요한 환경

- 검증: Python 3와 POSIX 셸
- Quint 검사에는 Java 21과 Node.js가 필요합니다. Quint가 내려받는 검사기는 Java 21을 요구합니다. Alloy도 같은 JDK에서 실행할 수 있습니다.
- 도구를 처음 설치할 때: 네트워크

`scripts/setup.sh`는 `policy`, `rego`, `algorithm`에 필요한 패키지를 설치할 때 현재 셸의 `python3`로 pip를 실행합니다. pip가 실패하면 설치를 중단합니다. 첫 번째 명령으로 가상 환경을 한 번 만들고, 도구를 설치하거나 검증을 실행할 셸마다 두 번째 명령으로 활성화하세요.

```bash
python3 -m venv "$HOME/.venvs/software-design-critique"
. "$HOME/.venvs/software-design-critique/bin/activate"
```

`SDC_TOOLS`로 OPA, Quint, Alloy, Dafny의 설치 경로를 지정합니다. 기본값은 `~/.software-design-critique`입니다. 이 변수는 Python 환경을 바꾸지 않습니다. Linux와 macOS에서는 OPA와 Dafny를 자동으로 설치합니다. 단, Linux arm64에서는 Dafny를 직접 설치해야 합니다.

## 시험

```bash
tests/run.sh        # Z3, OPA, 속성 기반 테스트, 그림
tests/run.sh --all  # Quint, Alloy, Dafny 포함
```

각 템플릿이 올바른 설계를 통과시키고 깨진 설계를 거부하는지 확인합니다. 지금까지 Linux x86_64에서만 실행했습니다.

## 한계

- `ATTRS`에는 값이 있는 말단 경로만 선언하세요. `preview`가 불리언 값이면 그 안에 `preview.enabled`를 둘 수 없습니다. 두 입력 구조를 나눠서 비교하세요.
- `preview` 아래의 모든 속성이 빠지면 비교기는 `{}`만 검사하고 `{"preview": {}}`는 검사하지 않습니다. 규칙이 상위 객체를 확인한다면 [두 입력을 OPA에서 따로 검사하세요](skills/software-design-critique/references/tools.md#empty-parent-objects).
- Rego 비교가 `Incomplete comparison`(종료 코드 2)으로 중단되면 표시된 사례를 확인하세요. 모델 식을 단순화해도 참과 거짓을 판별할 수 없거나 쿼리가 불리언이 아닌 값을 반환하면 비교가 중단됩니다. 문자열 표본에 서로게이트 코드 포인트나 U+2FFFF를 넘는 코드 포인트가 있어도 중단됩니다. 속성이 누락된 경우에는 모델에서 해당 속성이 있는지 확인하거나 기본값을 명시했는지 살펴보세요.
- 모델에서 속성이 성립해도 구현이 옳다는 증명은 아닙니다.
- 소규모 자체 시험에서는 이 스킬이 없는 고성능 모델도 심어 둔 결함을 똑같이 찾았습니다. 발견율은 높아지지 않았습니다. 달라진 것은 주장을 검증하고 기록하는 방식이며, 토큰과 시간은 더 들었습니다.
- Cursor와 ChatGPT에서는 아직 시험하지 않았습니다. 두 제품이 문서로 공개한 공통 형식을 따릅니다.

## 라이선스

[Apache License 2.0](LICENSE)을 따릅니다. 검증 도구는 각자의 라이선스를 따르며 이 저장소에 포함하지 않습니다.
