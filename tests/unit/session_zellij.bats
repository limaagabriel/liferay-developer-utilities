#!/usr/bin/env bats

load "../command_helper"

setup() {
    lp_command_setup
    cp "$_LP_SCRIPTS_DIR/tests/fixtures/zellij_list_sessions.txt" "$TEST_HOME/sessions.txt"
}

teardown() {
    lp_command_teardown
}

use_zellij_in_config() {
    echo 'SESSION_BACKEND=zellij' >> "$XDG_CONFIG_HOME/lp/config"
}

stub_zellij() {
    lp_stub zellij "
case \"\$1\" in
    list-sessions) cat '$TEST_HOME/sessions.txt' ;;
    --session)
        cp \"\$4\" '$TEST_HOME/layout.kdl'
        env | grep '^LP_' > '$TEST_HOME/launch_env.txt'
        ;;
esac
"
    lp_stub tmux 'case "$1" in has-session) exit 1 ;; esac'
    lp_stub mktemp 'echo "$HOME/tmpfile"'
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

run_start() {
    run bash -c "'$_LP_SCRIPTS_DIR/commands/session/start.sh' $* < /dev/null"
}

tmux_calls_besides_lookup() {
    grep "^tmux" "$CALLS_LOG" | grep -v "^tmux has-session" || true
}

layout_tabs() {
    grep -o '^    tab name="[^"]*"' "$TEST_HOME/layout.kdl" | cut -d'"' -f2 | paste -sd, -
}

@test "start --backend zellij launches one layout with the tabs in order and makes no tmux call" {
    mkdir -p "$HOME/dev/projects/liferay-portal-feat"
    stub_zellij

    run_start --backend zellij feat

    [ "$status" -eq 0 ]
    grep -q "^zellij --session feat --new-session-with-layout .*\.kdl$" "$CALLS_LOG"
    [ -z "$(tmux_calls_besides_lookup)" ]
    [ "$(layout_tabs)" = "workspace,bundle,git" ]
}

@test "start with SESSION_BACKEND=zellij in the config launches the same layout" {
    mkdir -p "$HOME/dev/projects/liferay-portal-feat"
    use_zellij_in_config
    stub_zellij

    run_start feat

    grep -q "^zellij --session feat --new-session-with-layout " "$CALLS_LOG"
    [ -z "$(tmux_calls_besides_lookup)" ]
}

@test "the layout appends custom windows, focuses workspace and sets cwd and LP_* on every tab" {
    mkdir -p "$HOME/dev/projects/liferay-portal-feat"
    echo "SESSION_CUSTOM_WINDOWS='agent:claude'" >> "$XDG_CONFIG_HOME/lp/config"
    stub_zellij

    run_start --backend zellij feat

    local layout="$TEST_HOME/layout.kdl"
    local worktree="$HOME/dev/projects/liferay-portal-feat"
    [ "$(layout_tabs)" = "workspace,bundle,git,agent" ]
    grep -qF "tab name=\"workspace\" cwd=\"$worktree\" focus=true {" "$layout"
    [ "$(grep -c 'focus=true' "$layout")" -eq 1 ]
    [ "$(grep -c "cwd=\"$worktree\"" "$layout")" -eq 4 ]
    [ "$(grep -c "\"LP_SESSION_NAME=feat\" \"LP_BRANCH=feat\" \"LP_WORKTREE_DIR=$worktree\" \"LP_BUNDLE_DIR=$HOME/dev/bundles/feat\"" "$layout")" -eq 4 ]
}

@test "the layout shows the tab bar and the status bar" {
    mkdir -p "$HOME/dev/projects/liferay-portal-feat"
    stub_zellij

    run_start --backend zellij feat

    grep -qF 'plugin location="zellij:tab-bar"' "$TEST_HOME/layout.kdl"
    grep -qF 'plugin location="zellij:status-bar"' "$TEST_HOME/layout.kdl"
}

