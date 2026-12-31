"""Check policy properties and compare policy versions. Adapt ATTRS and the rules to your policy.
rego_diff.py imports the formulas from this file to compare them with OPA, so do not copy them elsewhere."""
from z3 import *

# Input paths and the values to compare. Write nested paths as 'user.suspended'.
# For numbers and strings, list boundary and representative values. Example: 'amount': [0, 99, 100, 101]
ATTRS = {'owner': [True, False], 'admin': [True, False], 'suspended': [True, False]}

SORT = {bool: BoolSort(), int: IntSort(), str: StringSort()}
V = {n: Const(n, SORT[type(d[0])]) for n, d in ATTRS.items()}  # value
K = {n: Bool(n + '?') for n in ATTRS}                           # is it present?

def true(n):  return And(K[n], V[n])        # Rego: input.x
def isnt(n):  return Not(true(n))           # Rego: not input.x (holds when missing)
def eq(n, v): return And(K[n], V[n] == v)   # Rego: input.x == v (fails when missing)

old = Or(true('admin'), And(true('owner'), isnt('suspended')))
new = And(Or(true('owner'), true('admin')), eq('suspended', False))

def verify(name, assumptions, claim):
    s = Solver(); s.set(timeout=10000); s.add(*assumptions)
    pre = s.check()
    if pre != sat:
        print(name, '| contradictory assumptions' if pre == unsat else '| undetermined'); return
    s.add(Not(claim)); r = s.check()
    if r == unsat: print(name, '| holds in the model')
    elif r == sat: print(name, '| counterexample:', s.model())
    else: print(name, '| undetermined')

if __name__ == '__main__':
    for n, p in (('old', old), ('new', new)):
        s = Solver(); s.add(p)
        print(n + ': is any request allowed? |', {'sat': 'yes', 'unsat': 'no (suspect the policy or the model)'}.get(str(s.check()), 'undetermined'))
        verify(n + ': deny suspended accounts', [], Implies(true('suspended'), Not(p)))
        verify(n + ': deny when suspension is unknown', [], Implies(Not(K['suspended']), Not(p)))
    verify('old equals new', [], old == new)
