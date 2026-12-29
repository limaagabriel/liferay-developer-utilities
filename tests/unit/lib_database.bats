#!/usr/bin/env bats

setup() {
    load '../test_helper'
    unset CONTAINER_ENGINE
    source "$_LP_SCRIPTS_DIR/lib/output.sh"

    TMP_BUNDLE="$(mktemp -d)"
    PROPERTIES_FILE="$TMP_BUNDLE/portal-ext.properties"

    lp_branch_vars() { BUNDLE_DIR="$TMP_BUNDLE"; }
    export _LP_TOOLBOX_MARKER="$TMP_BUNDLE/no-toolboxenv"
    docker() { return 1; }
    podman() { return 1; }
    flatpak-spawn() { return 1; }

    source "$_LP_SCRIPTS_DIR/lib/database.sh"
}

teardown() {
    rm -rf "$TMP_BUNDLE"
}

@test "lp_database_backend returns mysql when jdbc.default.driverClassName is uncommented" {
    cat > "$PROPERTIES_FILE" <<EOF
jdbc.default.driverClassName=com.mysql.cj.jdbc.Driver
jdbc.default.url=jdbc:mysql://localhost:3307/test
EOF
    run lp_database_backend "test-branch"
    [ "$status" -eq 0 ]
    [ "$output" = "mysql" ]
}

@test "lp_database_backend returns postgresql when jdbc.default.driverClassName is org.postgresql.Driver" {
    cat > "$PROPERTIES_FILE" <<EOF
jdbc.default.driverClassName=org.postgresql.Driver
jdbc.default.url=jdbc:postgresql://localhost:5433/test
EOF
    run lp_database_backend "test-branch"
    [ "$status" -eq 0 ]
    [ "$output" = "postgresql" ]
}

@test "lp_database_backend returns postgresql when mysql is commented but postgresql is not" {
    cat > "$PROPERTIES_FILE" <<EOF
# jdbc.default.driverClassName=com.mysql.cj.jdbc.Driver
# jdbc.default.url=jdbc:mysql://localhost:3307/lportal
# jdbc.default.username=root
# jdbc.default.password=root
jdbc.default.driverClassName=org.postgresql.Driver
jdbc.default.url=jdbc:postgresql://localhost:5433/feature_xyz
jdbc.default.username=postgres
jdbc.default.password=postgres
EOF
    run lp_database_backend "test-branch"
    [ "$status" -eq 0 ]
    [ "$output" = "postgresql" ]
}

@test "lp_database_backend returns hypersonic when both blocks are commented (multi-block file)" {
    cat > "$PROPERTIES_FILE" <<EOF
# jdbc.default.driverClassName=com.mysql.cj.jdbc.Driver
# jdbc.default.url=jdbc:mysql://localhost:3307/lportal
# jdbc.default.username=root
# jdbc.default.password=root
# jdbc.default.driverClassName=org.postgresql.Driver
# jdbc.default.url=jdbc:postgresql://localhost:5433/lportal
# jdbc.default.username=postgres
# jdbc.default.password=postgres
EOF
    run lp_database_backend "test-branch"
    [ "$status" -eq 0 ]
    [ "$output" = "hypersonic" ]
}

@test "lp_database_backend returns hypersonic when jdbc.default.driverClassName is commented" {
    cat > "$PROPERTIES_FILE" <<EOF
# jdbc.default.driverClassName=com.mysql.cj.jdbc.Driver
EOF
    run lp_database_backend "test-branch"
    [ "$status" -eq 0 ]
    [ "$output" = "hypersonic" ]
}

@test "lp_database_backend returns hypersonic when jdbc properties absent" {
    cat > "$PROPERTIES_FILE" <<EOF
locale.default=en_US
EOF
    run lp_database_backend "test-branch"
    [ "$status" -eq 0 ]
    [ "$output" = "hypersonic" ]
}

@test "lp_database_backend errors when portal-ext.properties is missing" {
    run lp_database_backend "test-branch"
    [ "$status" -ne 0 ]
    [[ "$output" == *"portal-ext.properties not found"* ]]
}

@test "lp_database_unsupported prints info and returns 0" {
    run lp_database_unsupported "status"
    [ "$status" -eq 0 ]
    [[ "$output" == *"lp database status is not applicable to the hypersonic backend"* ]]
    [[ "$output" == *"Switch to MySQL with: lp database switch mysql"* ]]
}

@test "lp_database_status_line prints MySQL with schema name when jdbc.default.url has database" {
    cat > "$PROPERTIES_FILE" <<EOF
jdbc.default.driverClassName=com.mysql.cj.jdbc.Driver
jdbc.default.url=jdbc:mysql://localhost:3307/feature_xyz?useUnicode=true
EOF
    run lp_database_status_line "$PROPERTIES_FILE"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Current database: MySQL (feature_xyz)"* ]]
}

@test "lp_database_status_line prints MySQL without name when jdbc.default.url missing" {
    cat > "$PROPERTIES_FILE" <<EOF
jdbc.default.driverClassName=com.mysql.cj.jdbc.Driver
EOF
    run lp_database_status_line "$PROPERTIES_FILE"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Current database: MySQL"* ]]
}

@test "lp_database_status_line prints Hypersonic when driverClassName commented" {
    cat > "$PROPERTIES_FILE" <<EOF
# jdbc.default.driverClassName=com.mysql.cj.jdbc.Driver
EOF
    run lp_database_status_line "$PROPERTIES_FILE"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Current database: Hypersonic"* ]]
}

