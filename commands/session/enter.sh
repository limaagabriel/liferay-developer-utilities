#!/bin/bash
source "$_LP_SCRIPTS_DIR/lib/init.sh"
lp_init_command "session" "enter" "$@"
source "$_LP_SCRIPTS_DIR/lib/session.sh"

check_dependencies() {
    if ! _lp_session_backend "$BACKEND" installed; then
        lp_error "'$BACKEND' is not installed."
        return 1 2>/dev/null || exit 1
    fi
}

parse_arguments() {
    BRANCH="$1"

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
    BACKEND=$(_lp_session_backend_choose)
    check_dependencies || return $?
    parse_arguments "$@" || return $?
    validate_session || return $?
    enter_session
}

main "$@"
