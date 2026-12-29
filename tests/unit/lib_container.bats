#!/usr/bin/env bats

load "../command_helper"

setup() {
    lp_command_setup
    lp_stub docker 0
    lp_stub podman 0
}

teardown() {
    lp_command_teardown
}

_lp_in_shell() {
    local shell="$1"
    shift
    "$shell" -c 'source "$_LP_SCRIPTS_DIR/lib/output.sh"
        source "$_LP_SCRIPTS_DIR/lib/container.sh"
        "$@"' lp_container_test "$@"
}

_assert_runs_on() {
    local engine="$1"
    local shell
    for shell in bash zsh; do
        command -v "$shell" > /dev/null || continue
        : > "$CALLS_LOG"

        run _lp_in_shell "$shell" lp_container ps -a

        [ "$status" -eq 0 ]
        [ "$(cat "$CALLS_LOG")" = "$engine ps -a" ]
    done
}

_assert_refuses_with() {
    local message="$1"

    run _lp_in_shell bash lp_container ps

    [ "$status" -ne 0 ]
    [[ "$output" == *"$message"* ]]
    [ ! -s "$CALLS_LOG" ]
}

@test "with both engines installed, unset and auto pick docker" {
    _assert_runs_on docker

    export CONTAINER_ENGINE=auto
    _assert_runs_on docker
}

@test "with both engines installed, the configured engine is used" {
    export CONTAINER_ENGINE=docker
    _assert_runs_on docker

    export CONTAINER_ENGINE=podman
    _assert_runs_on podman
}

@test "without docker, auto and podman pick podman" {
    lp_hide_bins docker

    export CONTAINER_ENGINE=auto
    _assert_runs_on podman

    export CONTAINER_ENGINE=podman
    _assert_runs_on podman
}

@test "a configured docker that is not installed is an error, not a fall back to podman" {
    lp_hide_bins docker
    export CONTAINER_ENGINE=docker

    _assert_refuses_with "docker is not installed (CONTAINER_ENGINE=docker)."
}

@test "without podman, auto and docker pick docker" {
    lp_hide_bins podman

    export CONTAINER_ENGINE=auto
    _assert_runs_on docker

    export CONTAINER_ENGINE=docker
    _assert_runs_on docker
}

@test "a configured podman that is not installed is an error, not a fall back to docker" {
    lp_hide_bins podman
    export CONTAINER_ENGINE=podman

    _assert_refuses_with "podman is not installed (CONTAINER_ENGINE=podman)."
}

@test "with no engine installed, every setting is an error" {
    lp_hide_bins docker podman

    export CONTAINER_ENGINE=auto
    _assert_refuses_with "podman is not installed (CONTAINER_ENGINE=auto)."

    export CONTAINER_ENGINE=docker
    _assert_refuses_with "docker is not installed (CONTAINER_ENGINE=docker)."

    export CONTAINER_ENGINE=podman
    _assert_refuses_with "podman is not installed (CONTAINER_ENGINE=podman)."
}

@test "an unknown CONTAINER_ENGINE is an error that lists the valid values" {
    export CONTAINER_ENGINE=nerdctl

    _assert_refuses_with "Unknown CONTAINER_ENGINE 'nerdctl'. Use one of: auto, docker, podman."
}

@test "both engines receive the arguments unchanged and return their exit status" {
    local engine
    for engine in docker podman; do
        export CONTAINER_ENGINE="$engine"
        lp_stub docker 1
        lp_stub podman 1
        lp_stub "$engine" 'printf "<%s>" "$@"; exit 7'

        run _lp_in_shell bash lp_container exec db sh -c "select 1; *"

        [ "$status" -eq 7 ]
        [ "$output" = "<exec><db><sh><-c><select 1; *>" ]
    done
}
