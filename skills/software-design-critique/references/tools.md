# 도구 사용법

명령의 `$S`에는 이 스킬 폴더의 경로를, `$T`에는 도구 폴더의 경로를 넣는다. 도구 폴더는 `~/.software-design-critique`이고 환경 변수 `SDC_TOOLS`로 바꿀 수 있다. 템플릿은 작업 폴더에 복사한 뒤 고친다.

## 정책: Z3

```
bash $S/scripts/setup.sh policy
python3 policy_z3.py
```

- 규칙은 `true`, `isnt`, `eq`로 옮긴다. 값이 없는 경우를 false와 구분하기 위해서다.
- 정수 오버플로가 관심사이면 Int 대신 BitVec을 쓴다. BitVec의 `<`는 부호 있는 비교이고, 부호 없는 비교는 ULT다.
- 문자열 정규식, 비선형 산술, 한정자는 판정 불가가 되기 쉽다. 열거형이나 유한한 경우로 줄인다.

## 정책: Rego 대조

```
bash $S/scripts/setup.sh rego
python3 rego_diff.py policy.rego old
```

- policy_z3.py와 같은 폴더에서 실행한다. 두 번째 인자는 그 파일에서 증명한 식의 이름이다. 정책 패키지가 authz가 아니면 `--query`, OPA 1.0 이전 문법이면 `--v0`를 쓴다.
- 불일치가 0이어야 Z3 결과를 실제 정책에 적용한다. 수치와 문자열은 ATTRS에 넣은 값에서만 비교한 것이므로 그 범위를 결과에 적는다.
- rego_diff.py는 `data` 문서, 외부 조회, 시간에 의존하는 규칙을 다루지 않는다. 이런 정책은 원문을 그대로 OPA로 실행하고, 요구사항에서 따로 쓴 판정 함수와 전수 비교하는 스크립트를 새로 쓴다.
- 여러 사례를 한 쿼리로 평가할 때는 값을 먼저 변수에 묶는다. `with data.users as c.users`처럼 `data`에서 온 참조를 바로 넣으면 오류 없이 모두 거부로 나올 수 있다. 허용 건수가 0이 아닌지 확인한다.

```
[r | c := data.cases[_]; i := c.input; u := c.users
     r := data.authz.allow with input as i with data.users as u]
```
- `not input.x`는 x가 false일 때뿐 아니라 없을 때도 성립한다. 거부 조건에 쓰면 조회 실패가 허용으로 이어질 수 있다.
- Cedar 정책이면 Z3로 옮기기 전에 Cedar의 `symcc` 분석을 먼저 검토한다. 이 템플릿에서는 시험하지 않았다.

## 아키텍처: Quint

```
bash $S/scripts/setup.sh architecture
Q=$T/node_modules/.bin/quint
$Q typecheck concurrency.qnt
$Q run concurrency.qnt --main=racy --invariant=noOversell --max-steps=10
$Q verify concurrency.qnt --main=atomic --invariant=noOversell --backend=tlc
```

- verify는 첫 실행에서 검증기를 내려받으므로 네트워크가 필요하다.
- run은 무작위 실행이다. 위반이 없어도 '범위 안에서 반례 없음'이다.
- verify의 기본 백엔드 Apalache는 단계 수가 제한된다. `--backend=tlc`는 유한한 모델의 모든 상태를 탐색한다. 어느 쪽이든 작업자 수 같은 상수의 범위를 적는다.
- 출력 끝의 `[ok]`나 `[violation]`과 그 원인을 읽는다. 'reached a deadlock'은 속성 위반이 아니라 다음 단계가 없다는 뜻이다. 정상 종료라면 stutter 액션을 둔다.
- 큰 모델은 한 번에 하나씩 검사한다. 동시에 돌리면 메모리나 포트가 모자라 결과 없이 끝날 수 있다. `[ok]`나 `[violation]`이 없으면 판정 불가다.
- 교과서의 Raft나 2PC를 재현하지 말고, 대상 코드와 문서에 있는 동작을 옮긴다. 액션마다 근거가 되는 코드나 문장을 적는다.
- 코드에서 여러 단계인 일을 한 액션으로 합치면 경쟁 상태가 사라진다.
- 메시지 유실, 중복, 재시도, 프로세스 중단은 별도 액션으로 넣는다.
- 저장소에 이미 TLA+ 명세가 있으면 옮기지 말고 TLC로 그대로 검사한다.

## 권한 관계: Alloy

```
bash $S/scripts/setup.sh relations
java -jar $T/alloy.jar exec -f -o out relations.als
```

- check의 SAT는 반례 있음, UNSAT는 지정한 범위 안에서 반례 없음이다. run은 반대로 SAT가 사례 있음이다.
- 반례 내용은 out 폴더의 파일에 있다.
- 역할 상속, 그룹 중첩, 위임처럼 관계의 깊이가 문제일 때 쓴다. 평면적인 조건은 Z3가 낫다.

## 알고리즘

```
bash $S/scripts/setup.sh algorithm
python3 property_test.py
crosshair check --analysis_kind=PEP316 target.py
```

- 코드가 있으면 그 언어의 속성 기반 테스트로 실제 코드를 시험한다. Kotlin과 Java는 Kotest나 jqwik, TypeScript는 fast-check가 있다.
- 순서: 속성 기반 테스트, 필요하면 Dafny.

```
bash $S/scripts/setup.sh proof
$T/dafny/dafny verify search.dfy
```

- Dafny가 증명하는 것은 Dafny로 다시 쓴 코드다. 운영 코드와의 대응은 따로 확인한다.
- requires가 너무 강하거나 ensures가 너무 약하지 않은지 원문과 대조한다. assume이나 axiom을 남기지 않는다.

## Lean과 Rocq

기본으로 쓰지 않는다. 기존 증명이 있거나 사용자가 요청할 때만 쓴다. Coq의 현재 이름은 Rocq다. Lean은 설치 용량이 크다(압축을 풀면 3GB 이상).
