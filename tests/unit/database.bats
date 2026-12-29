#!/usr/bin/env bats

load "../command_helper"

setup() {
    lp_command_setup
}

teardown() {
    lp_command_teardown
}

BACKENDS=(mysql postgresql)
ENGINES=(docker podman)

_use_engine() {
    export CONTAINER_ENGINE="$1"
    lp_stub docker 1
    lp_stub podman 1
    : > "$CALLS_LOG"
}

@test "start.sh stops without waiting when creating the container fails" {
    for backend in "${BACKENDS[@]}"; do
        lp_stub docker '
            if [[ "$1" == "run" ]]; then exit 1; fi
            exit 0
        '

        run "$_LP_SCRIPTS_DIR/commands/$backend/start.sh" aaa

        [ "$status" -ne 0 ]
        [[ "$output" != *"Waiting"* ]]
    done
}

_run_never_ready_start() {
    local backend="$1"
    local bin="$2"

    lp_stub "$bin" '
        if [[ "$*" == *"select 1"* && "$*" != *"from"* ]]; then exit 1; fi
        exit 0
    '
    lp_stub sleep 0

    run "$_LP_SCRIPTS_DIR/commands/$backend/start.sh" aaa
}

@test "start.sh gives up and shows the engine's logs hint when the container never becomes ready" {
    for engine in "${ENGINES[@]}"; do
        for backend in "${BACKENDS[@]}"; do
            _use_engine "$engine"

            _run_never_ready_start "$backend" "$engine"

            [ "$status" -ne 0 ]
            [[ "$output" == *"Check '$engine logs $backend'."* ]]
            [[ "$output" != *"on the host"* ]]
            [[ "$output" != *"[3/3]"* ]]
            [ -z "$(grep 'create schema\|create database' "$CALLS_LOG")" ]
        done
    done
}

@test "in a toolbox, the logs hint sends podman users to the host and leaves docker's hint alone" {
    export _LP_TOOLBOX_MARKER="$TEST_HOME/toolboxenv"
    touch "$_LP_TOOLBOX_MARKER"

    for backend in "${BACKENDS[@]}"; do
        _use_engine podman
        _run_never_ready_start "$backend" flatpak-spawn

        [ "$status" -ne 0 ]
        [[ "$output" == *"Check 'podman logs $backend' (run it on the host)."* ]]

        _use_engine docker
        _run_never_ready_start "$backend" docker

        [ "$status" -ne 0 ]
        [[ "$output" == *"Check 'docker logs $backend'."* ]]
        [[ "$output" != *"on the host"* ]]
    done
}

@test "drop.sh drops the remaining branches and lists the ones that failed" {
    for backend in "${BACKENDS[@]}"; do
        lp_stub docker '
            if [[ "$*" == *"exec"* && "$*" == *"drop"* && "$*" == *"aaa"* ]]; then exit 1; fi
            exit 0
        '

        run "$_LP_SCRIPTS_DIR/commands/$backend/drop.sh" -y aaa bbb

        [ "$status" -eq 1 ]
        grep -q "bbb" "$CALLS_LOG"
        [[ "$output" == *"aaa"* ]]
    done
}

@test "reset.sh skips create when drop fails" {
    for backend in "${BACKENDS[@]}"; do
        lp_stub docker '
            if [[ "$*" == *"exec"* && "$*" == *"drop"* ]]; then exit 1; fi
            exit 0
        '

        run "$_LP_SCRIPTS_DIR/commands/$backend/reset.sh" --yes aaa

        [ "$status" -ne 0 ]
        ! grep -q "create" "$CALLS_LOG"
    done
}

@test "remove.sh and stop.sh stop without success output when the engine fails" {
    for backend in "${BACKENDS[@]}"; do
        for cmd in remove stop; do
            lp_stub docker '
                if [[ "$1" == "rm" || "$1" == "stop" ]]; then exit 1; fi
                exit 0
            '

            run bash -c "printf 'y\n' | \"$_LP_SCRIPTS_DIR/commands/$backend/$cmd.sh\""

            [ "$status" -ne 0 ]
            [[ "$output" != *"has been"* ]]
        done
    done
}

@test "remove.sh -y removes the container without prompting" {
    for engine in "${ENGINES[@]}"; do
        for backend in "${BACKENDS[@]}"; do
            _use_engine "$engine"
            lp_stub "$engine" 0

            run "$_LP_SCRIPTS_DIR/commands/$backend/remove.sh" -y < /dev/null

            [ "$status" -eq 0 ]
            grep -q "^$engine rm -f -v $backend$" "$CALLS_LOG"
            [[ "$output" != *"[y/N]"* ]]
        done
    done
}

