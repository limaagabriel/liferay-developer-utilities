#!/usr/bin/env bats

load "../command_helper"

setup() {
    lp_command_setup
}

teardown() {
    lp_command_teardown
}

BACKENDS=(mysql postgresql)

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

@test "start.sh gives up and shows a docker logs hint when the container never becomes ready" {
    for backend in "${BACKENDS[@]}"; do
        lp_stub docker '
            if [[ "$*" == *"select 1"* && "$*" != *"from"* ]]; then exit 1; fi
            exit 0
        '
        lp_stub sleep 0

        run "$_LP_SCRIPTS_DIR/commands/$backend/start.sh" aaa

        [ "$status" -ne 0 ]
        [[ "$output" == *"docker logs"* ]]
        [[ "$output" != *"[3/3]"* ]]
        ! grep -q "create schema\|create database" "$CALLS_LOG"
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
    for backend in "${BACKENDS[@]}"; do
        : > "$CALLS_LOG"
        lp_stub docker 0

        run "$_LP_SCRIPTS_DIR/commands/$backend/remove.sh" -y < /dev/null

        [ "$status" -eq 0 ]
        grep -q "^docker rm -f -v $backend$" "$CALLS_LOG"
        [[ "$output" != *"[y/N]"* ]]
    done
}

@test "remove.sh without -y aborts on a negative answer and removes nothing" {
    for backend in "${BACKENDS[@]}"; do
        : > "$CALLS_LOG"
        lp_stub docker 0

        run bash -c "printf 'n\n' | \"$_LP_SCRIPTS_DIR/commands/$backend/remove.sh\""

        [ "$status" -eq 0 ]
        [[ "$output" == *"Aborted."* ]]
        [ -z "$(grep '^docker rm' "$CALLS_LOG")" ]
    done
}

@test "stop.sh stops the container by name" {
    for backend in "${BACKENDS[@]}"; do
        : > "$CALLS_LOG"
        lp_stub docker 0

        run bash -c "printf 'y\n' | \"$_LP_SCRIPTS_DIR/commands/$backend/stop.sh\""

        [ "$status" -eq 0 ]
        grep -q "^docker stop $backend$" "$CALLS_LOG"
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
    for backend in "${BACKENDS[@]}"; do
        : > "$CALLS_LOG"
        lp_stub docker "
            if [[ \"\$*\" == 'ps -a '* ]]; then echo $backend; fi
            exit 0
        "

        run "$_LP_SCRIPTS_DIR/commands/$backend/start.sh" aaa

        [ "$status" -eq 0 ]
        grep -q "^docker start $backend$" "$CALLS_LOG"
        [ -z "$(grep '^docker run' "$CALLS_LOG")" ]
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
    local backend="$1"
    local expected_call="$2"
    : > "$CALLS_LOG"
    lp_stub docker 0

    run "$_LP_SCRIPTS_DIR/commands/$backend/start.sh" aaa

    [ "$status" -eq 0 ]
    grep -qxF -- "$expected_call" "$CALLS_LOG"
}

@test "start.sh creates a missing container with the full image name and port" {
    _assert_missing_container_is_created mysql \
        "docker run -d --name mysql -e MYSQL_ROOT_PASSWORD=root -p 3307:3306 docker.io/library/mysql:8.0.31 --max_allowed_packet=24M"
    _assert_missing_container_is_created postgresql \
        "docker run -d --name postgresql -e POSTGRES_PASSWORD=postgres -p 5433:5432 docker.io/library/postgres:16-alpine"
}
