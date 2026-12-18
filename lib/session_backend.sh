#!/bin/bash

_LP_SESSION_BACKENDS="tmux zellij"
# Session creation is committed by `attach`: new_session, new_window and select_window may only
# queue state (zellij builds one layout from them), so callers must always attach after them.
_LP_SESSION_BACKEND_OPS="installed inside check_start has new_session decorate new_window select_window attach kill detach list welcome_text new_detached attach_hint"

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

_lp_session_backend_known() {
    local name="$1"
    local known
    while IFS= read -r known; do
        [[ "$known" == "$name" ]] && return 0
    done < <(_lp_session_backend_names)
    return 1
}

_lp_session_backend_validate() {
    local name="$1"

    _lp_session_backend_known "$name" && return 0
    lp_error "Unknown session backend '$name' (known: ${_LP_SESSION_BACKENDS// /, })."
    return 1
}

# _lp_session_backend_take_flag <value> — the value of --backend; kept for _lp_session_backend_choose.
_lp_session_backend_take_flag() {
    local value="$1"

    if [[ -z "$value" || "$value" == -* ]]; then
        lp_error "Option --backend requires a value."
        return 1
    fi
    _lp_session_backend_validate "$value" || return $?
    _LP_SESSION_BACKEND_FLAG="$value"
}

# Precedence: --backend flag, then SESSION_BACKEND from the config, then tmux.
# Callers build function names from the result, so it is always a registered backend.
_lp_session_backend_choose() {
    local backend="${_LP_SESSION_BACKEND_FLAG:-${SESSION_BACKEND:-tmux}}"

    _lp_session_backend_validate "$backend" || return $?
    echo "$backend"
}

# The multiplexer the caller is running inside, when it is exactly one; otherwise the chosen one.
_lp_session_backend_current() {
    local name
    local found=""
    local count=0

    while IFS= read -r name; do
        _lp_session_backend "$name" inside || continue
        found="$name"
        count=$((count + 1))
    done < <(_lp_session_backend_names)

    [[ "$count" -eq 1 ]] || { _lp_session_backend_choose; return $?; }
    echo "$found"
}

_lp_session_backend_require() {
    local backend="$1"

    _lp_session_backend "$backend" installed && return 0
    lp_error "'$backend' is not installed. Please install it to use sessions."
    return 1
}

# _lp_session_backend_require_tmux <command> [backend] — refuse a tmux-only command on another backend.
# Without a backend it follows the multiplexer the caller is running in.
_lp_session_backend_require_tmux() {
    local command_name="$1"
    local backend="${2:-}"

    [[ -n "$backend" ]] || backend=$(_lp_session_backend_current) || return $?
    [[ "$backend" == "tmux" ]] && return 0
    lp_error "'lp session $command_name' is not supported on $backend."
    return 1
}

# _lp_session_backend_candidates [all] — the backends to search for a session, chosen one first.
# --backend narrows it to that backend alone, unless the caller asks for `all`.
_lp_session_backend_candidates() {
    local scope="${1:-}"
    local chosen name

    if [[ -n "$_LP_SESSION_BACKEND_FLAG" && "$scope" != "all" ]]; then
        echo "$_LP_SESSION_BACKEND_FLAG"
        return 0
    fi
    chosen=$(_lp_session_backend_choose) || return $?
    echo "$chosen"
    while IFS= read -r name; do
        [[ "$name" == "$chosen" ]] && continue
        _lp_session_backend "$name" installed && echo "$name"
    done < <(_lp_session_backend_names)
    return 0
}

# _lp_session_backend_find <session> [all] — echo the first candidate backend that has the session.
_lp_session_backend_find() {
    local session="$1"
    local scope="${2:-}"
    local backend

    while IFS= read -r backend; do
        _lp_session_backend "$backend" has "$session" < /dev/null || continue
        echo "$backend"
        return 0
    done < <(_lp_session_backend_candidates "$scope")
    return 1
}

# _lp_session_backend_find_existing <session> — like find, but reports a missing session.
_lp_session_backend_find_existing() {
    local session="$1"

    _lp_session_backend_find "$session" && return 0
    lp_error "Session '$session' does not exist."
    return 1
}

_lp_session_backend_load
