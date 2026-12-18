#!/bin/bash
source "$_LP_SCRIPTS_DIR/lib/init.sh"
lp_init_command "session" "exit" "$@"
source "$_LP_SCRIPTS_DIR/lib/session.sh"

check_inside_session() {
    if ! _lp_session_backend "$BACKEND" inside; then
        lp_error "Not currently in a $BACKEND session."
        return 1 2>/dev/null || exit 1
    fi
}

exit_session() {
    lp_step 1 1 "Exiting session (detaching)"
    _lp_session_backend "$BACKEND" detach
}

main() {
    BACKEND=$(_lp_session_backend_current) || return $?
    check_inside_session || return $?
    exit_session
}

main "$@"
