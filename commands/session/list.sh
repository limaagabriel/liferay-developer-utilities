#!/bin/bash
source "$_LP_SCRIPTS_DIR/lib/init.sh"
lp_init_command "session" "list" "$@"
source "$_LP_SCRIPTS_DIR/lib/session.sh"

check_dependencies() {
    if ! _lp_session_backend "$BACKEND" installed; then
        lp_error "'$BACKEND' is not installed. Please install it to use sessions."
        return 1 2>/dev/null || exit 1
    fi
}

print_lines() {
    local line
    while IFS= read -r line; do
        lp_info "$line"
    done <<< "$1"
}

list_sessions() {
    local lines
    if ! lines=$(_lp_session_backend "$BACKEND" list); then
        lp_info "No active $BACKEND sessions found."
        return 0
    fi

    lp_info "Active Liferay Portal sessions:"
    lp_info "-------------------------------"

    if [[ -z "$lines" ]]; then
        lp_info "No active Liferay Portal sessions found."
        return 0
    fi
    print_lines "$lines"
}

main() {
    BACKEND=$(_lp_session_backend_choose)
    check_dependencies || return $?
    list_sessions
}

main "$@"
