#!/usr/bin/env bash
# 템플릿이 정상 설계는 통과시키고 깨진 설계는 잡아내는지 확인한다.
# 사용법: tests/run.sh          기본 검사 (Python, 네트워크)
#         tests/run.sh --all    Quint, Alloy, Dafny 포함 (Java, Node.js, 네트워크)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; S="$ROOT/skills/software-design-critique"
export SDC_TOOLS="${SDC_TOOLS:-$HOME/.software-design-critique}"
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT; cp "$S"/assets/* "$W"; cd "$W"
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; exit 1; }
has() { grep -qF -- "$2" <<<"$1" || { echo "$1"; bad "$3"; }; ok "$3"; }
fails() { local n="$1"; shift; if "$@" >out.txt 2>&1; then cat out.txt; bad "$n"; fi; ok "$n"; }

bash "$S/scripts/setup.sh" policy rego algorithm >/dev/null
o="$(python3 policy_z3.py)"
has "$o" 'old: 정지 계정은 거부 | 반례' 'Z3: 깨진 정책의 반례를 찾는다'
has "$o" 'new: 정지 계정은 거부 | 모델 안에서 성립' 'Z3: 고친 정책은 성립한다'
has "$(python3 rego_diff.py policy.rego old)" '불일치 0' 'OPA: 모델과 정책이 일치한다'
fails 'OPA: 다른 정책이면 불일치로 끝난다' python3 rego_diff.py policy.rego new
python3 property_test.py >/dev/null; ok '속성 기반 테스트: 정상 구현은 통과한다'
sed 's/lo = m + 1/lo = m + 2/' property_test.py > mutant.py
fails '속성 기반 테스트: 변이를 잡아낸다' python3 mutant.py
o="$(python3 "$S/scripts/trace.py" trace_quota.json out.svg)"
has "$o" '원안 (한도 10) | 값이 처음 갈라지는 단계: 3' '그림: 갈라지는 단계를 찾는다'
python3 -c 'import xml.dom.minidom as m; m.parse("out.svg")'; ok '그림: 올바른 SVG다'

[ "${1:-}" = --all ] || exit 0
bash "$S/scripts/setup.sh" architecture relations proof >/dev/null
Q="$SDC_TOOLS/node_modules/.bin/quint"
has "$("$Q" verify concurrency.qnt --main=racy --invariant=noOversell --backend=tlc 2>&1 || true)" '[violation]' 'Quint: 경쟁 상태를 찾는다'
has "$("$Q" verify concurrency.qnt --main=atomic --invariant=noOversell --backend=tlc 2>&1 || true)" '[ok]' 'Quint: 원자적 설계는 성립한다'
o="$(java -jar "$SDC_TOOLS/alloy.jar" exec -f -o out relations.als 2>&1)"
grep -E 'check +v1 .*[^N]SAT' <<<"$o" >/dev/null && ok 'Alloy: 깨진 규칙의 반례를 찾는다' || { echo "$o"; bad 'Alloy v1'; }
grep -E 'check +v2 .*UNSAT' <<<"$o" >/dev/null && ok 'Alloy: 고친 규칙은 범위 안에서 성립한다' || { echo "$o"; bad 'Alloy v2'; }
"$SDC_TOOLS/dafny/dafny" verify search.dfy >/dev/null; ok 'Dafny: 이진 탐색이 증명된다'
sed 's/lo := m + 1/lo := m/' search.dfy > bad.dfy
fails 'Dafny: 잘못된 코드는 거부한다' "$SDC_TOOLS/dafny/dafny" verify bad.dfy
