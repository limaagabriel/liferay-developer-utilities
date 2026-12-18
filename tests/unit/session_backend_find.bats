#!/usr/bin/env bats

load "../command_helper"

setup() {
    lp_command_setup
    sed 's/^lpsmoke-//' "$_LP_SCRIPTS_DIR/tests/fixtures/zellij_list_sessions.txt" > "$TEST_HOME/sessions.txt"
}

teardown() {
    lp_command_teardown
}

stub_zellij_with_sessions() {
    lp_stub zellij "
case \"\$1\" in
    list-sessions) cat '$TEST_HOME/sessions.txt' ;;
esac
"
}

stub_tmux_without_sessions() {
    lp_stub tmux 'case "$1" in has-session) exit 1 ;; esac'
}

stub_tmux_with_lp_session() {
    lp_stub tmux '
case "$1" in
    list-sessions) echo "lp-main|3|0" ;;
    show-option) [[ "$*" == *@lp-branch* ]] && echo "lp-main" ;;
esac
'
}

calls_to() {
    grep "^$1 " "$CALLS_LOG" || true
}

make_worktrees() {
    local main="$HOME/dev/projects/liferay-portal"
    local name

    git -C "$main" init -q
    git -C "$main" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
    for name in "$@"; do
        git -C "$main" worktree add -q --detach "$HOME/dev/projects/liferay-portal-$name"
    done
}

link_tools_without_zellij() {
    local tool path
    for tool in bash tr dirname basename cat grep sed git mktemp date mkdir env sleep head tail cut sort wc awk readlink uname whoami; do
        path=$(command -v "$tool") && ln -sf "$path" "$HOME/bin/$tool"
    done
    rm "$HOME/bin/zellij"
}

@test "stop finds a session that only zellij holds and deletes it there" {
    stub_tmux_without_sessions
    stub_zellij_with_sessions

    run "$_LP_SCRIPTS_DIR/commands/session/stop.sh" feat

    [ "$status" -eq 0 ]
    grep -q "^zellij delete-session --force feat$" "$CALLS_LOG"
    [ -z "$(calls_to tmux | grep kill-session)" ]
}

@test "enter finds a session that only zellij holds and attaches to it" {
    stub_tmux_without_sessions
    stub_zellij_with_sessions

    run "$_LP_SCRIPTS_DIR/commands/session/enter.sh" feat

    [ "$status" -eq 0 ]
    grep -q "^zellij attach feat$" "$CALLS_LOG"
    [ -z "$(calls_to tmux | grep attach-session)" ]
}

@test "stop --backend tmux does not look at zellij" {
    stub_tmux_without_sessions
    stub_zellij_with_sessions

    run "$_LP_SCRIPTS_DIR/commands/session/stop.sh" --backend tmux feat

    [ "$status" -ne 0 ]
    [[ "$output" == *"Session 'feat' does not exist."* ]]
    [ -z "$(calls_to zellij)" ]
}

@test "stop and enter say the session does not exist when no backend holds it" {
    stub_tmux_without_sessions
    stub_zellij_with_sessions

    local command
    for command in stop enter; do
        run "$_LP_SCRIPTS_DIR/commands/session/$command.sh" nowhere

        [ "$status" -ne 0 ]
        [[ "$output" == *"Session 'nowhere' does not exist."* ]]
    done
}

@test "list shows the sessions of every installed backend" {
    make_worktrees feat
    stub_tmux_with_lp_session
    stub_zellij_with_sessions

    run "$_LP_SCRIPTS_DIR/commands/session/list.sh"

    [ "$status" -eq 0 ]
    [ "$(grep -c "Active Liferay Portal sessions:" <<< "$output")" -eq 1 ]
    [[ "$output" == *"lp-main (3 windows)"* ]]
    [[ "$output" == *"  feat (zellij)"* ]]
}

@test "list --backend tmux shows only tmux sessions and does not call zellij" {
    make_worktrees feat
    stub_tmux_with_lp_session
    stub_zellij_with_sessions

    run "$_LP_SCRIPTS_DIR/commands/session/list.sh" --backend tmux

    [ "$status" -eq 0 ]
    [[ "$output" == *"lp-main (3 windows)"* ]]
    [[ "$output" != *"(zellij)"* ]]
    [ -z "$(calls_to zellij)" ]
}

