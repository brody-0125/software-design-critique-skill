# Using the tools

Set `S` to the absolute path of the folder containing `SKILL.md`. For example, from the repository root, run the following in Bash. If you use a custom tools directory, export `SDC_TOOLS` first so setup and the examples use the same location.

```bash
S="$PWD/skills/software-design-critique"
T="${SDC_TOOLS:-$HOME/.software-design-critique}"
```

Keep these variables in the same shell when you switch to your working folder. Copy the templates you need there before editing them.

The `policy`, `rego` and `algorithm` targets install Python packages with `python3 -m pip`. Changing `SDC_TOOLS` does not redirect pip. Create a virtual environment once and activate it in each shell you use for setup and verification:

```bash
python3 -m venv "$HOME/.venvs/software-design-critique"
. "$HOME/.venvs/software-design-critique/bin/activate"
```

If pip fails, setup stops and prints the error. Check that the intended environment is active before retrying.

## Running checks

- Give every check a time limit, for example `timeout 300`. If it runs out, shrink the model and report the smaller bounds instead of repeating the same run.
- Stop only processes you started, by their process ID. Do not stop processes by name; others may be running the same tool.

## Policies: Z3

```
bash "$S/scripts/setup.sh" policy
python3 policy_z3.py
```

- Give each attribute in `ATTRS` a nonempty list of one type: Python booleans, integers or strings. The template checks every sample before inferring the sort. The comparator also requires integer samples for an explicitly declared Z3 `Int`. It exits 2 instead of truncating a fraction. For fractional quantities, declare a `Real` term explicitly if that matches the policy.
- Translate rules with `true`, `isnt`, and `eq`. They keep a missing value distinct from false. In a counterexample, `present.stock` tells you whether the field exists; `value.stock` is its value. Keep the original paths in `ATTRS`, `V` and `K`.
- Guard numeric comparisons with presence, for example `And(K['quantity'], V['quantity'] >= 1)`. If the policy specifies a default of zero, model it explicitly with `If(K['quantity'], V['quantity'], 0)`. The comparator leaves absent values symbolic. If the decision still depends on one, the comparison is incomplete; changing the sample order cannot supply a default.
- If integer overflow matters, use BitVec instead of Int. On BitVec, `<` is a signed comparison; use ULT for unsigned.
- String regular expressions, nonlinear arithmetic, and quantifiers often end up undetermined. Reduce them to enumerations or finite cases.

## Policies: comparing against Rego

```
bash "$S/scripts/setup.sh" rego
python3 rego_diff.py policy.rego old
```

- Run it in the same folder as policy_z3.py. The second argument is the name of the formula you proved in that file. Use `--query` if the policy package is not authz, and `--v0` for syntax older than OPA 1.0.
- Use one scalar per leaf in `ATTRS`. The comparator stops before calling OPA (exit code 2) if a path is also a parent, such as `preview` and `preview.enabled`. Compare those input shapes separately. Siblings such as `preview.enabled` and `preview.verbose` can share a parent.
- Apply the Z3 result to the real policy only when the command exits 0 and reports 0 mismatches. If a model result remains symbolic or the OPA query returns a non-Boolean value, the comparison stops at the first such case (numbered from 1) with exit code 2. Check the model bindings and query path before trying again. Numbers and strings are compared only at the values listed in ATTRS, so report that range with the result.
- The comparator treats string samples in `ATTRS` as literal text. For example, `r"\u{41}"` differs from `"A"`. Z3 can interpret escape sequences in model constants too. To match a literal backslash in a Python string `s`, use `StringVal(s.replace('\\', r'\u{5c}'))` when writing the formula. The comparator stops with exit code 2 for surrogate code points or values above U+2FFFF in string samples.
- rego_diff.py does not handle `data` documents, external lookups, or time-dependent rules. For such policies, run the original in OPA unchanged, and write a script that compares it exhaustively with a decision function written separately from the requirements.
- When you evaluate many cases in one query, bind the values to variables first. Passing a reference that comes from `data` directly, as in `with data.users as c.users`, can silently turn every result into a denial. Check that the number of allowed cases is not 0.

  ```
  [r | c := data.cases[_]; i := c.input; u := c.users
       r := data.authz.allow with input as i with data.users as u]
  ```

- `not input.x` holds when x is missing as well as when it is false. Used in a deny condition, it can turn a failed lookup into an allow.
- For Cedar policies, consider Cedar's own `symcc` analysis before translating to Z3. It has not been tested with these templates.

### Empty parent objects

With `ATTRS = {'preview.enabled': [True, False]}`, the comparator sends three inputs: the flag set to true, the flag set to false, and `{}`. It builds a parent object only when at least one of its leaves is present. It never sends `{"preview": {}}`.

If your input format permits both shapes, check whether your rule distinguishes them. Run this example in a fresh scratch directory with `$T` set to the tools folder:

