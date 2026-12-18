#!/usr/bin/env bats

load "../command_helper"

setup() {
    lp_command_setup
}

teardown() {
    lp_command_teardown
}

@test "rebuild stops when there is no 'bundle' window in the session" {
    export TMUX=1
    lp_stub tmux '
case "$1" in
    display-message) echo "sess" ;;
    list-windows) echo "other" ;;
esac
'

    run bash -c "'$_LP_SCRIPTS_DIR/commands/session/rebuild.sh' < /dev/null"

    [ "$status" -ne 0 ]
    ! grep -q "send-keys" "$CALLS_LOG"
}

@test "restart stops without restarting when the bundle pane never goes idle" {
    export TMUX=1
    lp_stub sleep 0
    lp_stub tmux '
case "$1" in
    display-message)
        if [[ "$2" == "-t" ]]; then echo "java"; else echo "sess"; fi
        ;;
    list-windows) echo "bundle" ;;
esac
'

    run bash -c "echo y | '$_LP_SCRIPTS_DIR/commands/session/restart.sh'"

    [ "$status" -ne 0 ]
    ! grep -q "send-keys.*lp bundle start" "$CALLS_LOG"
}

@test "restart restarts once the bundle pane goes idle" {
    export TMUX=1
    lp_stub sleep 0

    local probe_count_file="$TEST_HOME/probe_count"
    echo 0 > "$probe_count_file"

    lp_stub tmux "
case \"\$1\" in
    display-message)
        if [[ \"\$2\" == \"-t\" ]]; then
            count=\$(cat '$probe_count_file')
            count=\$((count + 1))
            echo \$count > '$probe_count_file'
            if [[ \$count -ge 2 ]]; then
                echo bash
            else
                echo java
            fi
        else
            echo sess
        fi
        ;;
    list-windows) echo bundle ;;
esac
"

    run bash -c "echo y | '$_LP_SCRIPTS_DIR/commands/session/restart.sh'"

    [ "$status" -eq 0 ]
    [ "$(grep -c "send-keys.*lp bundle start" "$CALLS_LOG")" -eq 1 ]
}

@test "update stops before delegating when no tmux session is targeted" {
    unset TMUX
    lp_stub tmux 0

    run "$_LP_SCRIPTS_DIR/commands/session/update.sh" -d "new description"

    [ "$status" -ne 0 ]
    [[ "$output" != *"[1/"* ]]
}

@test "describe stops without success output when the status-line update fails" {
    lp_stub tmux '
case "$1" in
    has-session) exit 0 ;;
    show-option) exit 0 ;;
    set-option)
        if [[ "$4" == "status-left" ]]; then exit 1; fi
        exit 0
        ;;
    *) exit 0 ;;
esac
'

    run "$_LP_SCRIPTS_DIR/commands/session/describe.sh" mybranch "a new description"

    [ "$status" -ne 0 ]
    [[ "$output" != *"Description updated."* ]]
}

@test "add refuses to add a window outside tmux" {
    unset TMUX
    lp_stub tmux 0

    run "$_LP_SCRIPTS_DIR/commands/session/add.sh" mywindow

    [ "$status" -ne 0 ]
    ! grep -q "new-window" "$CALLS_LOG"
}

stub_tmux_version() {
    lp_stub tmux "
case \"\$1\" in
    -V) echo '$1' ;;
    has-session) exit 1 ;;
esac
"
}

@test "start passes the LP_* session variables to new-session" {
    mkdir -p "$HOME/dev/projects/liferay-portal-my rel-7.4"
    stub_tmux_version "tmux 3.7c"
    lp_stub mktemp 'echo "$HOME/tmpfile"'

    run bash -c "'$_LP_SCRIPTS_DIR/commands/session/start.sh' 'my rel-7.4' < /dev/null"

    local call
    call=$(grep "^tmux new-session" "$CALLS_LOG")
    [[ "$call" == *"-e LP_SESSION_NAME=my rel-7_4 "* ]]
    [[ "$call" == *"-e LP_BRANCH=my rel-7.4 "* ]]
    [[ "$call" == *"-e LP_WORKTREE_DIR=$HOME/dev/projects/liferay-portal-my rel-7.4 "* ]]
    [[ "$call" == *"-e LP_BUNDLE_DIR=$HOME/dev/bundles/my rel-7.4 "* ]]
}

@test "start refuses tmux older than 3.2 without creating a session" {
    mkdir -p "$HOME/dev/projects/liferay-portal-feat"
    stub_tmux_version "tmux 3.1"

    run bash -c "'$_LP_SCRIPTS_DIR/commands/session/start.sh' feat < /dev/null"

    [ "$status" -ne 0 ]
    [[ "$output" == *"3.2"* ]]
    ! grep -q "new-session" "$CALLS_LOG"
}