@test "start exports the LP_* variables into the zellij launch environment" {
    mkdir -p "$HOME/dev/projects/liferay-portal-feat"
    stub_zellij

    run_start --backend zellij feat

    grep -qx "LP_BRANCH=feat" "$TEST_HOME/launch_env.txt"
    grep -qx "LP_SESSION_NAME=feat" "$TEST_HOME/launch_env.txt"
}

@test "start names the session like tmux does and zellij accepts: dots, spaces and slashes become safe" {
    mkdir -p "$HOME/dev/projects/liferay-portal-my rel-7.4" "$HOME/dev/projects/liferay-portal-feat/x"
    stub_zellij

    run_start --backend zellij "'my rel-7.4'"
    grep -q "^zellij --session my rel-7_4 --new-session-with-layout " "$CALLS_LOG"

    run_start --backend zellij feat/x
    grep -q "^zellij --session feat_x --new-session-with-layout " "$CALLS_LOG"
}

@test "start deletes a leftover EXITED session of the same name before creating it" {
    mkdir -p "$HOME/dev/projects/liferay-portal-lpsmoke-old"
    stub_zellij

    run_start --backend zellij lpsmoke-old

    local delete_line create_line
    delete_line=$(grep -n "^zellij delete-session lpsmoke-old$" "$CALLS_LOG" | cut -d: -f1)
    create_line=$(grep -n "^zellij --session lpsmoke-old --new-session-with-layout" "$CALLS_LOG" | cut -d: -f1)
    [ -n "$delete_line" ]
    [ "$delete_line" -lt "$create_line" ]
}

@test "start never deletes a running zellij session, it attaches to it" {
    mkdir -p "$HOME/dev/projects/liferay-portal-lpsmoke-feat"
    stub_zellij

    run_start --backend zellij lpsmoke-feat

    grep -q "^zellij attach lpsmoke-feat$" "$CALLS_LOG"
    ! grep -q "delete-session" "$CALLS_LOG"
    ! grep -q -e "--new-session-with-layout" "$CALLS_LOG"
}

@test "stop deletes a running zellij session" {
    stub_zellij

    run "$_LP_SCRIPTS_DIR/commands/session/stop.sh" --backend zellij lpsmoke-feat

    [ "$status" -eq 0 ]
    grep -q "^zellij delete-session --force lpsmoke-feat$" "$CALLS_LOG"
}

@test "stop says the session does not exist when it is only EXITED" {
    stub_zellij

    run "$_LP_SCRIPTS_DIR/commands/session/stop.sh" --backend zellij lpsmoke-old

    [ "$status" -ne 0 ]
    [[ "$output" == *"Session 'lpsmoke-old' does not exist."* ]]
    ! grep -q "delete-session" "$CALLS_LOG"
}

@test "stop finds a running session whose name has spaces" {
    stub_zellij

    run "$_LP_SCRIPTS_DIR/commands/session/stop.sh" --backend zellij "lpsmoke-my rel-7.4"

    [ "$status" -eq 0 ]
    grep -q "^zellij delete-session --force lpsmoke-my rel-7_4$" "$CALLS_LOG"
}

@test "enter attaches to a running zellij session" {
    use_zellij_in_config
    stub_zellij

    run "$_LP_SCRIPTS_DIR/commands/session/enter.sh" lpsmoke-feat

    [ "$status" -eq 0 ]
    grep -q "^zellij attach lpsmoke-feat$" "$CALLS_LOG"
}

@test "exit inside zellij detaches the client" {
    stub_zellij

    ZELLIJ=0 run "$_LP_SCRIPTS_DIR/commands/session/exit.sh"

    [ "$status" -eq 0 ]
    grep -q "^zellij action detach$" "$CALLS_LOG"
}

@test "exit outside any session on zellij says it is not in a zellij session" {
    use_zellij_in_config
    stub_zellij

    run "$_LP_SCRIPTS_DIR/commands/session/exit.sh"

    [ "$status" -ne 0 ]
    [[ "$output" == *"Not currently in a zellij session."* ]]
}

