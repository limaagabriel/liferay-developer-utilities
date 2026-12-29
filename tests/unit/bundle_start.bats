#!/usr/bin/env bats

load "../command_helper"

setup() {
    lp_command_setup
    BUNDLE="$HOME/dev/bundles/feat"
    _lp_write_worktree_properties "$HOME/dev/projects/liferay-portal-feat" "$BUNDLE"
    mkdir -p "$BUNDLE/tomcat-9.0.1/bin" "$BUNDLE/tomcat-9.0.1/conf"
    echo '<Server port="8105"><Connector port="8180" protocol="HTTP/1.1" /></Server>' \
        > "$BUNDLE/tomcat-9.0.1/conf/server.xml"
    export _LP_WARMUP_INTERVAL=0
}

teardown() {
    lp_command_teardown
}

# _stub_catalina <seconds-to-wait-for-4-curl-calls>
_stub_catalina() {
    cat > "$BUNDLE/tomcat-9.0.1/bin/catalina.sh" <<EOF2
#!/bin/bash
echo "catalina.sh \$*" >> "$CALLS_LOG"
for ((i = 0; i < $1 * 10; i++)); do
    [[ \$(grep -c '^curl' "$CALLS_LOG") -ge 4 ]] && break
    sleep 0.1
done
EOF2
    chmod +x "$BUNDLE/tomcat-9.0.1/bin/catalina.sh"
}

_curl_calls() {
    grep -c '^curl' "$CALLS_LOG"
}

@test "warm-up requests the HTTP port from server.xml once, then three more times" {
    lp_stub curl 0
    _stub_catalina 5

    run bash "$_LP_SCRIPTS_DIR/commands/bundle/start.sh" feat

    [ "$status" -eq 0 ]
    grep -q "^catalina.sh jpda run$" "$CALLS_LOG"
    [ "$(_curl_calls)" -eq 4 ]
    [ "$(grep -c 'http://localhost:8180/$' "$CALLS_LOG")" -eq 4 ]
}

@test "warm-up keeps polling while the port refuses connections" {
    lp_stub curl 7
    _stub_catalina 3

    run bash "$_LP_SCRIPTS_DIR/commands/bundle/start.sh" feat

    [ "$(_curl_calls)" -ge 2 ]
    [[ "$output" != *"Warm-up: port"* ]]
}

@test "warm-up stops when catalina exits" {
    lp_stub curl 7
    _stub_catalina 1

    run bash "$_LP_SCRIPTS_DIR/commands/bundle/start.sh" feat
    local calls_at_exit
    calls_at_exit=$(_curl_calls)
    sleep 2.5

    [ "$(_curl_calls)" -eq "$calls_at_exit" ]
}

@test "--no-warmup sends no request" {
    lp_stub curl 0
    _stub_catalina 1

    run bash "$_LP_SCRIPTS_DIR/commands/bundle/start.sh" --no-warmup feat

    [ "$status" -eq 0 ]
    [ "$(_curl_calls)" -eq 0 ]
}

@test "warm-up is skipped when server.xml has no HTTP port" {
    rm "$BUNDLE/tomcat-9.0.1/conf/server.xml"
    lp_stub curl 0
    _stub_catalina 1

    run bash "$_LP_SCRIPTS_DIR/commands/bundle/start.sh" feat

    [ "$status" -eq 0 ]
    [[ "$output" == *"Warm-up skipped"* ]]
    [ "$(_curl_calls)" -eq 0 ]
}
