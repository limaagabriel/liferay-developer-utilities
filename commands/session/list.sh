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

collect_backend() {
    local backend="$1"
    local lines

    lines=$(_lp_session_backend "$backend" list < /dev/null) || return 0
    LISTED_ANY=true
    [[ -n "$lines" ]] || return 0
    SESSION_LINES+="${SESSION_LINES:+$'\n'}$lines"
}

collect_sessions() {
    local backend

    LISTED_ANY=false
    SESSION_LINES=""
    while IFS= read -r backend; do
        collect_backend "$backend"
    done <<< "$BACKENDS"
}

list_sessions() {
    [[ "$LISTED_ANY" == "true" ]] || {
        lp_info "No active ${BACKENDS//$'\n'/ or } sessions found."
        return 0
    }

    lp_info "Active Liferay Portal sessions:"
    lp_info "-------------------------------"

    if [[ -z "$SESSION_LINES" ]]; then
        lp_info "No active Liferay Portal sessions found."
        return 0
    fi
    print_lines "$SESSION_LINES"
}

main() {
    parse_arguments "$@" || return $?
    local chosen
    chosen=$(_lp_session_backend_choose) || return $?
    _lp_session_backend_require "$chosen" || return $?
    BACKENDS=$(_lp_session_backend_candidates) || return $?
    collect_sessions || return $?
    list_sessions
}

main "$@"
