# Changelog

This file follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- Show how to compare an absent parent with an empty object in OPA when a Rego rule distinguishes them.

- Document installation with the shared `skills` installer.

- Run the full skill self-tests on pull requests to `main` and on pushes to `main`.

### Fixed

- The Quint stock tests now require a state with two workers marked `sold` to confirm overselling. An incomplete or failed atomic check no longer counts as a successful verification.

- The OPA self-test now requires a successful exit and agreement on all 27 cases. A partial result or a failure after the summary no longer passes.

- The Bash examples now keep skill and tool paths containing spaces intact.

- Python tool setup now reports the first pip error and stops instead of retrying with `--break-system-packages`.

- Trace diagrams now reject duplicate actor names instead of drawing multiple actors on the same lifeline. Names remain case-sensitive.

- The Rego comparator stops with exit code 2 when a scalar path is also a parent of another input path. It names both paths instead of losing a value or raising a traceback.

- Trace diagrams now report an input error for an unknown actor in an online or offline event instead of ignoring a reconnect or raising a traceback.

- The Z3 template now uses separate names for values and presence flags. A Boolean field named `stock?` no longer stands for the presence of `stock`.

- The policy template rejects mixed or unsupported sample types. The Rego comparison also stops when a custom integer model would truncate a fractional sample.

- A repeated offline report no longer shortens the dashed interval in a trace. The interval starts at the first disconnect and ends when that actor reconnects or the trace ends.

- Trace diagrams widen value columns and violation highlights together so long numbers stay separated and their final digits remain visible in page exports.

- Trace diagrams preserve decimal precision when comparing values, displaying the first difference and flagging violations. A value just above the limit no longer rounds down to the limit.

- SVG trace cells preserve consecutive spaces so reviewers can see which value contains an extra space.

- Trace diagrams now quote text values so reviewers can tell the number `1` from the string `"1"` in either column.

- `rego_diff.py` now compares string samples as literal text instead of failing at the first string. It stops with exit code 2 if a sample contains a surrogate code point or a code point above U+2FFFF.

- `rego_diff.py` no longer substitutes the first sample for a missing attribute. If the model cannot decide without that value, the comparison stops with exit code 2.

- In trace diagrams, marking `false` as a violation no longer highlights `0`, and marking `true` no longer highlights `1` (or vice versa). Numeric limits apply only to numbers.

- Clarify that the pinned Quint command skips TLC deadlock checks. The guide now shows how to distinguish a stalled state from normal termination even when idle steps are possible.

- The self-tests now copy only the templates they use. A Python cache in the assets directory no longer stops the runner before the first check.

- `property_test.py` still compares the implementation with the reference under `python -O` and `-OO`. Previously, Python could remove the comparison and the script would report no counterexample.

- The self-tests now require a successful request in each fixed policy and a sale in the atomic reservation model. Previously, they could pass even when no request or sale could succeed.

- `trace.py` compares scalar values before formatting the diagram. A change from `10` to `10.0` no longer moves the first divergence. A number still differs from a string or Boolean.

- `property_test.py` now reports the configured Hypothesis budget instead of claiming that it checked 1,000 examples. A finite strategy can run out of inputs sooner.

- Stop `rego_diff.py` with exit code 2 when the simplified model result or OPA query result is not a Boolean literal. Previously a symbolic expression could match false, and 0 or 1 could match a Boolean.

- The Rego, Python and Dafny negative self-tests now require evidence of the expected rejection. A tool failure alone no longer counts as a detected defect.
