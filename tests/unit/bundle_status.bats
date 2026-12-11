#!/usr/bin/env bats

load "../command_helper"

setup() {
    lp_command_setup
    export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com
    export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
    STATUS_SCRIPT="$_LP_SCRIPTS_DIR/commands/bundle/status.sh"
    STDERR_FILE="$TEST_HOME/stderr"
    SECRET="s3cr3t-pw-xyz"
}

teardown() {
    lp_command_teardown
}

_commit() {
    git -C "$WT" commit -q --allow-empty -m "$1"
}

_head() {
    git -C "$WT" rev-parse HEAD
}

_write_server_xml() {
    cat > "$BUNDLE/tomcat-x/conf/server.xml" <<'XML'
<Server port="8019" shutdown="SHUTDOWN">
  <Service name="Catalina">
    <Connector
        connectionTimeout="20000"
        port="8094"
        protocol="HTTP/1.1"
        redirectPort="8457"
        />
    <Connector protocol="AJP/1.3"
               port="8023"
               redirectPort="8457"
               />
  </Service>
</Server>
XML
}

_write_portal_ext() {
    cat > "$BUNDLE/portal-ext.properties" <<EOF
module.framework.properties.osgi.console=localhost:11325
jdbc.default.driverClassName=org.postgresql.Driver
jdbc.default.url=jdbc:postgresql://dbhost:5433/feature?useUnicode=true
jdbc.default.username=postgres
jdbc.default.password=$SECRET
EOF
}

_write_meta() {
    printf 'LP_BUNDLE_COMMIT=%s\nLP_BUNDLE_BUILT_AT=2026-12-04T15:49:31Z\n' "$1" > "$BUNDLE/.lp-bundle-meta"
}

_make_fixture() {
    WT="$HOME/dev/projects/liferay-portal-feature"
    BUNDLE="$HOME/dev/bundles/feature"
    _lp_write_worktree_properties "$WT" "$BUNDLE"
    git -C "$WT" init -q
    _commit one
    mkdir -p "$BUNDLE/tomcat-x/conf"
    _write_server_xml
    _write_portal_ext
    echo 14 > "$BUNDLE/.worktree-port-offset"
    _write_meta "$(_head)"
}

_status() {
    local shell="$1"
    shift
    lp_source_run "$shell" "$STATUS_SCRIPT" "$@" 2>"$STDERR_FILE"
}

_value() {
    printf '%s\n' "$output" | sed -n "s/^$1=//p"
}

_digest() {
    find "$@" -type f -exec md5sum {} + | sort
}

@test "reports ports, database and a fresh bundle as KEY=value lines" {
    _make_fixture

    run _status bash feature

    [ "$status" -eq 0 ]
    [ "$(_value BRANCH)" = "feature" ]
    [ "$(_value WORKTREE_DIR)" = "$WT" ]
    [ "$(_value BUNDLE_DIR)" = "$BUNDLE" ]
    [ "$(_value PORT_OFFSET)" = "14" ]
    [ "$(_value HTTP_PORT)" = "8094" ]
    [ "$(_value AJP_PORT)" = "8023" ]
    [ "$(_value SHUTDOWN_PORT)" = "8019" ]
    [ "$(_value OSGI_PORT)" = "11325" ]
    [ "$(_value DB_BACKEND)" = "postgresql" ]
    [ "$(_value DB_HOST)" = "dbhost" ]
    [ "$(_value DB_PORT)" = "5433" ]
    [ "$(_value DB_NAME)" = "feature" ]
    [ "$(_value DB_USER)" = "postgres" ]
    [ "$(_value BUILT_COMMIT)" = "$(_head)" ]
    [ "$(_value BUILT_AT)" = "2026-12-04T15:49:31Z" ]
    [ "$(_value WORKTREE_HEAD)" = "$(_head)" ]
    [ "$(_value BUNDLE_STATE)" = "fresh" ]
    [ -z "$(_value COMMITS_AHEAD)" ]
    [ ! -s "$STDERR_FILE" ]
}

@test "prints keys in the fixed order" {
    _make_fixture

    run _status bash feature

    local keys
    keys=$(printf '%s\n' "$output" | cut -d= -f1 | tr '\n' ' ')
    [ "$keys" = "BRANCH WORKTREE_DIR BUNDLE_DIR PORT_OFFSET HTTP_PORT AJP_PORT SHUTDOWN_PORT OSGI_PORT DB_BACKEND DB_HOST DB_PORT DB_NAME DB_USER DB_PASSWORD_SET BUILT_COMMIT BUILT_AT WORKTREE_HEAD BUNDLE_STATE COMMITS_AHEAD " ]
}

