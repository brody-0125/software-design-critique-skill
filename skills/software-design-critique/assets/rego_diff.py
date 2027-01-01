"""Use OPA to check that a formula proved in policy_z3.py matches the real Rego policy.
Usage: rego_diff.py policy.rego old [--query data.authz.allow] [--v0]"""
import argparse, itertools, json, os, subprocess, sys, tempfile
from z3 import *
import policy_z3 as P

a = argparse.ArgumentParser()
a.add_argument('rego'); a.add_argument('model')
a.add_argument('--query', default='data.authz.allow')
a.add_argument('--v0', action='store_true', help='syntax older than OPA 1.0')
a = a.parse_args()
model = getattr(P, a.model)
opa = os.environ.get('OPA') or os.path.join(os.environ.get('SDC_TOOLS', os.path.expanduser('~/.software-design-critique')), 'opa')
MISSING = object()
size = 1
for path, samples in P.ATTRS.items():
    # A later scalar would replace the subtree that nest() built for its children.
    for i, char in enumerate(path):
        if char == '.' and path[:i] in P.ATTRS:
            print(f'Incomplete comparison: {path[:i]} is a scalar and a parent of {path}.', file=sys.stderr)
            sys.exit(2)
    # A custom model can declare Int directly. Z3's cast would truncate 1.5 to 1.
    if is_int(P.V[path]) and any(type(v) is not int for v in samples):
        print(f'Incomplete comparison for {path}: an Int term requires integer samples.', file=sys.stderr)
        sys.exit(2)
    size *= len(samples) + 1
if size > 200000: sys.exit('%d cases is too many. Reduce the values in ATTRS.' % size)
cases = [{k: v for k, v in zip(P.ATTRS, c) if v is not MISSING}
         for c in itertools.product(*[d + [MISSING] for d in P.ATTRS.values()])]

def nest(c):
    out = {}
    for path, v in c.items():
        *head, last = path.split('.'); cur = out
        for h in head: cur = cur.setdefault(h, {})
        cur[last] = v
    return out

with tempfile.TemporaryDirectory() as d:
    f = os.path.join(d, 'cases.json')
    with open(f, 'w') as h: json.dump({'sdc_cases': [nest(c) for c in cases]}, h)
    q = '[r | c := data.sdc_cases[_]; r := %s with input as c]' % a.query
    p = subprocess.run([opa, 'eval', '-f', 'json', '-d', a.rego, '-d', f] +
                       (['--v0-compatible'] if a.v0 else []) + [q], capture_output=True, text=True)
if p.returncode:
    sys.exit('OPA failed. For older syntax, add --v0.\n' + (p.stdout + p.stderr)[:1500])
real = json.loads(p.stdout).get('result', [{'expressions': [{'value': []}]}])[0]['expressions'][0]['value']
if len(real) != len(cases): sys.exit('Unexpected number of results. Check the query path and the default value.')

def sample(term, value, index):
    if not (is_string(term) and isinstance(value, str)):
        return term.sort().cast(value)
    if any(0xD800 <= ord(c) <= 0xDFFF or ord(c) > 0x2FFFF for c in value):
        print(f'Incomplete comparison at case {index}: string outside the supported Unicode range.', file=sys.stderr)
        sys.exit(2)
    # Z3 parses backslash-u escapes in StringVal. Keep the sample literal.
    return StringVal(value.replace('\\', r'\u{5c}'), ctx=term.ctx)

bad = 0
for index, (c, r) in enumerate(zip(cases, real), 1):
    sub = [(P.K[k], BoolVal(k in c)) for k in P.ATTRS]
    # Absent values stay symbolic: a sample is not a policy default.
    sub += [(P.V[k], sample(P.V[k], v, index)) for k, v in c.items()]
    decision = simplify(substitute(model, *sub))
    if not (is_true(decision) or is_false(decision)):
        print(f'Incomplete comparison at case {index}: model did not return a Boolean literal.', file=sys.stderr)
        sys.exit(2)
    if not isinstance(r, bool):
        print(f'Incomplete comparison at case {index}: query did not return a Boolean literal.', file=sys.stderr)
        sys.exit(2)
    m = is_true(decision)
    if m != r:
        bad += 1
        if bad <= 10: print('Mismatch:', c, 'model =', m, 'opa =', r)
print(len(cases), 'cases compared, mismatches:', bad)

# Report only cases allowed because a value is missing that could be denied if it were known
key = lambda c: tuple(sorted(c.items()))
result = {key(c): r for c, r in zip(cases, real)}
for k, dom in P.ATTRS.items():
    hit = [(c, v) for c, r in zip(cases, real) if r and k not in c
           for v in dom if not result[key({**c, k: v})]]
    if hit: print('Missing %s leads to an allow: %s is allowed, but denied when %s = %s (%d in total)' % (k, hit[0][0], k, hit[0][1], len(hit)))
sys.exit(bool(bad))
