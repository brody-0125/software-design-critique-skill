"""Check the trace CLI in the temporary working directory created by run.sh."""
import json
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
from xml.etree import ElementTree

def draw(spec):
    with TemporaryDirectory() as folder:
        src, dst = Path(folder) / "input.json", Path(folder) / "trace.svg"
        src.write_text(spec if isinstance(spec, str) else json.dumps(spec), encoding="utf-8")
        output = subprocess.check_output([sys.executable, sys.argv[1], src, dst], text=True)
        svg = ElementTree.parse(dst)
    return output, svg.getroot()

def render(spec):
    output, svg = draw(spec)
    bands = [node.attrib["y"] for node in svg.iter() if node.get("class") == "band"]
    violations = [node.text for node in svg.iter() if node.get("class") == "badt"]
    cells = [node.text for node in svg.iter() if node.get("class") in ("v", "badt")]
    # XML retains both spaces even when the viewer collapses them during layout.
    if any("  " in cell for cell in cells):
        css = svg.findtext("{http://www.w3.org/2000/svg}style", "")
        check(".v,.badt{white-space:pre}" in "".join(css.split()), True, "Cell whitespace")
    return output.splitlines(), bands, violations, cells

# Plain assert statements disappear under -O and -OO.
def check(actual, expected, label):
    if actual != expected:
        raise AssertionError(f"{label}: expected {expected!r}, got {actual!r}")

quota = json.loads(Path("trace_quota.json").read_text(encoding="utf-8"))
baseline = render(quota)
check(draw(quota)[1].get("width"), "638", "Compact quota page")
expected = [f"{case['name']} | first diverging step: {step}"
            for case, step in zip(quota["cases"], (3, "none"))]
check(baseline[0], expected, "Quota divergence")
check(len(baseline[1]), 1, "Quota band count")
check(baseline[2], ["15"] * 4, "Quota violations")
for case in quota["cases"]:
    case["steps"][0]["values"][1] = 10.0
check(render(quota)[:3], baseline[:3], "Numeric spelling changed the trace")

for row, step in [([0, -0.0], "none"), ([10, 9], 1), ([False, 0], 1), ([1, "1"], 1)]:
    quota["cases"] = [{"name": "Check", "steps": [{"values": row}]}]
    report, bands, _, _ = render(quota)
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
    _, _, violations, _ = render({**quota, "limit": None, **options, "cases": [case]})
    check(violations, expected, f"Violations for {row} with {options}")

# A correct divergence band is not enough if the labels look identical.
for row, expected, flagged in [
    ([1, "1"], ["1", '"1"'], ["1"]),
    (["1", 1], ['"1"', "1"], ["1"]),
    ([True, "True"], ["True", '"True"'], []),
    ([None, "None"], ["None", '"None"'], []),
    (['"1"', "<한&글>"], [r'"\"1\""', '"<한&글>"'], []),
]:
    case = {"name": "Check", "steps": [{"values": row}]}
    report, bands, violations, cells = render({**quota, "bad": [1], "cases": [case]})
    check(cells, expected, f"Cell labels for {row}")
    check(report, ["Check | first diverging step: 1"], f"Reported step for {row}")
    check(len(bands), 1, f"Band count for {row}")
    check(violations, flagged, f"Numeric flag for {row}")

for row in (["a b", "a  b"], ["a  b", "a b"]):
    case = {"name": "Spaces", "steps": [{"values": row}]}
    report, bands, violations, cells = render({**quota, "bad": ["a  b"], "cases": [case]})
    check(cells, [json.dumps(value) for value in row], "Space counts")
    check(report, ["Spaces | first diverging step: 1"], "Spacing divergence")
    check(len(bands), 1, "Spacing band count")
    check(violations, ['"a  b"'], "Spacing violation")

# Write the source tokens directly: generating the input with floats would
# erase the distinction before the CLI runs.
for row, options, step, flagged in [
    ('10,10.0000000000000001', '"limit":10', '1', ['10.0000000000000001']),
    ('9007199254740993,9007199254740993.0', '"limit":9007199254740992', 'none',
     ['9007199254740993', '9007199254740993.0']),
    ('9007199254740992,9007199254740993', '"bad":[9007199254740993.0]', '1', ['9007199254740993']),
    ('9007199254740993,9007199254740994', '"limit":9007199254740993.0', '1', ['9007199254740994']),
    ('0,1e-400', '"limit":0', '1', ['1E-400']),
    ('false,0.0', '"bad":[false]', '1', ['False']),
    ('10,10.0', '"limit":10', 'none', []),
]:
    source = ('{"title":"Quota","desc":"Check","actors":["Worker","Server"],'
              '"columns":["Used","Actual"],' + options +
              ',"cases":[{"name":"Raw","steps":[{"values":[' + row + ']}]}]}')
    report, bands, violations, _ = render(source)
    check(report, ['Raw | first diverging step: ' + step], 'Raw comparison: ' + row)
    check(len(bands), 0 if step == 'none' else 1, 'Band: ' + row)
    check(violations, flagged, 'Raw violations: ' + row)

