#!/bin/bash
# lp_container <args...> — run the container engine with <args>.
lp_container() {
    command -v docker &> /dev/null || {
        lp_error "docker is not installed."
        return 1
    }
    docker "$@"
}

# lp_container_state <name> — echo running, stopped or missing; return 1 when the
# engine cannot tell.
lp_container_state() {
    local name="$1"
    local running existing

    running=$(lp_container ps --format '{{.Names}}') || return 1
    if grep -qx -- "$name" <<< "$running"; then
        echo "running"
        return 0
    fi

    existing=$(lp_container ps -a --format '{{.Names}}') || return 1
    if grep -qx -- "$name" <<< "$existing"; then
        echo "stopped"
    else
        echo "missing"
    fi
}
