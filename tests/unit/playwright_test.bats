#!/usr/bin/env bats

load "../command_helper"

setup() {
    lp_command_setup
    TEST_SCRIPT="$_LP_SCRIPTS_DIR/commands/playwright/test.sh"
    unset PORTAL_URL PORT_BASELINE ENABLE_PORT_OFFSET
    lp_stub npx 'echo "PORTAL_URL=${PORTAL_URL:-unset}" >> '"$CALLS_LOG"
}

teardown() {
    cd "$BATS_TEST_DIRNAME" || return 1
    lp_command_teardown
}

_make_worktree() {
    local branch="$1"
    local dir="$HOME/dev/projects/liferay-portal"
    [[ "$branch" == "master" ]] || dir="$dir-$branch"
    mkdir -p "$dir/modules/test/playwright"
    WORKTREE_PLAYWRIGHT_DIR="$dir/modules/test/playwright"
}

_run_test() {
    cd "$WORKTREE_PLAYWRIGHT_DIR" || return 1
    run lp_source_run bash "$TEST_SCRIPT" some.spec.ts
}

_set_bundle_offset() {
    mkdir -p "$HOME/dev/bundles/$1"
    echo "$2" > "$HOME/dev/bundles/$1/.worktree-port-offset"
}

@test "master with a shifted baseline targets the baseline port" {
    _make_worktree master
    export ENABLE_PORT_OFFSET=yes PORT_BASELINE=8100

    _run_test

    [ "$status" -eq 0 ]
    [[ "$output" == *"Targeting http://localhost:8100"* ]]
    grep -q "^npx playwright test some.spec.ts" "$CALLS_LOG"
    grep -qx "PORTAL_URL=http://localhost:8100" "$CALLS_LOG"
}

@test "master without a baseline leaves PORTAL_URL unset" {
    _make_worktree master
    export ENABLE_PORT_OFFSET=yes

    _run_test

    [ "$status" -eq 0 ]
    [[ "$output" != *"Targeting"* ]]
    grep -q "^npx playwright test some.spec.ts" "$CALLS_LOG"
    grep -qx "PORTAL_URL=unset" "$CALLS_LOG"
}

@test "a baseline is ignored while port offsets are disabled" {
    _make_worktree master
    export ENABLE_PORT_OFFSET=no PORT_BASELINE=8100

    _run_test

    [ "$status" -eq 0 ]
    [[ "$output" != *"Targeting"* ]]
    grep -q "^npx playwright test some.spec.ts" "$CALLS_LOG"
    grep -qx "PORTAL_URL=unset" "$CALLS_LOG"
}

@test "a feature bundle targets the baseline plus its offset" {
    _make_worktree feature
    _set_bundle_offset feature 20
    export ENABLE_PORT_OFFSET=yes PORT_BASELINE=8100

    _run_test

    [ "$status" -eq 0 ]
    [[ "$output" == *"Targeting http://localhost:8120 (offset 20)"* ]]
    grep -q "^npx playwright test some.spec.ts" "$CALLS_LOG"
    grep -qx "PORTAL_URL=http://localhost:8120" "$CALLS_LOG"
}

@test "a feature bundle without a baseline targets the default port plus its offset" {
    _make_worktree feature
    _set_bundle_offset feature 20
    export ENABLE_PORT_OFFSET=yes

    _run_test

    [ "$status" -eq 0 ]
    grep -qx "PORTAL_URL=http://localhost:8100" "$CALLS_LOG"
}

@test "an invalid baseline fails once without running the tests" {
    _make_worktree master
    export ENABLE_PORT_OFFSET=yes PORT_BASELINE=30754

    _run_test

    [ "$status" -ne 0 ]
    [ "$(grep -c "Invalid PORT_BASELINE" <<< "$output")" -eq 1 ]
    ! grep -q "^npx" "$CALLS_LOG"
}
