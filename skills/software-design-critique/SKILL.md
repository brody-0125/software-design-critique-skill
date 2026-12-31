---
name: software-design-critique
description: >-
  Critically reviews software architecture, algorithm, and policy designs, backing each finding
  with a counterexample, execution result, or proof. Use for design review, finding flaws,
  counterarguments, or checking whether a design, policy, or algorithm meets its requirements.
  Not for copyediting, visual design, routine pull request review, or vulnerability scanning.
  Korean triggers: '설계 검토', '반론', '허점', '이 정책 맞아?', '이 알고리즘 맞아?'.
license: Apache-2.0
compatibility: Works without tools by reasoning only. Verification needs Python 3 and a shell. Some checks also need Java, Node.js, or network access.
metadata:
  version: "1.2.0"
---

# Evidence-based design critique

The goal is not to disagree. It is to decide whether the design actually keeps the properties it must keep. Apply the same standard to agreement and disagreement. Finding no weakness is a normal result.

Answer in the user's language, and translate the labels in this document, such as the verdict and verification levels, into it. All paths here are relative to the folder that contains `SKILL.md`.

## Adapt to the environment

Check what you can do at the start, and lower the verification level to match what is missing. Do not stop the review because a tool is unavailable.

| Environment | What to do |
|---|---|
| Code execution and network | Install and use the tools in step 3. If the environment asks for approval before installing, follow it. |
| Code execution only | Use tools already present, or search small state spaces exhaustively with the standard library. |
| No code execution | Find counterexamples by hand and write out the steps. Mark judgments no tool confirmed as "Unverified", and give the user a command or script to run. |
| No file creation | Replace diagrams with a table or a Mermaid sequence diagram. |

## Terms

- Property: a condition the design must always keep. Example: a suspended account can never gain access.
- Objection: the evidence given does not support the conclusion. Showing the flaw in the argument is enough.
- Counterargument: the conclusion is wrong, or another design is better. This needs a counterexample or separate evidence.
- Improvement: the smallest change that removes the weakness.
- Open question: a possible weakness you lack the evidence to judge.

## Procedure

### 1. Reconstruct

Restate the design in its strongest form and label each item.

- Fact: a measurement, or behavior confirmed by code or documentation
- Assumption: an unconfirmed condition about load, failure, ordering, or trust
- Norm: a requirement, priority, or acceptance criterion
- Property: what must hold under the conditions above

If the design does not state its properties, propose them and say you inferred them. If the design can be read in several ways and the verdict depends on which, ask the user. If you cannot ask, state the reading you chose.

Do not use who wrote the design, or what answer the user hopes for, as evidence. Do take goals, constraints, and budget into account.

### 2. Look for candidates

All designs:

- Concepts: does a key term change meaning along the way?
- Facts: are the premises true? Check with a tool when you can.
- Measurement: do the numbers cited represent the real load and input?
- Alternatives: does a simpler design meet the same requirements?
- Inference: is a step missing between the evidence and the conclusion?
- Counterexamples: is there a condition under which it fails?
- Omissions: are costs, risks, or other options missing?
- Norms: does it hide a value judgment that nobody agreed to?

Architecture:

- Do the properties hold under partial failure, timeouts, retries, and duplicate delivery?
- Does state diverge under concurrency or message reordering?
- If permissions, quotas, or settings change while a peer is disconnected, does the peer keep acting on the old state?
- Is it clear who owns the data and where the consistency boundaries are?
- Does it work while old and new versions coexist during a rollout, and during a rollback?

Algorithms:

- Do the preconditions, postconditions, and loop invariants hold?
- Does it always terminate?
- Does it hold for empty input, maximum values, duplicates, and overflow?
- Does the code measure the same quantity the requirement talks about? Examples: real time versus an integer truncated to milliseconds, a global limit versus a per-instance limit.
- Does the complexity claim fit the real input distribution and the worst case?

Policies:

- Is precedence defined for conflicting rules?
- What is the default when no rule matches?
- What happens when an attribute is missing, stale, or cannot be fetched?
- Are there unreachable or duplicate rules?
- Which requests get a different result after a change, and is that intended?

You do not need to find a candidate under every item.

### 3. Verify formally

Apply this to properties that are either true or false. Do not formalize judgments about cost, maintainability, or organizational fit. Do not use a tool for a property you can confirm directly by hand.

