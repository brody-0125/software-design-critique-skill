// 역할 상속을 포함한 권한 관계. check는 SAT이면 반례가 있다는 뜻이다.
sig Role { inherits: set Role }
sig User { roles: set Role }
one sig Admin extends Role {}
sig Suspended in User {}
fun eff[u: User]: set Role { u.roles.*inherits }
pred allowV1[u: User] { Admin in eff[u] }
pred allowV2[u: User] { Admin in eff[u] and u not in Suspended }
assert v1 { no u: Suspended | allowV1[u] }
assert v2 { no u: Suspended | allowV2[u] }
assert directOnly { all u: User | allowV2[u] implies Admin in u.roles }
check v1 for 5
check v2 for 5
// 직접 부여된 관리자만 허용되는가. 상속 때문에 반례가 나온다
check directOnly for 5
run reachable { some u: User | allowV2[u] } for 5
