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
