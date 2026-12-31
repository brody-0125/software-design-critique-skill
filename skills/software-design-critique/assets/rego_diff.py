"""policy_z3.py에서 증명한 식이 실제 Rego 정책과 같은지 OPA로 대조한다.
사용법: rego_diff.py policy.rego old [--query data.authz.allow] [--v0]"""
import argparse, itertools, json, os, subprocess, sys, tempfile
from z3 import *
import policy_z3 as P

a = argparse.ArgumentParser()
a.add_argument('rego'); a.add_argument('model')
a.add_argument('--query', default='data.authz.allow')
a.add_argument('--v0', action='store_true', help='OPA 1.0 이전 문법')
a = a.parse_args()
model = getattr(P, a.model)
opa = os.environ.get('OPA') or os.path.join(os.environ.get('SDC_TOOLS', os.path.expanduser('~/.software-design-critique')), 'opa')
MISSING = object()
size = 1
for d in P.ATTRS.values(): size *= len(d) + 1
if size > 200000: sys.exit('%d건이다. ATTRS의 값을 줄인다.' % size)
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
    sys.exit('OPA 오류. 예전 문법이면 --v0를 붙인다.\n' + (p.stdout + p.stderr)[:1500])
real = json.loads(p.stdout).get('result', [{'expressions': [{'value': []}]}])[0]['expressions'][0]['value']
if len(real) != len(cases): sys.exit('결과 개수가 다르다. 쿼리 경로와 default 값을 확인한다.')

bad = 0
for c, r in zip(cases, real):
    sub = [(P.K[k], BoolVal(k in c)) for k in P.ATTRS]
    sub += [(P.V[k], P.V[k].sort().cast(c.get(k, P.ATTRS[k][0]))) for k in P.ATTRS]
    m = is_true(simplify(substitute(model, *sub)))
    if m != r:
        bad += 1
        if bad <= 10: print('불일치:', c, 'model =', m, 'opa =', r)
print(len(cases), '건 비교, 불일치', bad)

# 값을 알았다면 거부될 수 있는데, 값이 없어서 허용되는 경우만 보고한다
key = lambda c: tuple(sorted(c.items()))
result = {key(c): r for c, r in zip(cases, real)}
for k, dom in P.ATTRS.items():
    hit = [(c, v) for c, r in zip(cases, real) if r and k not in c
           for v in dom if not result[key({**c, k: v})]]
    if hit: print('%s 누락이 허용으로 이어짐: %s 는 허용, %s = %s 이면 거부 (모두 %d건)' % (k, hit[0][0], k, hit[0][1], len(hit)))
sys.exit(bool(bad))
