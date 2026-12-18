#!/usr/bin/env bats

load "../command_helper"

setup() {
    lp_command_setup
    KILL_SCRIPT="$_LP_SCRIPTS_DIR/commands/bundle/kill.sh"
    BUNDLE="$HOME/dev/bundles/feature"
    mkdir -p "$BUNDLE"
    echo 14 > "$BUNDLE/.worktree-port-offset"
    lp_stub netstat 'echo "tcp 0 0 0.0.0.0:8094 0.0.0.0:* LISTEN 4242/java"'
    _stub_kill_builtin
}

teardown() {
    lp_command_teardown
}

# kill is a bash builtin, so a PATH stub is never reached; shadow it with a function.
_stub_kill_builtin() {
    export BASH_ENV="$TEST_HOME/kill_stub.bash"
    printf 'kill() { echo "kill $*" >> %q; }\n' "$CALLS_LOG" > "$BASH_ENV"
}

_stub_ps_args() {
    lp_stub ps "echo \"$1\""
}

_run_kill() {
    run bash "$KILL_SCRIPT" "$@"
}

@test "kills the pid when its command line points into the bundle" {
    _stub_ps_args "java -Dcatalina.base=$BUNDLE/tomcat-x org.apache.catalina.startup.Bootstrap"

    _run_kill -y feature

    [ "$status" -eq 0 ]
    grep -q "^kill -9 4242$" "$CALLS_LOG"
}

@test "kills the pid when BUNDLES_DIR has a trailing slash" {
    echo "BUNDLES_DIR=\"$HOME/dev/bundles/\"" >> "$XDG_CONFIG_HOME/lp/config"
    _stub_ps_args "java -Dcatalina.base=$BUNDLE/tomcat-x org.apache.catalina.startup.Bootstrap"

    _run_kill -y feature

    [ "$status" -eq 0 ]
    grep -q "^kill -9 4242$" "$CALLS_LOG"
}

@test "refuses a pid that belongs to another bundle and does not kill" {
    _stub_ps_args "java -Dcatalina.base=$HOME/dev/bundles/other/tomcat-x org.apache.catalina.startup.Bootstrap"

    _run_kill feature

    [ "$status" -ne 0 ]
    [[ "$output" == *"4242"* ]]
    [[ "$output" == *"8094"* ]]
    [[ "$output" == *"not the server of bundle 'feature'"* ]]
    ! grep -q "^kill " "$CALLS_LOG"
}

@test "refuses a foreign pid even with --yes" {
    _stub_ps_args "java -Dcatalina.base=$HOME/dev/bundles/other/tomcat-x"

    _run_kill -y feature

    [ "$status" -ne 0 ]
    ! grep -q "^kill " "$CALLS_LOG"
}

@test "master does not own a master-x bundle process" {
    lp_stub netstat 'echo "tcp 0 0 0.0.0.0:8080 0.0.0.0:* LISTEN 4242/java"'
    _stub_ps_args "java -Dcatalina.base=$HOME/dev/bundles/master-x/tomcat-x"

    _run_kill -y master

    [ "$status" -ne 0 ]
    ! grep -q "^kill " "$CALLS_LOG"
}

@test "master owns its own bundle process" {
    lp_stub netstat 'echo "tcp 0 0 0.0.0.0:8080 0.0.0.0:* LISTEN 4242/java"'
    _stub_ps_args "java -Dcatalina.base=$HOME/dev/bundles/master/tomcat-x"

    _run_kill -y master

    [ "$status" -eq 0 ]
    grep -q "^kill -9 4242$" "$CALLS_LOG"
}

@test "reports nothing listening unchanged and never calls ps or kill" {
    lp_stub netstat 'exit 0'

    _run_kill -y feature

    [ "$status" -eq 0 ]
    [[ "$output" == *"No bundle process listening on port 8094 (branch 'feature')."* ]]
    ! grep -q "^ps " "$CALLS_LOG"
    ! grep -q "^kill " "$CALLS_LOG"
}

@test "an invalid PORT_BASELINE prints an error and exits non-zero" {
    echo 'PORT_BASELINE=80' >> "$XDG_CONFIG_HOME/lp/config"
    echo 'ENABLE_PORT_OFFSET=yes' >> "$XDG_CONFIG_HOME/lp/config"

    _run_kill -y feature

    [ "$status" -ne 0 ]
    [[ "$output" == *"PORT_BASELINE"* ]]
    ! grep -q "^kill " "$CALLS_LOG"
}
