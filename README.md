# software-design-critique

[한국어](README.ko.md)

An [Agent Skill](https://agentskills.io) that reviews software architecture, algorithm, and policy designs. Each finding comes with a counterexample, an execution result, or a proof, plus the condition under which the finding should be withdrawn. If nothing breaks a requirement, it says so instead of inventing objections.

The skill uses the open `SKILL.md` format and does not depend on a specific vendor. Answers follow the user's language.

## What it does

1. Restates the design as facts, assumptions, norms, and properties that must hold.
2. Looks for failures such as concurrency, retries, stale state, missing attributes, boundary values, and rule conflicts.
3. Checks properties with a tool that fits the problem.
4. Links each result to a conclusion, and labels how strongly it was verified.
5. Keeps or withdraws findings based on new evidence, not on pressure.

| Target | Default tool |
|---|---|
| Policy rules and policy changes | Z3 |
| Real Rego policies | Z3 compared against OPA |
| Concurrency, retries, failures | Quint with the TLC backend |
| Role inheritance and delegation | Alloy |
| Implemented algorithms | Property-based tests |
| Critical algorithms | Dafny |

Tools are optional and installed only when needed. Without code execution, the skill reasons by hand and marks those judgments as unverified.

## Install

With Node.js 22.20 or later, run the third-party [skills](https://github.com/vercel-labs/skills) installer. It asks which agents to install for:

```bash
npx skills add brody-0125/software-design-critique-skill
```

Add `-g` to install for your user account instead of the current project.

To install by hand, copy `skills/software-design-critique` into the skills folder your agent reads. Keep the folder name.

| Agent | Project folder | Personal folder |
|---|---|---|
| Cursor | `.agents/skills/` or `.cursor/skills/` | `~/.agents/skills/` or `~/.cursor/skills/` |
| ChatGPT desktop app, Codex CLI and IDE extension | `.agents/skills/` | `~/.agents/skills/` |
| Other Agent Skills clients | See the client's documentation | See the client's documentation |

For example, to install it for both Cursor and Codex:

```bash
git clone https://github.com/brody-0125/software-design-critique-skill.git
mkdir -p ~/.agents/skills
cp -r software-design-critique-skill/skills/software-design-critique ~/.agents/skills/
```

ChatGPT on the web and mobile loads skills through plugins, so a standalone folder may not be available there. If your client does not support skills, attach `SKILL.md` to the conversation and ask the agent to follow it. Supporting files are then unavailable unless you attach them too.

## Use

```text
Review this design with software-design-critique: docs/payment-retry.md
```

## Requirements

- Python 3 and a POSIX shell for verification
- Java 21 and Node.js for the Quint checks. Quint downloads a checker that requires Java 21. Alloy also runs on this JDK.
- Network access the first time a tool is installed

For `policy`, `rego` and `algorithm`, `scripts/setup.sh` runs pip with the `python3` on your path. It stops if pip fails. Create a virtual environment once, then activate it in each shell where you install tools or run checks:

```bash
python3 -m venv "$HOME/.venvs/software-design-critique"
. "$HOME/.venvs/software-design-critique/bin/activate"
```

`SDC_TOOLS` selects the directory for OPA, Quint, Alloy and Dafny (default: `~/.software-design-critique`). It does not select a Python environment. OPA and Dafny install automatically on Linux and macOS, except that Dafny needs manual installation on Linux arm64.

## Test

```bash
tests/run.sh        # Z3, OPA, property tests, diagrams
tests/run.sh --all  # also Quint, Alloy, Dafny
```

The tests check that each template accepts a correct design and rejects a broken one. They have been run on Linux x86_64 only.

## Limits

- Declare only leaf paths in `ATTRS`. A scalar `preview` cannot also contain `preview.enabled`. Compare these two input shapes separately.
- When every leaf under `preview` is missing, the comparator tests `{}`, not `{"preview": {}}`. If a rule checks the parent, [test both inputs in OPA](skills/software-design-critique/references/tools.md#empty-parent-objects).
- If a Rego comparison stops with `Incomplete comparison` (exit code 2), check the reported case. The model may not simplify to true or false, the query may return a non-Boolean value, or a string sample may contain a surrogate code point or a code point above U+2FFFF. For a missing attribute, check that the model tests presence or sets an explicit default.
- A property that holds in a model does not prove that the implementation is correct.
- In small internal trials, a strong model without this skill found the same seeded defects. The skill did not improve the detection rate. It changed how claims were verified and recorded, and it used more tokens and time.
- The skill has not been tested in Cursor or ChatGPT yet. It follows the shared format those products document.

## License

[Apache License 2.0](LICENSE). The verification tools have their own licenses and are not included in this repository.
