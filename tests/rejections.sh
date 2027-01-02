# A nonzero exit alone might mean the checker never ran. Match the evidence
# from each pinned fixture without depending on the entire diagnostic.
confirmed_rejection() {
  local checker="$1" status=0
  shift
  "$@" >out.txt 2>&1 || status=$?
  case "$checker:$status" in
    opa:1)
      # Three attributes, each true, false, or absent.
      grep -Eq '^27 cases compared, mismatches: ([1-9]|1[0-9]|2[0-7])$' out.txt ;;
    model:2|query:2)
      grep -Eq "^Incomplete comparison at case [1-9][0-9]*: $checker did not return a Boolean literal[.]$" out.txt &&
        ! grep -Fq 'cases compared' out.txt ;;
    python:1)
      grep -Fq 'raise AssertionError("search disagrees with membership")' out.txt &&
        grep -Fxq 'AssertionError: search disagrees with membership' out.txt &&
        ! grep -Fq 'no counterexample' out.txt ;;
    stalled:1)
      grep -Fxq 'Error: Invariant q_inv is violated.' out.txt &&
        grep -Fxq 'phase = 0' out.txt && grep -Fxq 'phase = 1' out.txt &&
        grep -Fq '[violation]' out.txt ;;
    oversell:1)
      # The three workers appear on one line per state. Never sum sales across states.
      grep -Fxq 'Error: Invariant q_inv is violated.' out.txt &&
        grep -Fq '[violation]' out.txt &&
        awk '/racy_stock_pc = / {
          sold = (/w1 [|]-> "sold"/) + (/w2 [|]-> "sold"/) + (/w3 [|]-> "sold"/)
          if (sold >= 2) found = 1
        } END { exit !found }' out.txt ;;
    sale:1)
      grep -Fxq 'Error: Invariant q_inv is violated.' out.txt &&
        grep -Eq 'atomic_stock_pc = .*"sold"' out.txt &&
        grep -Fq '[violation]' out.txt ;;
    dafny:4)
      grep -Eq 'bad[.]dfy[(][0-9]+,[0-9]+[)]: Error: cannot prove termination' out.txt &&
        grep -Eq 'program verifier finished with [0-9]+ verified, 1 error$' out.txt ;;
    *) return 1 ;;
  esac
}

expect_rejection() {
  local label="$1"
  shift
  if ! confirmed_rejection "$@"; then
    cat out.txt >&2
    bad "$label"
  fi
  ok "$label"
}

# The comparator prints its summary before it finishes reporting missing values.
confirmed_opa_agreement() {
  "$@" >out.txt && grep -Fxq '27 cases compared, mismatches: 0' out.txt
}

confirmed_stock_safety() {
  "$@" >out.txt 2>&1 &&
    grep -Fxq 'Model checking completed. No error has been found.' out.txt &&
    grep -Fq '[ok] No violation found' out.txt
}

# Replay just the relevant lines without starting a JVM for each control.
stock_report() {
  local status=$1
  shift
  printf '%s\n' "$@"
  return "$status"
}

# Negative controls: the same exit code can also indicate a tool failure.
check_failure_modes() {
  local violation='Error: Invariant q_inv is violated.' one='racy_stock_pc = [w1 |-> "sold"]'
  local two='racy_stock_pc = [w3 |-> "sold", w1 |-> "sold"]'
  local done='Model checking completed. No error has been found.'
  if confirmed_rejection oversell stock_report 1 '[violation]' ||
     confirmed_rejection oversell stock_report 1 'Other error' "$two" '[violation]' ||
     confirmed_rejection oversell stock_report 1 "$violation" "$one" "$one" '[violation]' ||
     confirmed_rejection oversell stock_report 124 "$violation" "$two" '[violation]' ||
     confirmed_stock_safety stock_report 0 '[ok] No violation found' ||
     confirmed_stock_safety stock_report 2 "$done" '[ok] No violation found'; then
    bad 'Quint: incomplete or failed stock checks must not pass'
  fi
  ok 'Quint: reject incomplete and failed stock checks'

  if confirmed_opa_agreement bash -c 'echo "27 cases compared, mismatches: 0"; exit 2' ||
     confirmed_opa_agreement echo '26 cases compared, mismatches: 0'; then
    bad 'OPA: a failed or incomplete comparison must not count as agreement'
  fi
  if confirmed_rejection stalled bash -c 'echo "Error: Invariant q_inv is violated."; echo "[violation]"; exit 1' ||
     confirmed_rejection opa bash -c 'echo "OPA failed."; exit 1' ||
     confirmed_rejection opa bash -c 'echo "26 cases compared, mismatches: 8"; exit 1' ||
     confirmed_rejection opa bash -c 'echo "27 cases compared, mismatches: 0"; exit 1' ||
     confirmed_rejection python bash -c 'echo "RuntimeError: fixture"; exit 1' ||
     confirmed_rejection python bash -c 'echo "AssertionError"; exit 1' ||
     confirmed_rejection dafny bash -c 'echo "bad.dfy(7,2): Error: assertion might not hold"; exit 4' ||
     confirmed_rejection sale bash -c 'echo "[violation] reached a deadlock"; exit 1' ||
     confirmed_rejection sale bash -c 'echo "Error: Invariant q_inv is violated."; echo "[violation]"; exit 1' ||
     confirmed_rejection dafny bash -c 'exit 124' ||
     confirmed_rejection opa ./nonexistent-checker ||
     confirmed_rejection opa true; then
    bad 'Unexpected outcomes must not count as a counterexample'
  fi
  ok 'Negative controls: distinguish checker errors from counterexamples'
}
