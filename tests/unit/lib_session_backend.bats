#!/usr/bin/env bats

setup() {
    load '../test_helper'
    source "$_LP_SCRIPTS_DIR/lib/output.sh"
    source "$_LP_SCRIPTS_DIR/lib/session.sh"
}

@test "every registered backend defines every core op" {
    local backend op missing=""
    for backend in $_LP_SESSION_BACKENDS; do
        for op in $_LP_SESSION_BACKEND_OPS; do
            type "_lp_session_${backend}_${op}" >/dev/null 2>&1 || missing="$missing ${backend}:${op}"
        done
    done

    [ -z "$missing" ]
}

@test "_lp_session_backend runs the backend's op with its arguments" {
    _lp_session_fake_echo() { echo "fake: $*"; }

    run _lp_session_backend fake echo one two

    [ "$status" -eq 0 ]
    [ "$output" = "fake: one two" ]
}

@test "_lp_session_backend reports an unknown op and fails" {
    run _lp_session_backend tmux bogus

    [ "$status" -eq 1 ]
    [[ "$output" == *"'bogus' is not supported on tmux."* ]]
}

@test "_lp_session_backend_choose picks tmux by default" {
    run _lp_session_backend_choose

    [ "$output" = "tmux" ]
}

_choose_with_flag() {
    _lp_session_backend_take_flag "$1" || return $?
    _lp_session_backend_choose
}

register_fake_backend() {
    _LP_SESSION_BACKENDS="tmux fake"
    _lp_session_fake_inside() { return 1; }
    _lp_session_tmux_inside() { return 1; }
}

@test "_lp_session_backend_choose uses SESSION_BACKEND from the config" {
    register_fake_backend

    SESSION_BACKEND=fake run _lp_session_backend_choose

    [ "$status" -eq 0 ]
    [ "$output" = "fake" ]
}

@test "_lp_session_backend_choose rejects a config value that is not registered" {
    SESSION_BACKEND=bogus run _lp_session_backend_choose

    [ "$status" -eq 1 ]
    [[ "$output" == *"Unknown session backend 'bogus' (known: tmux, zellij)"* ]]
}

@test "the --backend flag beats a bogus SESSION_BACKEND" {
    SESSION_BACKEND=bogus run _choose_with_flag tmux

    [ "$status" -eq 0 ]
    [ "$output" = "tmux" ]
}

@test "the --backend flag beats a registered SESSION_BACKEND" {
    register_fake_backend

    SESSION_BACKEND=fake run _choose_with_flag tmux

    [ "$status" -eq 0 ]
    [ "$output" = "tmux" ]
}

@test "_lp_session_backend_take_flag rejects an unregistered backend" {
    run _lp_session_backend_take_flag bogus

    [ "$status" -eq 1 ]
    [[ "$output" == *"Unknown session backend 'bogus'"* ]]
}

@test "_lp_session_backend_take_flag requires a value" {
    run _lp_session_backend_take_flag ""

    [ "$status" -eq 1 ]
    [[ "$output" == *"Option --backend requires a value."* ]]
}

@test "_lp_session_backend_take_flag refuses another option as the value" {
    run _lp_session_backend_take_flag --verbose

    [ "$status" -eq 1 ]
    [[ "$output" == *"Option --backend requires a value."* ]]
}

@test "_lp_session_backend_current is tmux when TMUX is set" {
    TMUX=1 SESSION_BACKEND=tmux run _lp_session_backend_current

    [ "$status" -eq 0 ]
    [ "$output" = "tmux" ]
}

@test "_lp_session_backend_current returns the one backend that is inside" {
    register_fake_backend
    _lp_session_fake_inside() { return 0; }

    SESSION_BACKEND=tmux run _lp_session_backend_current

    [ "$status" -eq 0 ]
    [ "$output" = "fake" ]
}

@test "_lp_session_backend_current falls back to the chosen backend when none is inside" {
    register_fake_backend

    SESSION_BACKEND=fake run _lp_session_backend_current

    [ "$status" -eq 0 ]
    [ "$output" = "fake" ]
}

@test "_lp_session_backend_current falls back to the chosen backend when several are inside" {
    register_fake_backend
    _lp_session_fake_inside() { return 0; }
    _lp_session_tmux_inside() { return 0; }

    SESSION_BACKEND=tmux run _lp_session_backend_current

    [ "$status" -eq 0 ]
    [ "$output" = "tmux" ]
}

@test "_lp_session_backend_require fails with an install hint when the backend is missing" {
    _lp_session_fake_installed() { return 1; }

    run _lp_session_backend_require fake

    [ "$status" -eq 1 ]
    [[ "$output" == *"'fake' is not installed. Please install it to use sessions."* ]]
}

@test "_lp_session_backend_require succeeds when the backend is installed" {
    _lp_session_fake_installed() { return 0; }

    run _lp_session_backend_require fake

    [ "$status" -eq 0 ]
}

@test "zellij new_window fails with an error when no session is queued" {
    run _lp_session_backend zellij new_window feat bundle /tmp /tmp/script

    [ "$status" -eq 1 ]
    [[ "$output" == *"'new_window' needs 'new_session' for 'feat' first"* ]]
}

@test "zellij select_window fails with an error when no session is queued" {
    run _lp_session_backend zellij select_window feat workspace

    [ "$status" -eq 1 ]
    [[ "$output" == *"'select_window' needs 'new_session' for 'feat' first"* ]]
}

@test "zellij new_window fails for a session other than the queued one" {
    _lp_session_backend zellij new_session feat workspace /tmp /tmp/script

    run _lp_session_backend zellij new_window other bundle /tmp /tmp/script

    [ "$status" -eq 1 ]
    [[ "$output" == *"for 'other' first"* ]]
}

@test "zellij new_window and select_window succeed after new_session" {
    _lp_session_backend zellij new_session feat workspace /tmp /tmp/script LP_BRANCH=feat

    _lp_session_backend zellij new_window feat bundle /tmp /tmp/script
    _lp_session_backend zellij select_window feat workspace

    [ "${#_LP_ZELLIJ_TABS[@]}" -eq 2 ]
    [ "$_LP_ZELLIJ_FOCUS" = "workspace" ]
}

@test "_lp_session_zellij_kdl_string escapes quotes and backslashes" {
    run _lp_session_zellij_kdl_string 'say "hi" \ done'

    [ "$output" = '"say \"hi\" \\ done"' ]
}

@test "_lp_session_backend_require_tmux passes for tmux and refuses another backend" {
    run _lp_session_backend_require_tmux describe tmux
    [ "$status" -eq 0 ]

    run _lp_session_backend_require_tmux describe zellij
    [ "$status" -eq 1 ]
    [[ "$output" == *"'lp session describe' is not supported on zellij."* ]]
}

@test "_lp_session_backend_require_tmux follows the multiplexer the caller is inside" {
    ZELLIJ=0 SESSION_BACKEND=tmux run _lp_session_backend_require_tmux add
    [ "$status" -eq 1 ]
    [[ "$output" == *"'lp session add' is not supported on zellij."* ]]

    TMUX=1 SESSION_BACKEND=zellij run _lp_session_backend_require_tmux add
    [ "$status" -eq 0 ]
}
