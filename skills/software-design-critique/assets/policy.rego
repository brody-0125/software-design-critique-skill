package authz

default allow := false

allow if input.admin

allow if {
	input.owner
	not input.suspended
}
