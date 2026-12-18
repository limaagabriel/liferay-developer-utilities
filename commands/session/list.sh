#!/bin/bash
source "$_LP_SCRIPTS_DIR/lib/init.sh"
lp_init_command "session" "list" "$@"
source "$_LP_SCRIPTS_DIR/lib/session.sh"

parse_arguments() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --backend)
                _lp_session_backend_take_flag "$2" || return $?
                shift 2
                ;;
            --verbose|-v) shift ;;
            -*)
                lp_error "Unknown option: $1"
                return 1 2>/dev/null || exit 1
                ;;
            *) shift ;;
        esac
    done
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
    parse_arguments "$@" || return $?
    BACKEND=$(_lp_session_backend_choose) || return $?
    _lp_session_backend_require "$BACKEND" || return $?
    list_sessions
}

main "$@"
