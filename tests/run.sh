#!/usr/bin/env bash
# Checks that each template accepts a correct design and rejects a broken one.
# Usage: tests/run.sh          basic checks (Python, network)
#        tests/run.sh --all    also Quint, Alloy, Dafny (Java, Node.js, network)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; S="$ROOT/skills/software-design-critique"
export SDC_TOOLS="${SDC_TOOLS:-$HOME/.software-design-critique}"
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
# Copy the inputs for this mode, not local files or Python's __pycache__.
stage_assets() {
  local src="$1" dest="$2"
  cp "$src"/{policy_z3.py,policy.rego,rego_diff.py,property_test.py,trace_quota.json} "$dest" || return 1
  if [ "${3:-}" = --all ]; then
    cp "$src"/{concurrency.qnt,relations.als,search.dfy} "$dest"
  fi
}
stage_assets "$S/assets" "$W" "${1:-}"
cd "$W"
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; exit 1; }
has() { grep -qF -- "$2" <<<"$1" || { echo "$1"; bad "$3"; }; ok "$3"; }
source "$ROOT/tests/rejections.sh"
check_failure_modes

# Exercise the same copy step without touching the original templates.
mkdir -p fixture/__pycache__ staged
stage_assets "$S/assets" fixture "${1:-}"
stage_assets fixture staged "${1:-}"
[ ! -e staged/__pycache__ ] || bad 'Copied a Python cache'
cmp property_test.py staged/property_test.py
mv fixture/property_test.py held-back.py
if stage_assets fixture staged "${1:-}" 2>/dev/null; then
  bad 'A missing template passed staging'
fi
ok 'Staging: ignore caches but require the templates'

# Check the simple path operands without evaluating or downloading anything from the guide.
python3 - "$S/references/tools.md" <<'PY'
import shlex, sys
from pathlib import Path

seen = set()
for line in Path(sys.argv[1]).read_text(encoding="utf-8").splitlines():
    for token in ("$S/scripts/setup.sh", "$Q", "$T/alloy.jar", "$T/dafny/dafny"):
        if token not in line or not line.startswith(("bash ", "java -jar ", "$", '"$')):
            continue
        seen.add(token)
        for path in ("folder/tool", "work folder/tool"):
            if path not in shlex.split(line.replace(token, path)):
                sys.exit(f"Split path in tool guide: {line}")
if len(seen) != 4:
    sys.exit("Missing a tool path example")
PY
ok 'Guide: tool paths remain single arguments'

# Record pip arguments without touching a real interpreter or package index.
mkdir stub
cat > stub/python3 <<'SH'
#!/bin/sh
echo "$*" >> calls.txt
echo 'fixture: pip refused installation' >&2
exit 17
SH
chmod +x stub/python3
status=0
PATH="$W/stub:$PATH" bash "$S/scripts/setup.sh" policy >out.txt 2>err.txt || status=$?
[ "$status" = 17 ] && grep -Fxq 'fixture: pip refused installation' err.txt || bad 'Lost the original pip error'
[ "$(wc -l < calls.txt)" -eq 1 ] && ! grep -q -- '--break-system-packages' calls.txt || bad 'Changed pip policy or retried installation'
if grep -q '^Ready:' out.txt; then bad 'Failed setup reported success'; fi
ok 'Setup: respect pip policy and report the first failure'

bash "$S/scripts/setup.sh" policy rego algorithm >/dev/null
o="$(python3 policy_z3.py)"
grep -Fxq 'new: is any request allowed? | yes' <<<"$o" || { echo "$o"; bad 'Z3: no witness for the new policy'; }
ok 'Z3: the new policy allows a request'
has "$o" 'old: deny suspended accounts | counterexample' 'Z3: finds a counterexample in the broken policy'
has "$o" 'new: deny suspended accounts | holds in the model' 'Z3: the fixed policy holds'
grep -Fxq 'new: deny when suspension is unknown | holds in the model' <<<"$o" || { echo "$o"; bad 'Z3: expected denial when suspension is unknown'; }
ok 'Z3: the new policy denies requests when suspension is unknown'
confirmed_opa_agreement python3 rego_diff.py policy.rego old || { cat out.txt >&2; bad 'OPA: expected all 27 cases to agree'; }
ok 'OPA: the model matches the policy'
expect_rejection 'OPA: a different policy is reported as a mismatch' opa python3 rego_diff.py policy.rego new
# Adapt only the temporary copies. Both comparisons used to exit 0.
echo "partial = Or(old, Bool('unbound'))" >> policy_z3.py
printf '\ndefault count := 0\ncount := 1 if allow\n' >> policy.rego
expect_rejection 'OPA: a symbolic result is incomplete' model python3 rego_diff.py policy.rego partial
expect_rejection 'OPA: numeric results are not Booleans' query python3 rego_diff.py policy.rego old --query data.authz.count
# No scalar can also be a parent object. Check both orders before invoking OPA.
for child in preview.enabled preview.options.enabled; do
  for pair in "'preview', '$child'" "'$child', 'preview'"; do
    sed -e "s/^ATTRS = .*/ATTRS = {k: [True, False] for k in ($pair)}/" -e '/^old =/,$d' "$S/assets/policy_z3.py" > policy_z3.py
    echo "flag = true('preview')" >> policy_z3.py
    status=0
    OPA="$W/no-opa" python3 -B rego_diff.py policy.rego flag >out.txt 2>&1 || status=$?
    [ "$status" = 2 ] && grep -Fq "Incomplete comparison: preview is a scalar and a parent of $child." out.txt || bad 'Expected a path conflict before OPA'
    if grep -Eq 'Traceback|cases compared|leads to an allow' out.txt; then bad 'Unexpected verdict on conflicting paths'; fi
  done