@test "remove.sh without -y aborts on a negative answer and removes nothing" {
    for engine in "${ENGINES[@]}"; do
        for backend in "${BACKENDS[@]}"; do
            _use_engine "$engine"
            lp_stub "$engine" 0

            run bash -c "printf 'n\n' | \"$_LP_SCRIPTS_DIR/commands/$backend/remove.sh\""

            [ "$status" -eq 0 ]
            [[ "$output" == *"Aborted."* ]]
            [ -z "$(grep -E '^(docker|podman) rm' "$CALLS_LOG")" ]
        done
    done
}

@test "stop.sh stops the container by name" {
    for engine in "${ENGINES[@]}"; do
        for backend in "${BACKENDS[@]}"; do
            _use_engine "$engine"
            lp_stub "$engine" 0

            run bash -c "printf 'y\n' | \"$_LP_SCRIPTS_DIR/commands/$backend/stop.sh\""

            [ "$status" -eq 0 ]
            grep -q "^$engine stop $backend$" "$CALLS_LOG"
        done
    done
}

@test "start.sh makes the readiness probe use -h 127.0.0.1" {
    for backend in "${BACKENDS[@]}"; do
        : > "$CALLS_LOG"
        lp_stub docker 0

        run "$_LP_SCRIPTS_DIR/commands/$backend/start.sh" aaa

        [ "$status" -eq 0 ]
        [ -n "$(grep -- ' -h 127.0.0.1 .*select 1$' "$CALLS_LOG")" ]
    done
}

