#!/usr/bin/env bats

load "../command_helper"

setup() {
    lp_command_setup
}

teardown() {
    lp_command_teardown
}

@test "patch.sh stops before applying when the download fails" {
    lp_stub curl 1
    lp_stub git 0

    run "$_LP_SCRIPTS_DIR/commands/git/patch.sh" "https://example.test/some.patch"

    [ "$status" -ne 0 ]
    ! grep -q "git am\|git apply" "$CALLS_LOG"
}

@test "bisect-step.sh exits 128 when the tmux build session fails to start" {
    lp_stub git '
        case "$1 $2" in
            "rev-parse --short") echo "abc1234"; exit 0 ;;
            "bisect log") exit 0 ;;
        esac
        exit 0
    '
    lp_stub tmux '
        case "$1" in
            has-session) exit 1 ;;
            new-session) exit 1 ;;
        esac
        exit 0
    '

    run "$_LP_SCRIPTS_DIR/commands/git/bisect-step.sh" master

    [ "$status" -eq 128 ]
}

@test "bisect-step.sh exits 128 when no branch is given" {
    lp_stub git '
        case "$1 $2" in
            "rev-parse --short") echo "abc1234"; exit 0 ;;
            "bisect log") exit 0 ;;
        esac
        exit 0
    '
    lp_stub tmux 0

    run bash -c "printf 's\n' | \"$_LP_SCRIPTS_DIR/commands/git/bisect-step.sh\""

    [ "$status" -eq 128 ]
    ! grep -q "tmux" "$CALLS_LOG"
}

@test "bisect.sh stops before running when git bisect start fails" {
    lp_stub git '
        case "$1 $2" in
            "bisect start") exit 1 ;;
            "rev-parse --short") echo "abc1234"; exit 0 ;;
            "bisect log") exit 0 ;;
        esac
        exit 0
    '

    run "$_LP_SCRIPTS_DIR/commands/git/bisect.sh" -g aaa -b bbb master

    [ "$status" -ne 0 ]
    ! grep -q "bisect run" "$CALLS_LOG"
    [[ "$output" != *"complete"* ]]
}

_lp_stub_bisect_git() {
    lp_stub git '
        case "$1 $2" in
            "rev-parse --short") echo "abc1234"; exit 0 ;;
            "bisect log") exit 0 ;;
        esac
        exit 0
    '
}

@test "bisect-step.sh starts the build in a zellij session when SESSION_BACKEND is zellij" {
    echo 'SESSION_BACKEND="zellij"' >> "$XDG_CONFIG_HOME/lp/config"
    _lp_stub_bisect_git
    lp_stub tmux 1
    lp_stub zellij 'case "$1" in list-sessions) exit 1 ;; esac; exit 0'

    run bash -c "printf 'g\n' | \"$_LP_SCRIPTS_DIR/commands/git/bisect-step.sh\" master"

    [ "$status" -eq 0 ]
    grep -q "^zellij attach --create-background lp-bisect-master -- .* -ic source .*; exec " "$CALLS_LOG"
    ! grep -q "^tmux new-session" "$CALLS_LOG"
    [[ "$output" == *"zellij session 'lp-bisect-master'"* ]]
    [[ "$output" == *"zellij attach lp-bisect-master"* ]]
}

@test "bisect-step.sh --backend zellij overrides the tmux default" {
    _lp_stub_bisect_git
    lp_stub tmux 1
    lp_stub zellij 'case "$1" in list-sessions) exit 1 ;; esac; exit 0'

    run bash -c "printf 'b\n' | \"$_LP_SCRIPTS_DIR/commands/git/bisect-step.sh\" master --backend zellij"

    [ "$status" -eq 1 ]
    grep -q "^zellij attach --create-background lp-bisect-master -- " "$CALLS_LOG"
    ! grep -q "^tmux new-session" "$CALLS_LOG"
}