done
ok 'OPA: a scalar parent conflicts with a nested path in either order'

sed -e "s/^ATTRS = .*/ATTRS = {k: [True, False] for k in ('preview', 'preview2.enabled', 'preview2.verbose')}/" -e '/^old =/,$d' "$S/assets/policy_z3.py" > policy_z3.py
echo "flag = true('preview2.enabled')" >> policy_z3.py
cat > preview.rego <<'REGO'
package preview
default flag := false
flag if input.preview2.enabled
REGO
o="$(python3 -B rego_diff.py preview.rego flag --query data.preview.flag)"
has "$o" '27 cases compared, mismatches: 0' 'OPA: similar names and sibling paths still work'

# A literal question mark in a Boolean key must not turn it into another key's presence bit.
cat > labels.rego <<'REGO'
package inventory
default by_flag := false
default by_presence := false
by_flag if input["stock?"]
by_presence if { is_boolean(input["stock?"]); is_number(input.stock) }
REGO
for attrs in "'stock': [0, 3], 'stock?': [True, False]" "'stock?': [True, False], 'stock': [0, 3]"; do
  sed -e "s/^ATTRS = .*/ATTRS = {$attrs}/" -e '/^old =/,$d' "$S/assets/policy_z3.py" > policy_z3.py
  echo "marked = true('stock?')" >> policy_z3.py
  python3 -B - <<'PY'
from policy_z3 import K, marked
from z3 import Solver, Not, sat
s = Solver()
s.add(marked, Not(K['stock']))
if s.check() != sat:
    raise SystemExit('The flag must be able to hold when stock is missing')
PY
  o="$(python3 -B rego_diff.py labels.rego marked --query data.inventory.by_flag)"
  grep -Fxq '9 cases compared, mismatches: 0' <<<"$o" || bad 'Boolean flag did not match'
  status=0
  python3 -B rego_diff.py labels.rego marked --query data.inventory.by_presence >out.txt || status=$?
  [ "$status" = 1 ] && grep -Fxq '9 cases compared, mismatches: 3' out.txt || bad 'Quantity presence matched the flag'
done
ok 'Z3 and OPA: literal flag names stay independent of presence in either order'

# Missing values must not inherit the first sample. Only the temporary model changes.
cat > inventory.rego <<'REGO'
package inventory
default reorder := false
reorder if input.stock.quantity >= 1
REGO
for samples in '0, 1' '1, 0'; do
  cat > policy_z3.py <<PY
from z3 import *
path = 'stock.quantity'
ATTRS = {path: [$samples]}
K, V = {path: Bool('present')}, {path: Int('quantity')}
threshold = V[path] >= 1
guarded = And(K[path], threshold)
defaulted = If(K[path], V[path], 0) >= 1
PY
  compare_stock() { python3 -B rego_diff.py inventory.rego "$1" --query data.inventory.reorder; }
  expect_rejection "OPA: missing quantity stays symbolic ($samples)" model compare_stock threshold
  grep -Fq 'Incomplete comparison at case 3:' out.txt || bad 'Expected only the missing quantity to be incomplete'
  for rule in guarded defaulted; do
    o="$(compare_stock "$rule")"
    has "$o" '3 cases compared, mismatches: 0' "OPA: $rule quantity agrees ($samples)"
  done
