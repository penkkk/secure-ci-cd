package main

import rego.v1

final_stage_start := max([index | some index; input[index].Cmd == "from"])

default runtime_user := ""

runtime_user := input[last_user].Value[0] if {
	users := [index | some index; index > final_stage_start; input[index].Cmd == "user"]
	last_user := max(users)
}

deny contains "The final Dockerfile stage must declare USER with a nonzero numeric UID and GID (e.g. USER 10001:10001)." if {
    not regex.match("^[1-9][0-9]*:[1-9][0-9]*$", runtime_user)
}
