#!/bin/bash

_LP_SESSION_BACKENDS="tmux"
_LP_SESSION_BACKEND_OPS="installed inside check_start has new_session decorate new_window select_window attach kill detach list"

_lp_session_backend_names() {
    tr ' ' '\n' <<< "$_LP_SESSION_BACKENDS"
}

_lp_session_backend_load() {
    local name
    while IFS= read -r name; do
        source "$_LP_SCRIPTS_DIR/lib/session_backends/$name.sh"
    done < <(_lp_session_backend_names)
}

# _lp_session_backend <backend> <op> [args…] — run a session operation on a backend.
# Ops are the functions _lp_session_<backend>_<op>; a missing one is an unsupported op.
_lp_session_backend() {
    local backend="$1"
    local op="$2"
    shift 2

    if ! type "_lp_session_${backend}_${op}" >/dev/null 2>&1; then
        lp_error "'$op' is not supported on $backend."
        return 1
    fi
    "_lp_session_${backend}_${op}" "$@"
}

_lp_session_backend_choose() {
    echo "tmux"
}

_lp_session_backend_load
