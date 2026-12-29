#!/usr/bin/env bats

bats_require_minimum_version 1.5.0
load "../command_helper"

setup() {
    lp_command_setup
    LP_QUERY="$_LP_SCRIPTS_DIR/bin/lp-query"
    WT="$HOME/dev/projects/liferay-portal-feature"
    BUNDLE="$HOME/dev/bundles/feature"
    _lp_write_worktree_properties "$WT" "$BUNDLE"
    mkdir -p "$BUNDLE"
}

teardown() {
    lp_command_teardown
}

# WHY: env -i proves no lp shell function, banner or inherited variable is needed.
_bare() {
    env -i HOME="$HOME" PATH="$HOME/bin:/usr/bin:/bin" CALLS_LOG="$CALLS_LOG" \
        _LP_TOOLBOX_MARKER="$_LP_TOOLBOX_MARKER" "$@"
}

@test "worktree path runs under env -i and prints one bare path" {
    run _bare "$LP_QUERY" worktree path feature

    [ "$status" -eq 0 ]
    [ "$output" = "$WT" ]
}

@test "bundle status runs under env -i without a banner" {
    git -C "$WT" init -q

    run --separate-stderr _bare "$LP_QUERY" bundle status feature

    [ "$status" -eq 0 ]
    [ "${lines[0]}" = "BRANCH=feature" ]
    [[ "$output" != *"Liferay Portal Developer CLI"* ]]
}

@test "mutating commands exit 2 and run nothing" {
    lp_stub git 0

    run --separate-stderr _bare "$LP_QUERY" bundle build feature
    [ "$status" -eq 2 ]
    [ "$stderr" = "lp-query: bundle build is not a read-only query" ]

    run _bare "$LP_QUERY" bundle remove feature
    [ "$status" -eq 2 ]

    [ ! -s "$CALLS_LOG" ]
    [ -d "$BUNDLE" ]
}

@test "unknown namespace exits 2" {
    run _bare "$LP_QUERY" nope thing

    [ "$status" -eq 2 ]
    [[ "$output" == *"is not a read-only query"* ]]
}

@test "path traversal in namespace or command is rejected" {
    run _bare "$LP_QUERY" ../x path
    [ "$status" -eq 2 ]

    run _bare "$LP_QUERY" worktree ../worktree/path
    [ "$status" -eq 2 ]

    run _bare "$LP_QUERY" .. x
    [ "$status" -eq 2 ]
}

@test "missing arguments print usage and exit 2" {
    run --separate-stderr _bare "$LP_QUERY"
    [ "$status" -eq 2 ]
    [[ "$stderr" == *"Usage: lp-query"* ]]

    run --separate-stderr _bare "$LP_QUERY" worktree
    [ "$status" -eq 2 ]
}

@test "--help passes through to the command" {
    run _bare "$LP_QUERY" worktree path --help

    [ "$status" -eq 0 ]
    [[ "$output" == *"path"* ]]
}

@test "a symlink to lp-query resolves the repo" {
    ln -s "$LP_QUERY" "$HOME/bin/lpq"

    run _bare "$HOME/bin/lpq" worktree path feature

    [ "$status" -eq 0 ]
    [ "$output" = "$WT" ]
}