@test "bisect-step.sh exits 128 when the zellij build session fails to start" {
    _lp_stub_bisect_git
    lp_stub tmux 1
    lp_stub zellij 'case "$1" in list-sessions) exit 1 ;; attach) exit 1 ;; esac; exit 0'

    run "$_LP_SCRIPTS_DIR/commands/git/bisect-step.sh" master --backend zellij

    [ "$status" -eq 128 ]
    [[ "$output" == *"Failed to start zellij session 'lp-bisect-master'"* ]]
}

@test "bisect-step.sh deletes an old running zellij session before creating the new one" {
    _lp_stub_bisect_git
    lp_stub tmux 1
    lp_stub zellij '
        case "$1" in
            list-sessions) echo "lp-bisect-master [Created 1h ago]"; exit 0 ;;
        esac
        exit 0
    '

    run bash -c "printf 'g\n' | \"$_LP_SCRIPTS_DIR/commands/git/bisect-step.sh\" master --backend zellij"

    [ "$status" -eq 0 ]
    local delete_line create_line
    delete_line=$(grep -n "^zellij delete-session --force lp-bisect-master$" "$CALLS_LOG" | cut -d: -f1 | head -1)
    create_line=$(grep -n "^zellij attach --create-background" "$CALLS_LOG" | cut -d: -f1 | head -1)
    [ -n "$delete_line" ]
    [ "$delete_line" -lt "$create_line" ]
}

@test "bisect-step.sh cleans up an old tmux session while starting on zellij" {
    _lp_stub_bisect_git
    lp_stub tmux 'case "$1" in has-session) exit 0 ;; esac; exit 0'
    lp_stub zellij 'case "$1" in list-sessions) exit 1 ;; esac; exit 0'

    run bash -c "printf 'g\n' | \"$_LP_SCRIPTS_DIR/commands/git/bisect-step.sh\" master --backend zellij"

    [ "$status" -eq 0 ]
    grep -q "^tmux kill-session -t lp-bisect-master$" "$CALLS_LOG"
    grep -q "^zellij attach --create-background lp-bisect-master -- " "$CALLS_LOG"
}

@test "bisect-step.sh rejects an unknown --backend with 128 before any step" {
    _lp_stub_bisect_git
    lp_stub tmux 0

    run "$_LP_SCRIPTS_DIR/commands/git/bisect-step.sh" master --backend screen

    [ "$status" -eq 128 ]
    ! grep -q "^tmux" "$CALLS_LOG"
}

@test "bisect.sh passes --backend on to bisect-step in the git bisect run argv" {
    _lp_stub_bisect_git

    run "$_LP_SCRIPTS_DIR/commands/git/bisect.sh" -g aaa -b bbb --backend zellij master

    grep -q "^git bisect run .*/bisect-step.sh master --backend zellij$" "$CALLS_LOG"
}

@test "bisect.sh does not pass --backend when none was given" {
    _lp_stub_bisect_git

    run "$_LP_SCRIPTS_DIR/commands/git/bisect.sh" -g aaa -b bbb master

    grep -q "^git bisect run .*/bisect-step.sh master$" "$CALLS_LOG"
}

@test "bisect.sh rejects an unknown --backend before starting the bisect" {
    _lp_stub_bisect_git

    run "$_LP_SCRIPTS_DIR/commands/git/bisect.sh" -g aaa -b bbb --backend screen master

    [ "$status" -ne 0 ]
    ! grep -q "bisect start" "$CALLS_LOG"
}

@test "bisect-step.sh starts the tmux session with the same argv as before" {
    _lp_stub_bisect_git
    lp_stub tmux 'case "$1" in has-session) exit 1 ;; esac; exit 0'

    run bash -c "printf 'g\n' | SHELL=/bin/bash \"$_LP_SCRIPTS_DIR/commands/git/bisect-step.sh\" master"

    [ "$status" -eq 0 ]
    grep -q "^tmux new-session -d -s lp-bisect-master -c .* /bin/bash -ic \"source .*; exec /bin/bash\"$" "$CALLS_LOG"
    [[ "$output" == *"tmux attach -t lp-bisect-master"* ]]
}
