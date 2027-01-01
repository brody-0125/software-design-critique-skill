"""Check the trace CLI in the temporary working directory created by run.sh."""
import json
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
from xml.etree import ElementTree

def render(spec):
    with TemporaryDirectory() as folder:
        src, dst = Path(folder) / "input.json", Path(folder) / "trace.svg"
        src.write_text(json.dumps(spec), encoding="utf-8")
        output = subprocess.check_output([sys.executable, sys.argv[1], src, dst], text=True)
        svg = ElementTree.parse(dst)
    bands = [node.attrib["y"] for node in svg.iter() if node.get("class") == "band"]
    violations = [node.text for node in svg.iter() if node.get("class") == "badt"]
    return output.splitlines(), bands, violations

# Plain assert statements disappear under -O and -OO.
def check(actual, expected, label):
    if actual != expected:
        raise AssertionError(f"{label}: expected {expected!r}, got {actual!r}")

quota = json.loads(Path("trace_quota.json").read_text(encoding="utf-8"))
baseline = render(quota)
expected = [f"{case['name']} | first diverging step: {step}"
            for case, step in zip(quota["cases"], (3, "none"))]
check(baseline[0], expected, "Quota divergence")
check(len(baseline[1]), 1, "Quota band count")
check(baseline[2], ["15"] * 4, "Quota violations")
for case in quota["cases"]:
    case["steps"][0]["values"][1] = 10.0
check(render(quota), baseline, "Numeric spelling changed the trace")

for row, step in [([0, -0.0], "none"), ([10, 9], 1), ([False, 0], 1), ([1, "1"], 1)]:
    quota["cases"] = [{"name": "Check", "steps": [{"values": row}]}]
    report, bands, _ = render(quota)
    check(report, [f"Check | first diverging step: {step}"], f"Divergence for {row}")
    check(len(bands), 0 if step == "none" else 1, f"Band count for {row}")

# A Boolean can be explicitly marked bad but is not a numeric quota value.
for options, row, expected in [
    ({"bad": [False]}, [False, 0], ["False"]),
    ({"bad": [0]}, [False, 0], ["0"]),
    ({"bad": [True]}, [1, True], ["True"]),
    ({"bad": [1]}, [1, True], ["1"]),
    ({"bad": [1]}, [1.0, "1"], ["1.0"]),
    ({"limit": 0}, [True, 1], ["1"]),
    ({"limit": -1, "bad": [True]}, [False, True], ["True"]),
    ({"limit": 1, "bad": [False]}, [False, 2], ["False", "2"]),
]:
    case = {"name": "Check", "steps": [{"values": row}]}
    _, _, violations = render({**quota, "limit": None, **options, "cases": [case]})
    check(violations, expected, f"Violations for {row} with {options}")