@test "reports stale-ahead with the number of commits since the build" {
    _make_fixture
    _commit two
    _commit three

    run _status bash feature

    [ "$status" -eq 0 ]
    [ "$(_value BUNDLE_STATE)" = "stale-ahead" ]
    [ "$(_value COMMITS_AHEAD)" = "2" ]
}

@test "reports stale-diverged when the built commit was rewritten" {
    _make_fixture
    git -C "$WT" commit -q --allow-empty --amend -m "one, reworded"

    run _status bash feature

    [ "$status" -eq 0 ]
    [ "$(_value BUNDLE_STATE)" = "stale-diverged" ]
    [ -z "$(_value COMMITS_AHEAD)" ]
}

@test "reports stale-diverged when the built commit object is missing" {
    _make_fixture
    _write_meta "1111111111111111111111111111111111111111"

    run _status bash feature

    [ "$(_value BUNDLE_STATE)" = "stale-diverged" ]
}

@test "reports unknown built commit and state when there is no meta file" {
    _make_fixture
    rm "$BUNDLE/.lp-bundle-meta"

    run _status bash feature

    [ "$status" -eq 0 ]
    [ "$(_value BUILT_COMMIT)" = "unknown" ]
    [ "$(_value BUILT_AT)" = "unknown" ]
    [ "$(_value BUNDLE_STATE)" = "unknown" ]
    [ "$(_value WORKTREE_HEAD)" = "$(_head)" ]
    [ "$(wc -l < "$STDERR_FILE")" -eq 1 ]
    grep -q "lp-bundle-meta" "$STDERR_FILE"
}

@test "reports PORT_OFFSET=none when the bundle has no offset file" {
    _make_fixture
    rm "$BUNDLE/.worktree-port-offset"

    run _status bash feature

    [ "$status" -eq 0 ]
    [ "$(_value PORT_OFFSET)" = "none" ]
}

@test "reports unknown ports when server.xml is missing" {
    _make_fixture
    rm "$BUNDLE/tomcat-x/conf/server.xml"

    run _status bash feature

    [ "$status" -eq 0 ]
    [ "$(_value HTTP_PORT)" = "unknown" ]
    [ "$(_value AJP_PORT)" = "unknown" ]
    [ "$(_value SHUTDOWN_PORT)" = "unknown" ]
    [ "$(wc -l < "$STDERR_FILE")" -eq 1 ]
}

@test "reports unknown OSGi port and database when portal-ext.properties is missing" {
    _make_fixture
    rm "$BUNDLE/portal-ext.properties"

    run _status bash feature

    [ "$status" -eq 0 ]
    [ "$(_value OSGI_PORT)" = "unknown" ]
    [ "$(_value DB_BACKEND)" = "unknown" ]
    [ "$(_value DB_HOST)" = "unknown" ]
    [ "$(_value DB_USER)" = "unknown" ]
    [ "$(_value DB_PASSWORD_SET)" = "no" ]
}

@test "never prints the database password" {
    _make_fixture

    run _status bash feature

    [ "$status" -eq 0 ]
    [ -z "$(printf '%s' "$output" | grep -F "$SECRET" || true)" ]
    [ "$(_value DB_PASSWORD_SET)" = "yes" ]
    [ -z "$(grep "$SECRET" "$STDERR_FILE" || true)" ]
}

@test "never prints a password embedded in a mysql jdbc url" {
    _make_fixture
    cat > "$BUNDLE/portal-ext.properties" <<PROPS
jdbc.default.driverClassName=com.mysql.cj.jdbc.Driver
jdbc.default.url=jdbc:mysql://user:$SECRET@dbhost:3306/db
jdbc.default.username=user
PROPS

    run _status bash feature

    [ "$status" -eq 0 ]
    [ -z "$(printf '%s' "$output" | grep -F "$SECRET" || true)" ]
    [ -z "$(grep -F "$SECRET" "$STDERR_FILE" || true)" ]
    [ "$(_value DB_BACKEND)" = "mysql" ]
    [ "$(_value DB_HOST)" = "dbhost" ]
    [ "$(_value DB_PORT)" = "3306" ]
    [ "$(_value DB_NAME)" = "db" ]
}