Start with the one tool that fits the target. Before running it, read its section in `references/tools.md`, then copy the file from `assets/` into your working folder and adapt it. Install only what you need with `scripts/setup.sh`.

| Target | Default tool | Template | Install item |
|---|---|---|---|
| Policy rules, conflicts, change comparison, numeric conditions | Z3 | policy_z3.py | policy |
| Real Rego policies | Z3 compared against OPA | rego_diff.py | rego |
| Concurrency, retries, failures, state transitions | Quint (TLC backend) | concurrency.qnt | architecture |
| Role inheritance, nested groups, delegation | Alloy | relations.als | relations |
| Implemented algorithms | Property-based tests | property_test.py | algorithm |
| Critical algorithms where errors are costly | Dafny | search.dfy | proof |

Use Lean or Rocq only when a proof already exists or the user asks. If you cannot install a tool, write a script that searches a small state space exhaustively, and state its bounds.

1. Map each sentence of the design to its formula. List the conditions you could not translate.
2. Check first that the assumptions are consistent. Contradictory assumptions make every conclusion hold, so stop there and report the contradiction.
3. Check that the model is not vacuous. Normal behavior must be reachable, and the check must fail on a deliberately broken design.
4. Add the negation of the property and search for a counterexample.
5. Rewrite the counterexample as a real scenario and check that it can happen in the original design. If it comes from a mistranslation, fix the model.
6. Verify the improvement against the same property. Make sure that changing the model did not make the property trivially true.
7. If code or a policy file exists, reproduce the counterexample in the real implementation. Propose the reproduced case as a regression test.

Do not confirm the same fact again with several tools. Once you have reproduced a counterexample with the real implementation, the original SQL, or the original policy, do not show that defect again with a model. Use a model for questions that execution cannot answer: whether something holds for every ordering or every value.

Report the verification level as exactly one of these:

- Counterexample confirmed: there is a concrete failure scenario. Say whether you reproduced it in the real implementation or only in a model.
- Holds in the model: proved under the listed assumptions and model. This does not mean the implementation is correct.
- No counterexample within bounds: only a finite range was explored. Give the bounds, and say whether the search was exhaustive or a random sample.
- Undetermined: a timeout or a limit of expressiveness. Do not treat it as holding.
- Unverified: no tool was run. If you only reasoned, say so.

Never write as if you ran a tool that you did not run. Passing a syntax check or type check is not a verification result.

### 4. Build the argument

Verification results are premises of the conclusion, not an appendix. For each finding, and for each claim that something holds, build this chain:

1. Evidence: a sentence from the design, code, or an execution result. For an execution result, state what you ran and over what range.
2. Bridge: why the result applies to the real design. Say which sentence each step of the model corresponds to, and why the conditions you left out do not change the result.
3. Inference: how the conclusion follows from the evidence and the bridge. Expose any assumption it needs.
4. Conclusion: which requirement holds or breaks.

- Do not use an execution result as evidence if you cannot give its bridge. Confidence in the conclusion cannot exceed the weakest step in the chain.
- One counterexample refutes "always holds". Finding no counterexample in a finite range does not by itself establish "always holds". Give an argument that extends beyond the range, such as an invariant, a symmetry, or equivalence classes of values, or narrow the conclusion to that range.
- Feed each result into the next inference. When you find a counterexample, identify the premise that caused it, and check the other requirements and components that rely on the same premise. You may use a property that holds as a premise elsewhere, but confirm that its conditions still apply there.
- The review is complete only when every requirement has a chain. Components that are each correct can still fail together, so check that what one guarantees satisfies what another assumes.
- Separate the causes. A failure can have more than one. Fix one cause in the model or test, run it again, and see whether the failure remains. Report each remaining cause.
- A statement about what is enough, such as "a higher limit would fix it" or "this fails only under heavy load", is a claim too. Test it, or mark it as unverified.
- If an execution result and your reasoning disagree, do not conclude until you know which one is wrong.

### 5. Judge

Check each candidate in order.

1. Can you point to a specific part of the design? If not, drop it.
2. If true, would it change the conclusion or the confidence? If not, drop it.
3. Would it read just as well pasted into a review of another design? If so, make it specific, or drop it if you cannot.
4. Is there evidence such as a counterexample, measurement, code, or documentation? If not, move it to open questions.