```bash
cat > preview.rego <<'REGO'
package preview
default highlight := false
highlight if input.preview.enabled == true
highlight if input.preview == {}
REGO
for input in '{}' '{"preview": {}}' '{"preview": {"enabled": true}}'; do
  echo "$input" | "$T/opa" eval --stdin-input -f raw -d preview.rego data.preview.highlight
done
```

OPA returns `false`, `true`, then `true`. The model `eq('preview.enabled', True)` returns false for both missing flags and true for the last input. It agrees on all three generated cases but disagrees on the empty parent. Remove the last rule and rerun the loop: the empty parent now returns false too.

If the rule depends on the parent, report that limit and compare the parent shapes separately. Adding `preview` as a scalar alongside its child cannot represent an empty object.

## Architecture: Quint

```
bash "$S/scripts/setup.sh" architecture
Q="$T/node_modules/.bin/quint"
"$Q" typecheck concurrency.qnt
"$Q" run concurrency.qnt --main=racy --invariant=noOversell --max-steps=10
"$Q" verify concurrency.qnt --main=atomic --invariant=noOversell --backend=tlc
```

- The first `verify` downloads the checker, so it needs network access.
- `run` executes randomly. No violation still means only "No counterexample within bounds".
- The default `verify` backend, Apalache, limits the number of steps. `--backend=tlc` explores every state of a finite model. Either way, report the bounds on constants such as the number of workers.
- Quint 0.35.1 passes `-deadlock` to TLC, which **disables** deadlock checking. An `[ok]` result above covers `noOversell`, not whether a worker can proceed. Recheck the flag when upgrading Quint.
- If a checker reports a deadlock, no next step is enabled. Decide whether the state is an intended stop before adding a self-loop. An unconditional stutter can hide a stall.
- Check large models one at a time. In parallel they can run out of memory or ports and end without a result. With neither `[ok]` nor `[violation]`, the result is undetermined.
- Do not reproduce textbook Raft or 2PC. Model the behavior in the code and documents under review, and note the code or sentence behind each action.
- Merging work that takes several steps in the code into one action hides race conditions.
- Model message loss, duplication, retries, and process crashes as separate actions.
- If the repository already has a TLA+ specification, check it with TLC as it is instead of translating it.

### Can a nonterminal state get stuck?

Save this as `progress.qnt`. Only phase 2 is terminal. The only work action increments the phase, so its guard tells us exactly when work is possible.

```quint
module progress {
  var phase: int
  action init = phase' = 0
  val canAdvance = phase < 1
  action step = all { canAdvance, phase' = phase + 1 }
  val safe = phase <= 2
  val notStuck = phase == 2 or canAdvance
}
```

```sh
"$Q" typecheck progress.qnt
"$Q" verify progress.qnt --main=progress --invariant=safe --backend=tlc
"$Q" verify progress.qnt --main=progress --invariant=notStuck --backend=tlc
```

The first check of an invariant passes: neither 0 nor 1 exceeds 2. The second reports a violation at 1: the system has not finished, but it cannot advance. Allowing an idle step would not change that result. Change `phase < 1` to `phase < 2` and rerun both checks. Now the system can reach phase 2 and both invariants hold.

For multiple work actions, check that the state is terminal or at least one work action is enabled. Include all preconditions and exclude idle steps. This checks whether work is possible, not whether a scheduler will choose it or the system will eventually finish.

## Permission relationships: Alloy

```
bash "$S/scripts/setup.sh" relations
java -jar "$T/alloy.jar" exec -f -o out relations.als
```

- For `check`, SAT means there is a counterexample and UNSAT means there is none within the given scope. For `run`, SAT means an instance exists.
- The counterexamples are in the files under the out folder.
- Use it when the depth of relationships matters, as in role inheritance, nested groups, and delegation. Z3 is better for flat conditions.

## Algorithms

```
bash "$S/scripts/setup.sh" algorithm
python3 property_test.py
crosshair check --analysis_kind=PEP316 target.py
```

- If code exists, test the real code with property-based tests in its own language: Kotest or jqwik for Kotlin and Java, fast-check for TypeScript.
- In `property_test.py`, `max_examples` is a budget, not a count. Hypothesis can stop early when a strategy has no more inputs. Do not report the budget as the number of cases checked.
- Start with property-based tests, and move to Dafny only if needed.

```
bash "$S/scripts/setup.sh" proof
"$T/dafny/dafny" verify search.dfy
```

- Dafny proves the code as rewritten in Dafny. Check separately that it corresponds to the production code.
- Compare `requires` and `ensures` with the original requirements to make sure they are not too strong or too weak. Leave no `assume` or `axiom` behind.

## Lean and Rocq

Do not use these by default. Use them only when a proof already exists or the user asks. Rocq is the current name of Coq. Lean is a large install, over 3 GB unpacked.