@test "reports DB_PASSWORD_SET=yes when the password line has spaces around the equals sign" {
    _make_fixture
    sed -i "s/^jdbc.default.password=/jdbc.default.password = /" "$BUNDLE/portal-ext.properties"

    run _status bash feature

    [ "$(_value DB_PASSWORD_SET)" = "yes" ]
}

@test "reports unknown host, port and name for the hypersonic backend" {
    _make_fixture
    cat > "$BUNDLE/portal-ext.properties" <<PROPS
jdbc.default.driverClassName=org.hsqldb.jdbcDriver
jdbc.default.url=jdbc:hsqldb:file:data/hypersonic/lportal
jdbc.default.username=sa
PROPS

    run _status bash feature

    [ "$status" -eq 0 ]
    [ "$(_value DB_BACKEND)" = "hypersonic" ]
    [ "$(_value DB_HOST)" = "unknown" ]
    [ "$(_value DB_PORT)" = "unknown" ]
    [ "$(_value DB_NAME)" = "unknown" ]
}

@test "ignores a commented-out AJP connector in server.xml" {
    _make_fixture
    printf '<Server port="8019">\n<Connector port="8094" protocol="HTTP/1.1"/>\n<!--\n<Connector protocol="AJP/1.3" port="8023"/>\n-->\n</Server>\n' > "$BUNDLE/tomcat-x/conf/server.xml"

    run _status bash feature

    [ "$(_value HTTP_PORT)" = "8094" ]
    [ "$(_value AJP_PORT)" = "unknown" ]
}

@test "reports DB_PASSWORD_SET=no when no password is configured" {
    _make_fixture
    sed -i '/^jdbc.default.password=/d' "$BUNDLE/portal-ext.properties"

    run _status bash feature

    [ "$(_value DB_PASSWORD_SET)" = "no" ]
}

@test "every stdout line is a KEY=value line" {
    _make_fixture
    rm "$BUNDLE/.lp-bundle-meta"

    run _status bash feature

    local stray
    stray=$(printf '%s\n' "$output" | grep -v '^[A-Z_][A-Z_]*=' || true)
    [ -z "$stray" ]
}

@test "does not write to the bundle or the worktree" {
    _make_fixture
    _commit two
    local before after
    before=$(_digest "$BUNDLE" "$WT")

    run _status bash feature
    after=$(_digest "$BUNDLE" "$WT")

    [ "$status" -eq 0 ]
    [ "$before" = "$after" ]
}

@test "uses the worktree containing the current directory when no branch is given" {
    _make_fixture

    cd "$WT"
    run bash "$STATUS_SCRIPT"

    [ "$status" -eq 0 ]
    [ "$(_value BRANCH)" = "feature" ]
    [ "$(_value BUNDLE_STATE)" = "fresh" ]
}

@test "fails with empty stdout when the branch cannot be resolved" {
    _make_fixture

    cd "$TEST_HOME"
    run _status bash

    [ "$status" -eq 1 ]
    [ -z "$output" ]
}

@test "fails with empty stdout when the worktree does not exist" {
    _make_fixture

    run _status bash nosuchbranch

    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [ -s "$STDERR_FILE" ]
}

@test "fails with empty stdout when the bundle directory does not exist" {
    _make_fixture
    rm -rf "$BUNDLE"

    run _status bash feature

    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [ -s "$STDERR_FILE" ]
}

@test "rejects an unknown option with empty stdout" {
    _make_fixture

    run _status bash --lp-bogus-flag

    [ "$status" -ne 0 ]
    [ -z "$output" ]
}

@test "prints identical output under zsh" {
    command -v zsh >/dev/null 2>&1 || skip "zsh not installed"
    _make_fixture
    _commit two

    run _status bash feature
    local bash_output="$output"
    run _status zsh feature

    [ "$status" -eq 0 ]
    [ "$output" = "$bash_output" ]
    [ "$(_value BUNDLE_STATE)" = "stale-ahead" ]
}

@test "bundle status is a banner-free query command" {
    source "$_LP_SCRIPTS_DIR/lib/init.sh"

    _lp_is_query_cmd "bundle/status"
    _lp_is_query_cmd "worktree/path"
    _lp_is_query_cmd "modules/changed"
    run _lp_is_query_cmd "bundle/build"
    [ "$status" -eq 1 ]
    run _lp_is_query_cmd "bundle/stat"
    [ "$status" -eq 1 ]
}