# Use a conservative minimum footprint instead of requiring a particular font.
long = "10.0000000000000001"
large = "9007199254740993"
source = f'''{{"title":"Quota","desc":"Check","actors":["Worker","Server"],
  "columns":["Used","Actual"],"limit":10,"cases":[
    {{"name":"A","steps":[{{"values":[10,{long}]}},{{"values":[10,15]}}]}},
    {{"name":"B","steps":[{{"values":[{large}.0,{large}]}},{{"values":[{large},{large}.0]}}]}}
  ]}}'''
_, drawing = draw(source)
page = int(drawing.get("width"))
values = [n for n in drawing.iter() if n.get("class") in ("v", "badt")]
boxes = [n for n in drawing.iter() if n.get("class") == "bad"]
check([n.text for n in values], ["10", long, "10", "15", large + ".0", large, large, large + ".0"], "Exact labels")
centers = [int(n.get("x")) for n in values]
check(centers, centers[:2] * 4, "Columns aligned across cases and steps")
flagged = [n for n in values if n.get("class") == "badt"]
check(len(boxes), 6, "Wide trace violation boxes")
for node, box in zip(flagged, boxes, strict=True):
    x, size = int(box.get("x")), int(box.get("width"))
    check(x * 2 + size, 2 * int(node.get("x")), "Centered violation")
    check(size >= 8 * len(node.text), True, "Room for every digit")
    check(x > 220 and x + size < page, True, "Box inside the value area")
for i in (2, 4):
    end = int(boxes[i].get("x")) + int(boxes[i].get("width"))
    check(end < int(boxes[i+1].get("x")), True, "Neighboring violations are separate")

# A repeated disconnect report must not move the start of an outage.
def outages(markers):
    steps = [{"values": [0, int(i == 1)], **event} for i, event in enumerate(markers)]
    case = {"name": "Network", "steps": steps}
    report, svg = draw({**quota, "actors": ["A", "B"], "cases": [case]})
    check(report.strip(), "Network | first diverging step: 2", "Outage divergence")
    return [n.get("d") for n in svg.iter() if n.get("class") == "life dash"]

down, up = {"offline": "A"}, {"online": "A"}
for end in (up, {}):
    expected = outages([down, {}, {}, end])
    check(len(expected), 1, "One outage for A")
    check(outages([down, {}, down, end]), expected, "Uninterrupted outage")
other = {"offline": "B"}
two = outages([down, other, {}, up])
check(len(two), 2, "Independent outages")
check(outages([down, other, down, up]), two, "Independent start times")
check(len(outages([down, up, down, up])), 2, "A can disconnect again after reconnecting")

# A declared actor may already be online. An undeclared one has no lifeline.
check(outages([down, {"online": "B"}, up]), outages([down, {}, up]), "Already online")

def reject_actors(actors, steps, error):
    spec = {**quota, "actors": actors, "cases": [{"name": "Network", "steps": steps}]}
    with TemporaryDirectory() as folder:
        src, dst = Path(folder) / "input.json", Path(folder) / "trace.svg"
        src.write_text(json.dumps(spec), encoding="utf-8")
        result = subprocess.run([sys.executable, sys.argv[1], src, dst], capture_output=True, text=True)
        check(result.returncode != 0, True, f"Reject {error}")
        check(result.stderr.strip(), f"Input error: {error}", f"Explain {error}")
        check(result.stdout, "", f"No report for {error}")
        check(dst.exists(), False, f"No diagram for {error}")

for key in ("online", "offline"):
    steps = [{"values": [0, 0], **down}, {"values": [0, 1], key: "a"}]
    reject_actors(["A", "B"], steps, "unknown actor: a")

# Two declarations with one name would share a lifeline and the same outage.
steps = [{"values": [0, 0], **down}, {"values": [0, 1], **up}]
for actors in (["A", "A", "B"], ["A", "B", "A"]):
    reject_actors(actors, steps, "duplicate actor: A")
reject_actors(["A", []], steps, "actor names must be strings")
_, svg = draw({**quota, "actors": ["A", "a"], "cases": [{"name": "Network", "steps": steps}]})
positions = {n.get("x") for n in svg.iter() if n.get("class") == "h" and n.text in ("A", "a")}
check(len(positions), 2, "Case-sensitive actor names keep separate lifelines")
