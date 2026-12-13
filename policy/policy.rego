package main

import rego.v1

final_stage_start := max([index | some index; input[index].Cmd == "from"])

default runtime_user := ""

# Only the last USER in the final build stage sets the runtime user.
runtime_user := input[last_user].Value[0] if {
	users := [index | some index; index > final_stage_start; input[index].Cmd == "user"]
	last_user := max(users)
}

# An explicit nonzero UID rules out root and prevents relying on the base image's default.
deny contains "The final Dockerfile stage must declare USER with a nonzero numeric UID (e.g. USER 10001:10001)." if {
	uid := split(runtime_user, ":")[0]
	not regex.match("^[1-9][0-9]*$", uid)
}