@test "start accepts non-numeric tmux versions" {
    mkdir -p "$HOME/dev/projects/liferay-portal-feat"
    stub_tmux_version "tmux next-3.4"
    lp_stub mktemp 'echo "$HOME/tmpfile"'

    run bash -c "'$_LP_SCRIPTS_DIR/commands/session/start.sh' feat < /dev/null"

    grep -q "^tmux new-session" "$CALLS_LOG"
}

stub_bundle_probe() {
    local branch="$1"
    local nc_exit="$2"
    lp_stub tmux "
case \"\$1\" in
    show-option) echo '$branch' ;;
    list-panes) echo /dev/pts/9 ;;
esac
"
    lp_stub ps 'echo "/usr/bin/java -jar catalina.jar"'
    lp_stub nc "$nc_exit"
}

write_port_offset() {
    local branch="$1"
    local offset="$2"
    mkdir -p "$HOME/dev/bundles/$branch"
    echo "$offset" > "$HOME/dev/bundles/$branch/.worktree-port-offset"
}

# write_catalina_log <branch> <date> [catalina-event...] — events are written as
# Tomcat's "Catalina.load Server initialization in" / "Catalina.start Server startup in" lines.
write_catalina_log() {
    local branch="$1"
    local date="$2"
    shift 2
    local logs_dir="$HOME/dev/bundles/$branch/tomcat-10.1.61/logs"
    local log="$logs_dir/catalina.$date.log"
    mkdir -p "$logs_dir"
    : > "$log"
    local event
    for event in "$@"; do
        echo "INFO [main] org.apache.catalina.startup.Catalina $event [100] milliseconds" >> "$log"
    done
    touch -t "${date//-/}1200" "$log"
}

write_started_catalina_log() {
    write_catalina_log "$1" 2026-11-27 "Server initialization in" "Server startup in"
}

@test "icon shows the rocket with the offset http port when the bundle is up" {
    write_port_offset feat 3
    write_started_catalina_log feat
    stub_bundle_probe feat 0

    run "$_LP_SCRIPTS_DIR/commands/session/icon.sh" feat

    [ "$status" -eq 0 ]
    [ "$output" = "🚀 :8083  " ]
    grep -q "^nc -z localhost 8083" "$CALLS_LOG"
}

@test "icon shows the starting icon when the server runs but the port is closed" {
    write_port_offset feat 3
    stub_bundle_probe feat 1

    run "$_LP_SCRIPTS_DIR/commands/session/icon.sh" feat

    [ "$status" -eq 0 ]
    [ "$output" = "🔄  " ]
}

@test "icon shows the starting icon while tomcat holds the port but the portal is still initializing" {
    write_catalina_log feat 2026-11-27 "Server initialization in" "Server startup in" "Server initialization in"
    stub_bundle_probe feat 0

    run "$_LP_SCRIPTS_DIR/commands/session/icon.sh" feat

    [ "$status" -eq 0 ]
    [ "$output" = "🔄  " ]
}

@test "icon reads the startup from an older catalina log when the newest one has no events" {
    write_catalina_log feat 2026-11-26 "Server initialization in" "Server startup in"
    write_catalina_log feat 2026-11-27
    stub_bundle_probe feat 0

    run "$_LP_SCRIPTS_DIR/commands/session/icon.sh" feat

    [ "$status" -eq 0 ]
    [ "$output" = "🚀 :8080  " ]
}

@test "icon shows the build icon while build.sh runs in the bundle pane" {
    stub_bundle_probe feat 1
    lp_stub ps 'echo "bash /home/u/dev/scripts/commands/bundle/build.sh -y"'

    run "$_LP_SCRIPTS_DIR/commands/session/icon.sh" feat

    [ "$status" -eq 0 ]
    [ "$output" = "🔨  " ]
}

@test "icon shows the build icon while ant runs, even if the port is open" {
    stub_bundle_probe feat 0
    lp_stub ps 'printf "%s\n" "/bin/sh /usr/share/ant/bin/ant all" "java -cp ant-launcher.jar org.apache.tools.ant.launch.Launcher all"'

    run "$_LP_SCRIPTS_DIR/commands/session/icon.sh" feat

    [ "$status" -eq 0 ]
    [ "$output" = "🔨  " ]
}

