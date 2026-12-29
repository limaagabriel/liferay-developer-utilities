#!/usr/bin/env bats

load "../command_helper"

setup() {
    lp_command_setup
}

teardown() {
    lp_command_teardown
}

_lp_loaded_custom_windows() {
    bash -c 'source "$1" && printf "%s" "$SESSION_CUSTOM_WINDOWS"' _ "$XDG_CONFIG_HOME/lp/config"
}

_lp_run_init_with_windows_answer() {
    local answer="$1"
    printf 'y\n\n\n\n\n\n\n\n\n\n\n%s\n\n\n' "$answer" |
        "$_LP_SCRIPTS_DIR/commands/config/init.sh"
}

@test "init keeps a typed custom-window value with spaces, quotes and \$LP_* literal" {
    local literal='agent:claude --name "$LP_SESSION_NAME"'

    run _lp_run_init_with_windows_answer "$literal"

    [ "$status" -eq 0 ]
    [ "$(_lp_loaded_custom_windows)" = "$literal" ]
}

@test "init keeps an embedded single quote in a custom-window value" {
    local literal="a:echo 'hi'"

    run _lp_run_init_with_windows_answer "$literal"

    [ "$status" -eq 0 ]
    [ "$(_lp_loaded_custom_windows)" = "$literal" ]
}

@test "re-running init with all defaults round-trips an existing custom-window value" {
    local literal='agent:claude --name "$LP_SESSION_NAME"'
    printf "SESSION_CUSTOM_WINDOWS='%s'\n" "$literal" >> "$XDG_CONFIG_HOME/lp/config"

    run _lp_run_init_with_windows_answer ""

    [ "$status" -eq 0 ]
    [ "$(_lp_loaded_custom_windows)" = "$literal" ]
}

_lp_run_init_with_baseline_answer() {
    local baseline="$1"
    local offsets="${2:-yes}"
    printf 'y\n\n\n\n\n\n\n\n\n\n\n\n%s\n%s\n' "$offsets" "$baseline" |
        "$_LP_SCRIPTS_DIR/commands/config/init.sh"
}

_lp_loaded_port_baseline() {
    bash -c 'source "$1" && printf "%s" "$PORT_BASELINE"' _ "$XDG_CONFIG_HOME/lp/config"
}

@test "init writes the typed port baseline and says how to apply the change" {
    run _lp_run_init_with_baseline_answer "8100"

    [ "$status" -eq 0 ]
    [ "$(_lp_loaded_port_baseline)" = "8100" ]
    [[ "$output" == *"PORT_BASELINE changed from 8080 to 8100"* ]]
    [[ "$output" == *"lp bundle ports <branch>"* ]]
    [[ "$output" == *"Restart running bundles after re-running lp bundle ports"* ]]
}

@test "init defaults the port baseline to 8080 without a change hint" {
    run _lp_run_init_with_baseline_answer ""

    [ "$status" -eq 0 ]
    [ "$(_lp_loaded_port_baseline)" = "8080" ]
    [[ "$output" != *"PORT_BASELINE changed"* ]]
}

@test "re-running init with the same port baseline prints no change hint" {
    printf 'PORT_BASELINE=8100\n' >> "$XDG_CONFIG_HOME/lp/config"

    run _lp_run_init_with_baseline_answer ""

    [ "$status" -eq 0 ]
    [ "$(_lp_loaded_port_baseline)" = "8100" ]
    [[ "$output" != *"PORT_BASELINE changed"* ]]
}

@test "init writes a changed port baseline but prints no hint when port offsets are answered no" {
    run _lp_run_init_with_baseline_answer "8100" "no"

    [ "$status" -eq 0 ]
    [ "$(_lp_loaded_port_baseline)" = "8100" ]
    [[ "$output" != *"PORT_BASELINE changed"* ]]
}

@test "init writes the chosen session backend" {
    run bash -c "printf 'y\n\n\n\n\n\n\n\n\n\n\n\n\n\ntmux\n' | '$_LP_SCRIPTS_DIR/commands/config/init.sh'"

    [ "$status" -eq 0 ]
    grep -qx "SESSION_BACKEND=tmux" "$XDG_CONFIG_HOME/lp/config"
}

_lp_run_init_with_engine_answer() {
    local answer="$1"
    printf 'y\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n%s\n' "$answer" |
        "$_LP_SCRIPTS_DIR/commands/config/init.sh"
}

@test "init writes the chosen container engine" {
    run _lp_run_init_with_engine_answer "podman"

    [ "$status" -eq 0 ]
    [[ "$output" == *"Container engine (auto|docker|podman) [auto]"* ]]
    grep -qx "CONTAINER_ENGINE=podman" "$XDG_CONFIG_HOME/lp/config"
}

@test "init defaults the container engine to auto" {
    run _lp_run_init_with_engine_answer ""

    [ "$status" -eq 0 ]
    grep -qx "CONTAINER_ENGINE=auto" "$XDG_CONFIG_HOME/lp/config"
}

@test "re-running init with all defaults keeps a configured container engine" {
    printf 'CONTAINER_ENGINE=docker\n' >> "$XDG_CONFIG_HOME/lp/config"

    run _lp_run_init_with_engine_answer ""

    [ "$status" -eq 0 ]
    grep -qx "CONTAINER_ENGINE=docker" "$XDG_CONFIG_HOME/lp/config"
}