@test "lp_database_status_line prints PostgreSQL with schema name when jdbc.default.url has database" {
    cat > "$PROPERTIES_FILE" <<EOF
jdbc.default.driverClassName=org.postgresql.Driver
jdbc.default.url=jdbc:postgresql://localhost:5433/feature_xyz
EOF
    run lp_database_status_line "$PROPERTIES_FILE"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Current database: PostgreSQL (feature_xyz)"* ]]
}

@test "lp_database_status_line prints PostgreSQL without name when jdbc.default.url missing" {
    cat > "$PROPERTIES_FILE" <<EOF
jdbc.default.driverClassName=org.postgresql.Driver
EOF
    run lp_database_status_line "$PROPERTIES_FILE"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Current database: PostgreSQL"* ]]
}

@test "lp_database_status_line prints Hypersonic when only the org.postgresql.Driver is commented" {
    cat > "$PROPERTIES_FILE" <<EOF
# jdbc.default.driverClassName=org.postgresql.Driver
EOF
    run lp_database_status_line "$PROPERTIES_FILE"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Current database: Hypersonic"* ]]
}

@test "lp_get_property reads the driver class from portal-ext.properties" {
    cat > "$PROPERTIES_FILE" <<EOF
# jdbc.default.driverClassName=old
jdbc.default.driverClassName=org.postgresql.Driver
EOF
    run lp_get_property "$PROPERTIES_FILE" "jdbc.default.driverClassName"
    [ "$status" -eq 0 ]
    [ "$output" = "org.postgresql.Driver" ]
}

@test "lp_database_jdbc_url_parts splits a mysql url" {
    run lp_database_jdbc_url_parts "jdbc:mysql://localhost:3307/feature_xyz"
    [ "$status" -eq 0 ]
    [ "${lines[0]}" = "localhost" ]
    [ "${lines[1]}" = "3307" ]
    [ "${lines[2]}" = "feature_xyz" ]
}

@test "lp_database_jdbc_url_parts splits a postgresql url" {
    run lp_database_jdbc_url_parts "jdbc:postgresql://db.local:5433/feature_xyz"
    [ "${lines[0]}" = "db.local" ]
    [ "${lines[1]}" = "5433" ]
    [ "${lines[2]}" = "feature_xyz" ]
}

@test "lp_database_jdbc_url_parts leaves the port line empty when the url has none" {
    run lp_database_jdbc_url_parts "jdbc:mysql://localhost/feature_xyz"
    [ "$output" = $'localhost\n\nfeature_xyz' ]
}

@test "lp_database_jdbc_url_parts drops the query string from the name" {
    run lp_database_jdbc_url_parts "jdbc:mysql://localhost:3307/feature_xyz?useUnicode=true&a=b"
    [ "${lines[2]}" = "feature_xyz" ]
}

@test "lp_database_jdbc_url_parts leaves the name empty when the url has no path" {
    run lp_database_jdbc_url_parts "jdbc:mysql://localhost:3307"
    [ "${lines[0]}" = "localhost" ]
    [ "${lines[1]}" = "3307" ]
    [ -z "${lines[2]}" ]
}

@test "lp_database_jdbc_url_parts drops userinfo so the password never appears" {
    run lp_database_jdbc_url_parts "jdbc:mysql://user:p4ss@host.local:3306/db?useUnicode=true"
    [ "${lines[0]}" = "host.local" ]
    [ "${lines[1]}" = "3306" ]
    [ "${lines[2]}" = "db" ]
    [ -z "$(printf '%s' "$output" | grep -F p4ss || true)" ]
}

@test "lp_database_jdbc_url_parts drops userinfo whose password contains an at sign" {
    run lp_database_jdbc_url_parts "jdbc:mysql://user:p@ss@host.local/db"
    [ "$output" = $'host.local\n\ndb' ]
}

_fake_engine() {
    FAKE_ENGINE_SCRIPT="$1"
    lp_container() {
        echo "$*" >> "$TMP_BUNDLE/engine_calls"
        eval "$FAKE_ENGINE_SCRIPT"
    }
}

_use_driver() {
    echo "jdbc.default.driverClassName=$1" > "$PROPERTIES_FILE"
}

@test "a hypersonic branch makes no engine call" {
    _use_driver "org.hsqldb.jdbc.JDBCDriver"
    _fake_engine 'return 0'

    run lp_database_exists "test-branch"
    [ "$status" -eq 1 ]
    run lp_database_unchecked_reason "test-branch"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [ ! -e "$TMP_BUNDLE/engine_calls" ]
}

@test "lp_database_unchecked_reason says the engine did not answer" {
    _use_driver "com.mysql.cj.jdbc.Driver"
    _fake_engine 'return 1'

    run lp_database_unchecked_reason "test-branch"
    [ "$status" -eq 0 ]
    [ "$output" = "the container engine did not answer" ]
}

@test "lp_database_unchecked_reason says a stopped or missing container is not running" {
    _use_driver "com.mysql.cj.jdbc.Driver"
    for listed_by_ps_all in "echo mysql" "return 0"; do
        _fake_engine "[[ \"\$*\" != 'ps -a '* ]] || $listed_by_ps_all"

        run lp_database_unchecked_reason "test-branch"
        [ "$status" -eq 0 ]
        [ "$output" = "the mysql container is not running" ]
    done
}

@test "lp_database_unchecked_reason says the server did not answer" {
    _use_driver "org.postgresql.Driver"
    _fake_engine '[[ "$1" == "ps" ]] && echo postgresql'

    run lp_database_unchecked_reason "test-branch"
    [ "$status" -eq 0 ]
    [ "$output" = "the postgresql server did not answer" ]
}

@test "lp_database_unchecked_reason returns 1 when the server answers" {
    _use_driver "org.postgresql.Driver"
    _fake_engine '[[ "$1" != "ps" ]] || echo postgresql'

    run lp_database_unchecked_reason "test-branch"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
}