@test "icon shows nothing when the port is open but no server runs in the pane" {
    stub_bundle_probe feat 0
    lp_stub ps 'echo "-zsh"'

    run "$_LP_SCRIPTS_DIR/commands/session/icon.sh" feat

    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "icon uses the default http port for master" {
    write_started_catalina_log master
    stub_bundle_probe master 0

    run "$_LP_SCRIPTS_DIR/commands/session/icon.sh" master

    [ "$status" -eq 0 ]
    [ "$output" = "🚀 :8080  " ]
}

@test "icon takes the port offset from the session's branch, not its tmux-safe name" {
    write_port_offset release-7.4 5
    write_started_catalina_log release-7.4
    stub_bundle_probe release-7.4 0

    run "$_LP_SCRIPTS_DIR/commands/session/icon.sh" release-7_4

    [ "$status" -eq 0 ]
    [ "$output" = "🚀 :8085  " ]
}

@test "icon falls back to the session name when the branch option is empty" {
    write_port_offset feat 2
    write_started_catalina_log feat
    stub_bundle_probe "" 0

    run "$_LP_SCRIPTS_DIR/commands/session/icon.sh" feat

    [ "$status" -eq 0 ]
    [ "$output" = "🚀 :8082  " ]
}

@test "start creates workspace first, then bundle and git, and selects workspace" {
    mkdir -p "$HOME/dev/projects/liferay-portal-feat"
    stub_tmux_version "tmux 3.7c"
    lp_stub mktemp 'echo "$HOME/tmpfile"'

    run bash -c "'$_LP_SCRIPTS_DIR/commands/session/start.sh' feat < /dev/null"

    local order
    order=$(grep -oE "^tmux (new-session|new-window).* -n \"?[a-z]+" "$CALLS_LOG" | grep -oE "[a-z]+$" | paste -sd, -)
    [ "$order" = "workspace,bundle,git" ]
    grep -q "^tmux select-window -t .*:workspace" "$CALLS_LOG"
}

@test "enter selects the workspace window before attaching" {
    lp_stub tmux 0

    run "$_LP_SCRIPTS_DIR/commands/session/enter.sh" feat

    local select_line attach_line
    select_line=$(grep -n "^tmux select-window .*:workspace" "$CALLS_LOG" | cut -d: -f1)
    attach_line=$(grep -n "^tmux attach-session" "$CALLS_LOG" | cut -d: -f1)
    [ -n "$select_line" ]
    [ "$select_line" -lt "$attach_line" ]
}

@test "start drives tmux with the recorded golden call sequence" {
    export SHELL=/bin/bash
    mkdir -p "$HOME/dev/projects/liferay-portal-feat"
    stub_tmux_version "tmux 3.7c"
    lp_stub mktemp 'echo "$HOME/tmpfile"'

    run bash -c "'$_LP_SCRIPTS_DIR/commands/session/start.sh' feat < /dev/null"

    local actual expected
    actual=$(sed -e "s|$TEST_HOME|<HOME>|g" -e "s|$_LP_SCRIPTS_DIR|<SCRIPTS>|g" "$CALLS_LOG")
    expected=$(cat <<'GOLDEN'
tmux -V
tmux has-session -t feat
zellij list-sessions --no-formatting
mktemp 
tmux new-session -d -s feat -e LP_SESSION_NAME=feat -e LP_BRANCH=feat -e LP_WORKTREE_DIR=<HOME>/dev/projects/liferay-portal-feat -e LP_BUNDLE_DIR=<HOME>/dev/bundles/feat -n workspace -c <HOME>/dev/projects/liferay-portal-feat /bin/bash -ic "source <HOME>/tmpfile; exec /bin/bash"
tmux set-option -t feat base-index 1
tmux move-window -t feat:0 -t feat:1
tmux set-option -t feat @lp-branch feat
tmux show-option -t feat -qv @lp-description
tmux show-option -t feat -qv @lp-status
tmux set-option -t feat set-titles on
tmux set-option -t feat set-titles-string #{?#{@lp-branch},#{@lp-branch},#S} #(<SCRIPTS>/commands/session/icon.sh #S)
tmux show-option -t feat -qv @lp-description
tmux show-option -t feat -qv @lp-status
tmux set-option -t feat status-left   #{?#{@lp-branch},#{@lp-branch},#S}  #(<SCRIPTS>/commands/session/icon.sh #S)
tmux set-option -t feat status-left-length 100
tmux set-option -t feat status-interval 5
tmux show-option -t feat -qv @lp-description
tmux show-option -t feat -qv @lp-status
tmux set-option -t feat set-titles on
tmux set-option -t feat set-titles-string #{?#{@lp-branch},#{@lp-branch},#S} #(<SCRIPTS>/commands/session/icon.sh #S)
tmux set-window-option -t feat window-status-format   #I:#W#F 
tmux set-window-option -t feat window-status-current-format   #I:#W#F 
mktemp 
tmux new-window -t feat -n bundle -c <HOME>/dev/projects/liferay-portal-feat /bin/bash -ic "source <HOME>/tmpfile; exec /bin/bash"
mktemp 
tmux new-window -t feat -n git -c <HOME>/dev/projects/liferay-portal-feat /bin/bash -ic "source <HOME>/tmpfile; exec /bin/bash"
tmux select-window -t feat:workspace
tmux show-option -t feat -qv @lp-description
tmux show-option -t feat -qv @lp-status
tmux set-option -t feat set-titles on
tmux set-option -t feat set-titles-string #{?#{@lp-branch},#{@lp-branch},#S} #(<SCRIPTS>/commands/session/icon.sh #S)
tmux attach-session -t feat
GOLDEN
)
    [ "$actual" = "$expected" ]
}

link_tools_without_tmux() {
    local tool path
    for tool in bash tr dirname basename cat grep sed git mktemp date mkdir env sleep head tail cut sort wc awk readlink uname whoami; do
        path=$(command -v "$tool") && ln -sf "$path" "$HOME/bin/$tool"
    done
}

@test "start, enter, stop and list stop with an install hint when tmux is missing" {
    mkdir -p "$HOME/dev/projects/liferay-portal-feat"
    link_tools_without_tmux

    local command
    for command in start enter stop list; do
        run env PATH="$HOME/bin" "$HOME/bin/bash" "$_LP_SCRIPTS_DIR/commands/session/$command.sh" feat < /dev/null

        [ "$status" -ne 0 ]
        [[ "$output" == *"'tmux' is not installed"* ]]
        [ ! -s "$CALLS_LOG" ]
    done
}

@test "start with a bogus SESSION_BACKEND in the config stops before creating a session" {
    mkdir -p "$HOME/dev/projects/liferay-portal-feat"
    echo 'SESSION_BACKEND=bogus' >> "$XDG_CONFIG_HOME/lp/config"
    stub_tmux_version "tmux 3.7c"

    run bash -c "'$_LP_SCRIPTS_DIR/commands/session/start.sh' feat < /dev/null"

    [ "$status" -ne 0 ]
    [[ "$output" == *"Unknown session backend 'bogus'"* ]]
    ! grep -q "new-session" "$CALLS_LOG"
}

@test "start --backend tmux beats a bogus SESSION_BACKEND in the config" {
    mkdir -p "$HOME/dev/projects/liferay-portal-feat"
    echo 'SESSION_BACKEND=bogus' >> "$XDG_CONFIG_HOME/lp/config"
    stub_tmux_version "tmux 3.7c"
    lp_stub mktemp 'echo "$HOME/tmpfile"'

    run bash -c "'$_LP_SCRIPTS_DIR/commands/session/start.sh' --backend tmux feat < /dev/null"

    grep -q "^tmux new-session" "$CALLS_LOG"
}

@test "start --backend without a value fails before any step" {
    mkdir -p "$HOME/dev/projects/liferay-portal-feat"
    stub_tmux_version "tmux 3.7c"

    run bash -c "'$_LP_SCRIPTS_DIR/commands/session/start.sh' feat --backend < /dev/null"

    [ "$status" -ne 0 ]
    [[ "$output" == *"Option --backend requires a value."* ]]
    [[ "$output" != *"[1/"* ]]
    ! grep -q "new-session" "$CALLS_LOG"
}

@test "enter, stop and list refuse an unknown --backend" {
    lp_stub tmux 0

    local command
    for command in enter stop list; do
        run "$_LP_SCRIPTS_DIR/commands/session/$command.sh" --backend bogus

        [ "$status" -ne 0 ]
        [[ "$output" == *"Unknown session backend 'bogus'"* ]]
    done
    [ ! -s "$CALLS_LOG" ]
}

@test "enter --backend tmux still attaches to the branch's session" {
    lp_stub tmux 0

    run "$_LP_SCRIPTS_DIR/commands/session/enter.sh" --backend tmux feat

    grep -q "^tmux attach-session" "$CALLS_LOG"
}

@test "session start --help shows --backend" {
    source "$_LP_SCRIPTS_DIR/lib/output.sh"
    source "$_LP_SCRIPTS_DIR/lib/help.sh"

    run lp_print_command_help session start

    [[ "$output" == *"--backend <name>"* ]]
}

@test "start attaches to an existing tmux session and does not create another" {
    mkdir -p "$HOME/dev/projects/liferay-portal-feat"
    lp_stub tmux 0

    run bash -c "'$_LP_SCRIPTS_DIR/commands/session/start.sh' feat < /dev/null"

    [ "$status" -eq 0 ]
    grep -q "^tmux attach-session -t feat" "$CALLS_LOG"
    ! grep -q "new-session" "$CALLS_LOG"
}