@test "start.sh starts an existing stopped container and never re-creates it" {
    for engine in "${ENGINES[@]}"; do
        for backend in "${BACKENDS[@]}"; do
            _use_engine "$engine"
            lp_stub "$engine" "
                if [[ \"\$*\" == 'ps -a '* ]]; then echo $backend; fi
                exit 0
            "

            run "$_LP_SCRIPTS_DIR/commands/$backend/start.sh" aaa

            [ "$status" -eq 0 ]
            grep -q "^$engine start $backend$" "$CALLS_LOG"
            [ -z "$(grep -E '^(docker|podman) run' "$CALLS_LOG")" ]
        done
    done
}

@test "start.sh leaves a running container alone" {
    for backend in "${BACKENDS[@]}"; do
        : > "$CALLS_LOG"
        lp_stub docker "
            if [[ \"\$1\" == 'ps' ]]; then echo $backend; fi
            exit 0
        "

        run "$_LP_SCRIPTS_DIR/commands/$backend/start.sh" aaa

        [ "$status" -eq 0 ]
        [ -z "$(grep -E '^docker (run|start)' "$CALLS_LOG")" ]
    done
}

_assert_missing_container_is_created() {
    local engine="$1"
    local backend="$2"
    local expected_args="$3"
    _use_engine "$engine"
    lp_stub "$engine" 0

    run "$_LP_SCRIPTS_DIR/commands/$backend/start.sh" aaa

    [ "$status" -eq 0 ]
    grep -qxF -- "$engine $expected_args" "$CALLS_LOG"
}

@test "start.sh creates a missing container with the full image name and port" {
    for engine in "${ENGINES[@]}"; do
        _assert_missing_container_is_created "$engine" mysql \
            "run -d --name mysql -e MYSQL_ROOT_PASSWORD=root -p 3307:3306 docker.io/library/mysql:8.0.31 --max_allowed_packet=24M"
        _assert_missing_container_is_created "$engine" postgresql \
            "run -d --name postgresql -e POSTGRES_PASSWORD=postgres -p 5433:5432 docker.io/library/postgres:16-alpine"
    done
}

@test "CONTAINER_ENGINE in the lp config file selects the engine" {
    echo "CONTAINER_ENGINE=podman" >> "$XDG_CONFIG_HOME/lp/config"

    for backend in "${BACKENDS[@]}"; do
        : > "$CALLS_LOG"
        lp_stub podman 0

        run "$_LP_SCRIPTS_DIR/commands/$backend/status.sh"

        [ "$status" -eq 0 ]
        grep -q '^podman ps ' "$CALLS_LOG"
        [ -z "$(grep '^docker ' "$CALLS_LOG")" ]
    done
}

@test "status fails on an unknown CONTAINER_ENGINE instead of reporting a state" {
    export CONTAINER_ENGINE=nerdctl

    for backend in "${BACKENDS[@]}"; do
        run "$_LP_SCRIPTS_DIR/commands/$backend/status.sh"

        [ "$status" -ne 0 ]
        [[ "$output" == *"auto, docker, podman"* ]]
        [[ "$output" != *"not running"* ]]
        [ ! -s "$CALLS_LOG" ]
    done
}

@test "status, start and drop say the engine is missing instead of reporting a state" {
    lp_hide_bins docker podman

    for backend in "${BACKENDS[@]}"; do
        for invocation in "status" "start aaa" "drop -y aaa"; do
            read -r cmd args <<< "$invocation"

            run "$_LP_SCRIPTS_DIR/commands/$backend/$cmd.sh" $args

            [ "$status" -ne 0 ]
            [[ "$output" == *"podman is not installed (CONTAINER_ENGINE=auto)."* ]]
            [[ "$output" != *"not running"* ]]
            [[ "$output" != *"Waiting"* ]]
        done
    done
}

@test "status fails with the engine's own error when ps fails" {
    for backend in "${BACKENDS[@]}"; do
        lp_stub docker 'echo "Cannot connect to the daemon" >&2; exit 1'

        run "$_LP_SCRIPTS_DIR/commands/$backend/status.sh"

        [ "$status" -ne 0 ]
        [[ "$output" == *"Cannot connect to the daemon"* ]]
        [[ "$output" != *"not running"* ]]
    done
}

@test "status fails when listing the stopped containers fails" {
    for backend in "${BACKENDS[@]}"; do
        : > "$CALLS_LOG"
        lp_stub docker '
            if [[ "$*" == "ps -a "* ]]; then exit 1; fi
            exit 0
        '

        run "$_LP_SCRIPTS_DIR/commands/$backend/status.sh"

        [ "$status" -ne 0 ]
        [[ "$output" != *"not running"* ]]
        grep -q '^docker ps -a ' "$CALLS_LOG"
    done
}

@test "status fails when the running server does not answer" {
    for backend in "${BACKENDS[@]}"; do
        lp_stub docker "
            if [[ \"\$1\" == 'ps' ]]; then echo $backend; exit 0; fi
            exit 1
        "

        run "$_LP_SCRIPTS_DIR/commands/$backend/status.sh"

        [ "$status" -ne 0 ]
        [[ "$output" == *"server did not answer."* ]]
        [[ "$output" != *"No user databases."* ]]
        [[ "$output" != *"not running"* ]]
    done
}

@test "status reports a stopped or missing container as not running" {
    for backend in "${BACKENDS[@]}"; do
        for listed_by_ps_all in "$backend" ""; do
            lp_stub docker "
                if [[ \"\$*\" == 'ps -a '* ]]; then echo $listed_by_ps_all; fi
                exit 0
            "

            run "$_LP_SCRIPTS_DIR/commands/$backend/status.sh"

            [ "$status" -eq 0 ]
            [[ "$output" == *"container is not running."* ]]
        done
    done
}

@test "status lists no user databases when the server only has system ones" {
    for pair in "mysql mysql" "postgresql postgres"; do
        read -r backend system_db <<< "$pair"
        lp_stub docker "
            if [[ \"\$1\" == 'ps' ]]; then echo $backend; else echo $system_db; fi
            exit 0
        "

        run "$_LP_SCRIPTS_DIR/commands/$backend/status.sh"

        [ "$status" -eq 0 ]
        [[ "$output" == *"No user databases."* ]]
    done
}

@test "status lists the user databases and leaves the system ones out" {
    for entry in "mysql information_schema mysql performance_schema sys" \
            "postgresql postgres template0 template1"; do
        read -r backend system_dbs <<< "$entry"
        lp_stub docker "
            if [[ \"\$1\" == 'ps' ]]; then echo $backend; exit 0; fi
            printf '%s\n' $system_dbs feat
        "

        run "$_LP_SCRIPTS_DIR/commands/$backend/status.sh"

        [ "$status" -eq 0 ]
        [[ "$output" == *"Databases (1):"* ]]
        [[ "$output" == *"- feat"* ]]
        for system_db in $system_dbs; do
            [[ "$output" != *"- $system_db"* ]]
        done
    done
}
