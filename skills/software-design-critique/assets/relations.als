// Permissions with role inheritance. For check, SAT means there is a counterexample.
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
// Is only a directly assigned Admin allowed? Inheritance yields a counterexample
check directOnly for 5
run reachable { some u: User | allowV2[u] } for 5