done
# A fractional quantity cannot be represented by an integer term. The template
# must also diagnose it when it appears first, before a sort has been selected.
reject_fraction() {
  local status=0
  compare_stock guarded >out.txt 2>&1 || status=$?
  [ "$status" = 2 ] && grep -Fq 'Incomplete comparison' out.txt && grep -Fq 'stock.quantity' out.txt || bad 'Invalid quantity was not reported'
  if grep -Eq 'Traceback|cases compared' out.txt; then bad 'Invalid quantity yielded a verdict or traceback'; fi
}
for samples in '0, 0.5, 1' '0.5, 0, 1' '0, 1, 0.5' '1, 0.5, 0' '0.5, 1, 0' '1, 0, 0.5'; do
  sed -e "s/^ATTRS = .*/ATTRS = {'stock.quantity': [$samples]}/" -e '/^old =/,$d' "$S/assets/policy_z3.py" > policy_z3.py
  echo "guarded = And(K['stock.quantity'], V['stock.quantity'] > 0)" >> policy_z3.py
  reject_fraction
done
ok 'OPA: unsupported samples never select the inferred sort'

cat > policy_z3.py <<'PY'
from z3 import *
path = 'stock.quantity'
ATTRS = {path: [0, 0.5, 1]}
K, V = {path: Bool('present')}, {path: Int('quantity')}
guarded = And(K[path], V[path] > 0)
PY
reject_fraction
ok 'OPA: an explicit integer term cannot discard a fraction'
sed "s/Int('quantity')/Real('quantity')/" policy_z3.py > real.py
mv real.py policy_z3.py
status=0
compare_stock guarded >out.txt 2>&1 || status=$?
[ "$status" = 1 ] && grep -Fxq '4 cases compared, mismatches: 1' out.txt || bad 'Real quantity did not expose the mismatch'
ok 'OPA: real quantity exposes the difference at 0.5'
# The six characters \u{41} are a separate sample from A, not an escape.
cat > shipping.rego <<'REGO'
package shipping
default express := false
express if input.dest.zone in {"east", "", "서울", "😀", "\"x\"", "A"}
REGO
cat > policy_z3.py <<'PY'
from z3 import *
path = 'dest.zone'
ATTRS = {path: ['east', 'west', '', '서울', '😀', '"x"', r'\u{41}', 'A']}
K, V = {path: Bool('present')}, {path: String('zone')}
express = And(K[path], Or([V[path] == v for v in ['east', '', '서울', '😀', '"x"', 'A']]))
opposite = Not(express)
PY
compare_zone() { python3 -B rego_diff.py shipping.rego "$1" --query data.shipping.express; }
o="$(compare_zone express)"
has "$o" '9 cases compared, mismatches: 0' 'OPA: nested text stays literal and absent differs from empty'
status=0
compare_zone opposite >out.txt 2>&1 || status=$?
[ "$status" = 1 ] && grep -Fxq '9 cases compared, mismatches: 9' out.txt || bad 'Expected nine string mismatches'
ok 'OPA: the opposite string rule disagrees on every case'
echo "ATTRS[path] = ['east', '\U00030000']" >> policy_z3.py
status=0
compare_zone express >out.txt 2>&1 || status=$?
[ "$status" = 2 ] && grep -Fxq 'Incomplete comparison at case 2: string outside the supported Unicode range.' out.txt || bad 'Unsupported text was not reported'
ok 'OPA: stop on a string outside the solver alphabet'

o="$(python3 property_test.py)"
[ "$o" = 'no counterexample found (configured max_examples=1000)' ] || bad "Unexpected property report: $o"
ok 'Property tests: report the configured budget, not a count'
# The strategy runs out of inputs before it can reach the smaller budget.
sed -e 's/^@given.*/@given(st.just([0]), st.sampled_from([0, 1]))/' \
    -e 's/^MAX_EXAMPLES = 1000$/MAX_EXAMPLES = 17/' property_test.py > finite.py
o="$(python3 finite.py)"
[ "$o" = 'no counterexample found (configured max_examples=17)' ] || bad "Unexpected finite report: $o"
ok 'Property tests: a two-key search reports its own budget'
sed 's/lo = m + 1/lo = m + 2/' property_test.py > mutant.py
expect_rejection 'Property tests: the mutant is caught' python python3 mutant.py
for mode in -O -OO; do
  o="$(python3 "$mode" finite.py)"
  [ "$o" = 'no counterexample found (configured max_examples=17)' ] || bad "Unexpected $mode report: $o"
  expect_rejection "Property tests: $mode still catches the mutant" python python3 "$mode" mutant.py
