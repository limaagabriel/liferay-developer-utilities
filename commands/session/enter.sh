#!/bin/bash
source "$_LP_SCRIPTS_DIR/lib/init.sh"
lp_init_command "session" "enter" "$@"
source "$_LP_SCRIPTS_DIR/lib/session.sh"

parse_arguments() {
    BRANCH=""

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
            *) BRANCH="${BRANCH:-$1}"; shift ;;
        esac
    done
}

resolve_session() {
    if [[ -z "$BRANCH" ]]; then
        if lp_detect_worktree; then
            BRANCH="$LP_DETECTED_BRANCH"
        else
            BRANCH="$(lp_get_reference_branch)"
        fi
    fi

    SESSION_NAME=$(_lp_session_name "$BRANCH")
}

validate_session() {
    if ! _lp_session_backend "$BACKEND" has "$SESSION_NAME"; then
        lp_error "Session '$SESSION_NAME' does not exist."
        return 1 2>/dev/null || exit 1
    fi
}

enter_session() {
    lp_info "Entering session '$SESSION_NAME'..."
    _lp_session_backend "$BACKEND" select_window "$SESSION_NAME" workspace 2>/dev/null || true
    _lp_session_backend "$BACKEND" attach "$SESSION_NAME"
}

main() {
    parse_arguments "$@" || return $?
    BACKEND=$(_lp_session_backend_choose) || return $?
    _lp_session_backend_require "$BACKEND" || return $?
    resolve_session || return $?
    validate_session || return $?
    enter_session
}

main "$@"
