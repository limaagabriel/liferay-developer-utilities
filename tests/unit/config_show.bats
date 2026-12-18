#!/usr/bin/env bats

load "../command_helper"

setup() {
    lp_command_setup
}

teardown() {
    lp_command_teardown
}

@test "config show lists the default port baseline" {
    run "$_LP_SCRIPTS_DIR/commands/config/show.sh"

    [ "$status" -eq 0 ]
    [[ "$output" == *"PORT_BASELINE              = 8080"* ]]
}

@test "config show lists a configured port baseline" {
    printf 'PORT_BASELINE=8100\n' >> "$XDG_CONFIG_HOME/lp/config"

    run "$_LP_SCRIPTS_DIR/commands/config/show.sh"

    [ "$status" -eq 0 ]
    [[ "$output" == *"PORT_BASELINE              = 8100"* ]]
}

@test "config show lists the default session backend" {
    run "$_LP_SCRIPTS_DIR/commands/config/show.sh"

    [ "$status" -eq 0 ]
    [[ "$output" == *"SESSION_BACKEND            = tmux"* ]]
}