@test "list shows running worktree sessions and hides EXITED and unrelated ones" {
    make_worktrees lpsmoke-feat "lpsmoke-my rel-7.4" lpsmoke-old
    stub_zellij

    run "$_LP_SCRIPTS_DIR/commands/session/list.sh" --backend zellij

    [ "$status" -eq 0 ]
    [[ "$output" == *"  lpsmoke-feat (zellij)"* ]]
    [[ "$output" == *"  lpsmoke-my rel-7_4 (zellij)"* ]]
    [[ "$output" != *"lpsmoke-old"* ]]
    [[ "$output" != *"lpsmoke-other"* ]]
}

@test "list says there are no zellij sessions when zellij has none" {
    stub_zellij
    : > "$TEST_HOME/sessions.txt"
    lp_stub zellij 1

    run "$_LP_SCRIPTS_DIR/commands/session/list.sh" --backend zellij

    [ "$status" -eq 0 ]
    [[ "$output" == *"No active zellij sessions found."* ]]
}

@test "describe, status, update, add, restart, rebuild and start -d/-s refuse on zellij" {
    use_zellij_in_config
    stub_zellij
    mkdir -p "$HOME/dev/projects/liferay-portal-feat"

    local command
    for command in describe status update add restart rebuild; do
        run bash -c "'$_LP_SCRIPTS_DIR/commands/session/$command.sh' feat x < /dev/null"

        [ "$status" -ne 0 ]
        [[ "$output" == *"'lp session $command' is not supported on zellij."* ]]
    done

    run_start -d x feat
    [ "$status" -ne 0 ]
    [[ "$output" == *"not supported on zellij"* ]]
    run_start -s ready feat
    [ "$status" -ne 0 ]
    [[ "$output" == *"not supported on zellij"* ]]
    ! grep -q -e "new-session\|set-option\|new-window\|--new-session-with-layout" "$CALLS_LOG"
}

@test "start -d is refused when --backend zellij is chosen even from inside tmux" {
    mkdir -p "$HOME/dev/projects/liferay-portal-feat"
    stub_zellij

    TMUX=1 run_start --backend zellij -d x feat

    [ "$status" -ne 0 ]
    [[ "$output" == *"not supported on zellij"* ]]
    [ ! -s "$CALLS_LOG" ]
}

@test "start -d is accepted inside zellij when tmux is the chosen backend" {
    mkdir -p "$HOME/dev/projects/liferay-portal-feat"
    stub_zellij
    lp_stub tmux 'case "$1" in -V) echo "tmux 3.7c" ;; has-session) exit 1 ;; esac'

    ZELLIJ=0 run_start -d x feat

    grep -q "^tmux new-session" "$CALLS_LOG"
    ! grep -q -e "--new-session-with-layout" "$CALLS_LOG"
}

link_tools_without_zellij() {
    local tool path
    for tool in bash tr dirname basename cat grep sed git mktemp date mkdir env sleep head tail cut sort wc awk readlink uname whoami; do
        path=$(command -v "$tool") && ln -sf "$path" "$HOME/bin/$tool"
    done
}

@test "start with --backend zellij stops with an install hint when zellij is missing" {
    mkdir -p "$HOME/dev/projects/liferay-portal-feat"
    link_tools_without_zellij
    rm "$HOME/bin/zellij"

    run env PATH="$HOME/bin" "$HOME/bin/bash" "$_LP_SCRIPTS_DIR/commands/session/start.sh" --backend zellij feat < /dev/null

    [ "$status" -ne 0 ]
    [[ "$output" == *"'zellij' is not installed"* ]]
    [ ! -s "$CALLS_LOG" ]
}

@test "the zellij welcome text points to the status bar instead of tmux shortcuts" {
    source "$_LP_SCRIPTS_DIR/lib/output.sh"
    source "$_LP_SCRIPTS_DIR/lib/session.sh"

    run _lp_session_backend zellij welcome_text

    [[ "$output" == *"zellij status bar"* ]]
    [[ "$output" == *"lp session exit"* ]]
    [[ "$output" != *"Ctrl+b"* ]]
}