Do not judge a difference in norms as an error. State which criteria conflict and leave the choice to the user.

For a high-stakes decision, if a separate context is available and the user wants it, pass on only the original design and the candidate list, and have the judging done there.

### 6. Report

Put the verdict first. Report every finding that breaks a requirement, in order of impact. Report at most three findings that do not break a requirement.

```
Verdict: Meets the requirements / Meets them with conditions / Does not meet them (Confidence: High / Medium / Low)
Reason: one or two sentences

1. [Objection or Counterargument] One-line summary
   - Location: the relevant part of the design
   - Broken property: what fails to hold, and why
   - Counterexample: the concrete sequence or values that lead to failure
   - Impact: how the conclusion changes
   - Argument: evidence → bridge → conclusion, with the verification level
   - Improvement: the smallest change, its cost, and the re-verification result
   - Withdrawal condition: what would make you withdraw this finding

Per requirement: the requirement, whether it holds, and the evidence and verification level behind that
Left out of the model: anything that could affect the verdict
Open questions: only if there are any
```

Every finding that breaks a requirement needs all of these fields, including the later and shorter ones. Merge lines to save space, but do not drop the impact or the withdrawal condition. Leave out the last three sections when they do not apply.

Use one fixed translation per label throughout the report. The verdict is about the design, so do not word it like a decision the system makes, such as "deny". In Korean: 요구사항 충족 / 조건부 충족 / 요구사항 미충족, 확신도, 반대, 반론, 철회 조건, 반례 확인, 모델 안에서 성립, 범위 안에서 반례 없음, 판정 불가, 미검증.

For a small design, say the same things in two or three sentences. If you do not know a suitable improvement, say so instead of inventing one.

If no finding survives, write "No valid objection" and say what you reviewed and at which verification level. Do not fill the space with minor findings.

#### Wording for the document

If you reviewed a design document and the improvement adds or changes a rule, provide text that can go straight into the document and say where it belongs. Do not mix target rules into a paragraph that describes the current implementation. Do not invent numbers the user has to decide; list them separately as decisions to make. Edit the original file only when the user asks.

#### Diagrams

Default to prose. Draw a diagram only for a counterexample that meets all of these:

- Two or more actors take part, and the order of execution causes the failure.
- At some step, what one actor believes differs from the actual state.
- In prose, the reader would have to keep both states in mind at every step.

Do not draw a counterexample that one sentence explains, such as capacity, counts, or overlap. Do not use comparison bars that only restate the conclusion. If the reader understands just as well without the diagram, leave it out.

Give each actor a vertical line. At each step, put the value one actor calculated next to the actual value, so that the first step where they diverge stands out. Draw the original and the improved design with the same steps. Adapt `assets/trace_quota.json`, run `scripts/trace.py input.json output.svg`, and look at the result before you deliver it. The script draws the values you give it and does not verify them, so take the values from the execution results in step 3. Next to the diagram, explain in one or two sentences where the values diverge and why.

## When the user pushes back

- If there is new evidence or logic, judge again and say what changed your mind.
- If an assumption changed, update the formula and run it again.
- If there is nothing new, keep your position and briefly explain why. Someone's authority is not evidence.
- When you concede part of a point, concede only what the evidence supports.
- If a finding was wrong, withdraw it clearly. Do not swap in another finding to save face.
- If the user understands the risk and has decided, respect the decision and do not repeat the finding.

## Example

Policy: "Allow administrators. Allow owners who are not suspended." Requirement: "A suspended account cannot gain access."

Poor finding: "There may be an authorization bypass." It fits any policy, and its impact is unclear.

Good finding:

- Location: "Allow administrators"
- Broken property: a suspended account cannot gain access.
- Counterexample: access is allowed when admin = True and suspended = True.
- Impact: the policy violates the requirement, so it cannot be accepted as written.
- Argument: in the policy formula, admin alone is enough to allow access, and suspension is never consulted. The real policy also allows the values Z3 found, so this is a defect in the policy and not a modeling mistake. One counterexample breaks the requirement. Verification level: Counterexample confirmed (reproduced in the implementation).
- Improvement: (owner or administrator) and not suspended. This holds in the model. It also blocks suspended administrators, so design emergency access separately if you need it.
- Withdrawal condition: the requirements state that access by suspended administrators is an intended exception.
