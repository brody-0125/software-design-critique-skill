"""정책 속성 검사와 변경 비교. ATTRS와 규칙을 대상 정책에 맞게 바꾼다.
rego_diff.py가 이 파일의 식을 그대로 가져다 OPA와 대조하므로 식을 따로 복사하지 않는다."""
from z3 import *

# 입력 경로와 대조에 쓸 값. 중첩 경로는 'user.suspended'처럼 쓴다.
# 수치와 문자열은 경계값과 대표값을 넣는다. 예: 'amount': [0, 99, 100, 101]
ATTRS = {'owner': [True, False], 'admin': [True, False], 'suspended': [True, False]}

SORT = {bool: BoolSort(), int: IntSort(), str: StringSort()}
V = {n: Const(n, SORT[type(d[0])]) for n, d in ATTRS.items()}  # 값
K = {n: Bool(n + '?') for n in ATTRS}                           # 값이 있는가

def true(n):  return And(K[n], V[n])        # Rego: input.x
def isnt(n):  return Not(true(n))           # Rego: not input.x (누락이어도 성립)
def eq(n, v): return And(K[n], V[n] == v)   # Rego: input.x == v (누락이면 불성립)

old = Or(true('admin'), And(true('owner'), isnt('suspended')))
new = And(Or(true('owner'), true('admin')), eq('suspended', False))

def verify(name, assumptions, claim):
    s = Solver(); s.set(timeout=10000); s.add(*assumptions)
    pre = s.check()
    if pre != sat:
        print(name, '| 전제 모순' if pre == unsat else '| 판정 불가'); return
    s.add(Not(claim)); r = s.check()
    if r == unsat: print(name, '| 모델 안에서 성립')
    elif r == sat: print(name, '| 반례:', s.model())
    else: print(name, '| 판정 불가')

if __name__ == '__main__':
    for n, p in (('old', old), ('new', new)):
        s = Solver(); s.add(p)
        print(n + ': 허용되는 요청이 있는가 |', {'sat': '있음', 'unsat': '없음(정책이나 모델을 의심한다)'}.get(str(s.check()), '판정 불가'))
        verify(n + ': 정지 계정은 거부', [], Implies(true('suspended'), Not(p)))
        verify(n + ': 정지 여부를 모르면 거부', [], Implies(Not(K['suspended']), Not(p)))
    verify('old와 new가 같음', [], old == new)