@test "list names every installed backend when none has sessions" {
    stub_tmux_without_sessions
    lp_stub zellij 1

    run "$_LP_SCRIPTS_DIR/commands/session/list.sh"

    [ "$status" -eq 0 ]
    [[ "$output" == *"No active tmux or zellij sessions found."* ]]
}

@test "list names only tmux when zellij is not installed" {
    stub_tmux_without_sessions
    link_tools_without_zellij

    run env PATH="$HOME/bin" "$HOME/bin/bash" "$_LP_SCRIPTS_DIR/commands/session/list.sh"

    [ "$status" -eq 0 ]
    [[ "$output" == *"No active tmux sessions found."* ]]
}

@test "list, enter and stop with zellij chosen and missing stop with an install hint even when tmux is installed" {
    echo 'SESSION_BACKEND=zellij' >> "$XDG_CONFIG_HOME/lp/config"
    stub_tmux_with_lp_session
    link_tools_without_zellij

    local command
    for command in list enter stop; do
        run env PATH="$HOME/bin" "$HOME/bin/bash" "$_LP_SCRIPTS_DIR/commands/session/$command.sh" feat < /dev/null

        [ "$status" -ne 0 ]
        [[ "$output" == *"'zellij' is not installed"* ]]
        [ ! -s "$CALLS_LOG" ]
    done
}

@test "start --backend zellij attaches to a tmux session of the same name instead of creating one" {
    mkdir -p "$HOME/dev/projects/liferay-portal-feat"
    lp_stub tmux 0

    run bash -c "'$_LP_SCRIPTS_DIR/commands/session/start.sh' --backend zellij feat < /dev/null"

    [ "$status" -eq 0 ]
    [[ "$output" == *"already exists on tmux"* ]]
    grep -q "^tmux attach-session -t feat$" "$CALLS_LOG"
    [ -z "$(calls_to zellij | grep -e "--new-session-with-layout")" ]
}

@test "start attaches to a zellij session of the same name instead of creating a tmux one" {
    mkdir -p "$HOME/dev/projects/liferay-portal-feat"
    stub_tmux_without_sessions
    stub_zellij_with_sessions

    run bash -c "'$_LP_SCRIPTS_DIR/commands/session/start.sh' feat < /dev/null"

    [ "$status" -eq 0 ]
    [[ "$output" == *"already exists on zellij"* ]]
    grep -q "^zellij attach feat$" "$CALLS_LOG"
    [ -z "$(calls_to tmux | grep new-session)" ]
}

stub_feat_on_both_backends() {
    lp_stub tmux 0
    stub_zellij_with_sessions
}

@test "stop prefers the default tmux backend when both backends hold the session" {
    stub_feat_on_both_backends

    run "$_LP_SCRIPTS_DIR/commands/session/stop.sh" feat

    [ "$status" -eq 0 ]
    grep -q "^tmux kill-session -t feat$" "$CALLS_LOG"
    [ -z "$(calls_to zellij | grep delete-session)" ]
}

@test "enter prefers the default tmux backend when both backends hold the session" {
    stub_feat_on_both_backends

    run "$_LP_SCRIPTS_DIR/commands/session/enter.sh" feat

    [ "$status" -eq 0 ]
    grep -q "^tmux attach-session -t feat$" "$CALLS_LOG"
    [ -z "$(calls_to zellij | grep attach)" ]
}

@test "stop prefers the configured zellij backend when both backends hold the session" {
    echo 'SESSION_BACKEND=zellij' >> "$XDG_CONFIG_HOME/lp/config"
    stub_feat_on_both_backends

    run "$_LP_SCRIPTS_DIR/commands/session/stop.sh" feat

    [ "$status" -eq 0 ]
    grep -q "^zellij delete-session --force feat$" "$CALLS_LOG"
    [ -z "$(calls_to tmux | grep kill-session)" ]
}

@test "enter prefers the configured zellij backend when both backends hold the session" {
    echo 'SESSION_BACKEND=zellij' >> "$XDG_CONFIG_HOME/lp/config"
    stub_feat_on_both_backends

    run "$_LP_SCRIPTS_DIR/commands/session/enter.sh" feat

    [ "$status" -eq 0 ]
    grep -q "^zellij attach feat$" "$CALLS_LOG"
    [ -z "$(calls_to tmux | grep attach-session)" ]
}