done
o="$(python3 "$S/scripts/trace.py" trace_quota.json out.svg)"
has "$o" 'Original (limit 10) | first diverging step: 3' 'Diagram: finds the diverging step'
python3 -c 'import xml.dom.minidom as m; m.parse("out.svg")'; ok 'Diagram: valid SVG'
python3 "$ROOT/tests/trace_values.py" "$S/scripts/trace.py"
ok 'Diagram: compare scalar values before formatting'
# A valid SVG and a correct text report do not guarantee the highlight exists.
sed 's/class="band"/class="lost"/' "$S/scripts/trace.py" > missing-band.py
for mode in -O -OO; do
  python3 "$mode" "$ROOT/tests/trace_values.py" "$S/scripts/trace.py"
  status=0
  python3 "$mode" "$ROOT/tests/trace_values.py" missing-band.py >out.txt 2>&1 || status=$?
  if [ "$status" != 1 ] || ! grep -Fxq 'AssertionError: Quota band count: expected 1, got 0' out.txt; then
    cat out.txt >&2
    bad "Diagram: $mode did not identify the missing band"
  fi
  ok "Diagram: $mode rejects a missing divergence band"
done

[ "${1:-}" = --all ] || exit 0
bash "$S/scripts/setup.sh" architecture relations proof >/dev/null
Q="$SDC_TOOLS/node_modules/.bin/quint"
# A model that never sells also satisfies noOversell. Require a sale first.
expect_rejection 'Quint: the atomic model can sell' sale "$Q" verify concurrency.qnt --main=atomic --invariant=neverSold --backend=tlc
expect_rejection 'Quint: finds the race condition' oversell "$Q" verify concurrency.qnt --main=racy --invariant=noOversell --backend=tlc
confirmed_stock_safety "$Q" verify concurrency.qnt --main=atomic --invariant=noOversell --backend=tlc ||
  { cat out.txt >&2; bad 'Quint: expected a completed atomic check'; }
ok 'Quint: the atomic design holds'
# Run the guide's model so the warning stays tied to the pinned adapter.
sed -n '/^module progress {$/,/^}$/p' "$S/references/tools.md" > progress.qnt
"$Q" typecheck progress.qnt
verify_phase() { "$Q" verify "$1" --main=progress --invariant="$2" --backend=tlc; }
o="$(verify_phase progress.qnt safe 2>&1)" || { echo "$o"; bad 'Quint: check the deadlock flag'; }
has "$o" '[ok]' 'Quint: the stalled model still satisfies the safety bound'
expect_rejection 'Quint: the work guard exposes the stall' stalled verify_phase progress.qnt notStuck
sed "s/action step = \(.*\)/action step = any { \1, phase' = phase }/" progress.qnt > idle.qnt
grep -Fq "phase' = phase }" idle.qnt || bad 'Quint: missing idle action'
expect_rejection 'Quint: idle is not work' stalled verify_phase idle.qnt notStuck
sed 's/phase < 1/phase < 2/' progress.qnt > finish.qnt
o="$(verify_phase finish.qnt notStuck 2>&1)" || { echo "$o"; bad 'Quint: unexpected stall'; }
has "$o" '[ok]' 'Quint: the corrected guard allows work until termination'
o="$(java -jar "$SDC_TOOLS/alloy.jar" exec -f -o out relations.als 2>&1)"
grep -Eq 'run +reachable +.*[[:space:]]SAT[[:space:]]*$' <<<"$o" || { echo "$o"; bad 'Alloy: no witness for reachable'; }
ok 'Alloy: the fixed rule allows a user'
grep -Eq 'check +directOnly +.*[[:space:]]SAT[[:space:]]*$' <<<"$o" || { echo "$o"; bad 'Alloy: no counterexample to directOnly'; }
ok 'Alloy: a user can inherit Admin without direct assignment'
grep -E 'check +v1 .*[^N]SAT' <<<"$o" >/dev/null && ok 'Alloy: finds a counterexample to the broken rule' || { echo "$o"; bad 'Alloy v1'; }
grep -E 'check +v2 .*UNSAT' <<<"$o" >/dev/null && ok 'Alloy: the fixed rule holds within scope' || { echo "$o"; bad 'Alloy v2'; }
"$SDC_TOOLS/dafny/dafny" verify search.dfy >/dev/null; ok 'Dafny: binary search is proved'
sed 's/lo := m + 1/lo := m/' search.dfy > bad.dfy
expect_rejection 'Dafny: broken code is rejected' dafny "$SDC_TOOLS/dafny/dafny" verify bad.dfy
