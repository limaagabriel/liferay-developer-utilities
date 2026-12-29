#!/usr/bin/env bats

load "../command_helper"

setup() {
    lp_command_setup
}

teardown() {
    lp_command_teardown
}

@test "reset.sh stops before resetting when the bundle directory is missing" {
    run "$_LP_SCRIPTS_DIR/commands/bundle/reset.sh" -y aaa

    [ "$status" -ne 0 ]
    [[ "$output" != *"Resetting"* ]]
}

@test "properties.sh stops without running further steps when the bundle dir can't be created" {
    if [[ "$(id -u)" -eq 0 ]]; then
        skip "permissions are not enforced when running as root"
    fi

    _lp_write_worktree_properties "$HOME/dev/projects/liferay-portal" "$HOME/dev/bundles/aaa"
    mkdir -p "$HOME/dev/bundles"
    chmod a-w "$HOME/dev/bundles"

    run "$_LP_SCRIPTS_DIR/commands/bundle/properties.sh" master

    chmod u+w "$HOME/dev/bundles"

    [ "$status" -ne 0 ]
    [[ "$output" != *"[2/"* ]]
}

@test "properties.sh stops before configuring ports when starting mysql fails" {
    _lp_write_worktree_properties "$HOME/dev/projects/liferay-portal" "$HOME/dev/bundles/master"
    export ENABLE_PORT_OFFSET=yes
    lp_stub docker '
        if [[ "$1" == "run" ]]; then exit 1; fi
        exit 0
    '

    run "$_LP_SCRIPTS_DIR/commands/bundle/properties.sh" -d mysql master

    [ "$status" -ne 0 ]
    [[ "$output" == *"Starting MySQL"* ]]
    [[ "$output" != *"Using port offset"* ]]
    [[ "$output" != *"Ports configured"* ]]
}

@test "refresh.sh stops before ant deploy when portal setup fails" {
    _lp_write_worktree_properties "$HOME/dev/projects/liferay-portal" "$HOME/dev/bundles/master"
    mkdir -p "$HOME/dev/bundles/master"
    lp_stub ant '
        if [[ "$*" == *"setup-profile-dxp"* ]]; then exit 1; fi
        exit 0
    '

    run "$_LP_SCRIPTS_DIR/commands/bundle/refresh.sh" master

    [ "$status" -ne 0 ]
    ! grep -q "ant deploy" "$CALLS_LOG"
}

setup_server_xml() {
    mkdir -p "$BUNDLE_DIR/tomcat-9.0.1/conf"
    cat > "$BUNDLE_DIR/tomcat-9.0.1/conf/server.xml" <<'XML'
<Server port="8005" shutdown="SHUTDOWN">
    <Service name="Catalina">
        <Connector port="8080"
                   protocol="HTTP/1.1"
                   connectionTimeout="20000"
                   redirectPort="8443" />
        <Connector
            protocol="AJP/1.3"
            port="8009" />
        <Connector SSLEnabled="true"
            port="${https.port}"
            scheme="https" />
    </Service>
</Server>
XML
}

@test "lp_bundle_tomcat_dir echoes the tomcat dir of the bundle and nothing when absent" {
    source "$_LP_SCRIPTS_DIR/lib/bundle.sh"
    BUNDLE_DIR="$HOME/bundle"
    mkdir -p "$BUNDLE_DIR/data"

    run lp_bundle_tomcat_dir
    [ -z "$output" ]

    mkdir -p "$BUNDLE_DIR/tomcat-9.0.1"
    run lp_bundle_tomcat_dir
    [ "$output" = "$BUNDLE_DIR/tomcat-9.0.1" ]
}

@test "lp_bundle_tomcat_dir accepts an explicit bundle dir" {
    source "$_LP_SCRIPTS_DIR/lib/bundle.sh"
    mkdir -p "$HOME/other/tomcat-10"

    run lp_bundle_tomcat_dir "$HOME/other"

    [ "$output" = "$HOME/other/tomcat-10" ]
}

@test "lp_bundle_server_xml_port reads each kind, including attributes on separate lines" {
    source "$_LP_SCRIPTS_DIR/lib/bundle.sh"
    BUNDLE_DIR="$HOME/bundle"
    setup_server_xml

    run lp_bundle_server_xml_port shutdown
    [ "$status" -eq 0 ]
    [ "$output" = "8005" ]

    run lp_bundle_server_xml_port http
    [ "$output" = "8080" ]

    run lp_bundle_server_xml_port ajp
    [ "$output" = "8009" ]
}

@test "lp_bundle_server_xml_port reads the https port when redirectPort comes before port" {
    source "$_LP_SCRIPTS_DIR/lib/bundle.sh"
    BUNDLE_DIR="$HOME/bundle"
    mkdir -p "$BUNDLE_DIR/tomcat-9.0.1/conf"
    cat > "$BUNDLE_DIR/tomcat-9.0.1/conf/server.xml" <<'XML'
<Server port="8005">
    <Connector redirectPort="8443" port="8080" protocol="HTTP/1.1" />
    <Connector
        redirectPort="8443"
        protocol="org.apache.coyote.http11.Http11NioProtocol"
        port="8444"
        SSLEnabled="true" />
</Server>
XML

    run lp_bundle_server_xml_port https
    [ "$status" -eq 0 ]
    [ "$output" = "8444" ]

    run lp_bundle_server_xml_port http
    [ "$output" = "8080" ]
}

@test "lp_bundle_server_xml_port prints nothing and fails for a placeholder value" {
    source "$_LP_SCRIPTS_DIR/lib/bundle.sh"
    BUNDLE_DIR="$HOME/bundle"
    setup_server_xml

    run lp_bundle_server_xml_port https

    [ "$status" -ne 0 ]
    [ -z "$output" ]
}

@test "lp_bundle_server_xml_port fails for an unknown kind or a missing server.xml" {
    source "$_LP_SCRIPTS_DIR/lib/bundle.sh"
    BUNDLE_DIR="$HOME/bundle"
    mkdir -p "$BUNDLE_DIR"

    run lp_bundle_server_xml_port http
    [ "$status" -ne 0 ]

    setup_server_xml
    run lp_bundle_server_xml_port osgi
    [ "$status" -ne 0 ]
    [ -z "$output" ]
}

@test "lp_get_property echoes the value of the first matching key" {
    source "$_LP_SCRIPTS_DIR/lib/bundle.sh"
    printf 'a.b=1\nc=x=y\n' > "$HOME/p.properties"

    run lp_get_property "$HOME/p.properties" "c"
    [ "$output" = "x=y" ]

    run lp_get_property "$HOME/p.properties" "a.b"
    [ "$output" = "1" ]
}

@test "lp_get_property prints nothing for an absent key and fails for a missing file" {
    source "$_LP_SCRIPTS_DIR/lib/bundle.sh"
    printf 'a=1\n' > "$HOME/p.properties"

    run lp_get_property "$HOME/p.properties" "b"
    [ -z "$output" ]

    run lp_get_property "$HOME/none.properties" "a"
    [ "$status" -ne 0 ]
}

@test "lp_bundle_server_xml_port ignores commented-out elements, including multi-line comments" {
    source "$_LP_SCRIPTS_DIR/lib/bundle.sh"
    BUNDLE_DIR="$HOME/bundle"
    mkdir -p "$BUNDLE_DIR/tomcat-9.0.1/conf"
    cat > "$BUNDLE_DIR/tomcat-9.0.1/conf/server.xml" <<'XML'
<Server port="8005">
    <!-- <Connector port="7070" protocol="HTTP/1.1" /> -->
    <Connector port="8080" protocol="HTTP/1.1" />
    <!-- Define an AJP 1.3 Connector on port 8009 -->
    <!--
    <Connector protocol="AJP/1.3"
               port="8023"
               />
    -->
</Server>
XML

    run lp_bundle_server_xml_port http
    [ "$status" -eq 0 ]
    [ "$output" = "8080" ]

    run lp_bundle_server_xml_port ajp
    [ "$status" -ne 0 ]
    [ -z "$output" ]
}

@test "lp_get_property accepts whitespace around the equals sign" {
    source "$_LP_SCRIPTS_DIR/lib/bundle.sh"
    printf 'a.b = 1\n  jdbc.default.password  =  s3 cret\nab=2\n' > "$HOME/p.properties"

    run lp_get_property "$HOME/p.properties" "a.b"
    [ "$output" = "1" ]

    run lp_get_property "$HOME/p.properties" "jdbc.default.password"
    [ "$output" = "s3 cret" ]

    run lp_get_property "$HOME/p.properties" "a"
    [ -z "$output" ]
}

_write_feature_offset() {
    mkdir -p "$BUNDLES_DIR/feature"
    echo "$1" > "$BUNDLES_DIR/feature/$_LP_BUNDLE_OFFSET_FILE"
}

_source_port_lib() {
    source "$_LP_SCRIPTS_DIR/lib/output.sh"
    source "$_LP_SCRIPTS_DIR/lib/bundle.sh"
}

@test "lp_bundle_port moves every port by PORT_BASELINE minus 8080 when offsets are on" {
    BUNDLES_DIR="$HOME/dev/bundles"
    _source_port_lib
    export ENABLE_PORT_OFFSET=yes PORT_BASELINE=8100
    _write_feature_offset 20

    run lp_bundle_port http master
    [ "$output" = "8100" ]

    run lp_bundle_port http feature
    [ "$output" = "8120" ]

    run lp_bundle_port osgi feature
    [ "$output" = "11351" ]
}

@test "lp_bundle_port ignores PORT_BASELINE when offsets are off" {
    BUNDLES_DIR="$HOME/dev/bundles"
    _source_port_lib
    export ENABLE_PORT_OFFSET=no PORT_BASELINE=8100
    _write_feature_offset 20

    run lp_bundle_port http master
    [ "$output" = "8080" ]

    run lp_bundle_port http feature
    [ "$output" = "8100" ]

    run lp_bundle_port osgi master
    [ "$output" = "11311" ]
}

@test "lp_bundle_port keeps the default ports when PORT_BASELINE is unset, empty or 8080" {
    BUNDLES_DIR="$HOME/dev/bundles"
    _source_port_lib
    export ENABLE_PORT_OFFSET=yes
    _write_feature_offset 20
    unset PORT_BASELINE

    run lp_bundle_port http master
    [ "$output" = "8080" ]

    PORT_BASELINE="" run lp_bundle_port http feature
    [ "$output" = "8100" ]

    PORT_BASELINE=8080 run lp_bundle_port http feature
    [ "$output" = "8100" ]
}

@test "lp_bundle_port fails for an unknown kind" {
    BUNDLES_DIR="$HOME/dev/bundles"
    _source_port_lib
    export ENABLE_PORT_OFFSET=yes

    run lp_bundle_port nope master

    [ "$status" -ne 0 ]
    [ -z "$output" ]
}

@test "lp_bundle_port_table shifts every kind once" {
    BUNDLES_DIR="$HOME/dev/bundles"
    _source_port_lib
    export ENABLE_PORT_OFFSET=yes PORT_BASELINE=8100

    run lp_bundle_port_table master

    [ "$status" -eq 0 ]
    [[ "$output" == *$'http\t8100'* ]]
    [[ "$output" == *$'jpda\t8020'* ]]
    [[ "$output" == *$'osgi\t11331'* ]]
}

@test "lp_port_baseline_range derives the bounds from the port kinds" {
    _source_port_lib

    run lp_port_baseline_range

    [ "$output" = "5104 30753" ]
}

@test "lp_port_shift accepts the edges of the baseline range" {
    _source_port_lib
    export ENABLE_PORT_OFFSET=yes

    PORT_BASELINE=5104 run lp_port_shift
    [ "$status" -eq 0 ]
    [ "$output" = "-2976" ]

    PORT_BASELINE=30753 run lp_port_shift
    [ "$status" -eq 0 ]
    [ "$output" = "22673" ]
}

@test "lp_port_shift rejects a baseline that is out of range or not a plain integer" {
    _source_port_lib
    export ENABLE_PORT_OFFSET=yes
    local bad

    for bad in 5103 30754 abc 08100 -20 99999999999999999999 "8100 " 'x[$(touch pwned)]'; do
        PORT_BASELINE="$bad" run lp_port_shift
        [ "$status" -ne 0 ]
        [[ "$output" == *"between 5104 and 30753"* ]]
    done
    [ ! -e pwned ]
}

@test "lp_port_shift does not validate PORT_BASELINE when offsets are off" {
    _source_port_lib
    export ENABLE_PORT_OFFSET=no

    PORT_BASELINE=abc run lp_port_shift

    [ "$status" -eq 0 ]
    [ "$output" = "0" ]
}

@test "lp_port adds the shift and the offset to the Liferay default" {
    _source_port_lib

    run lp_port https 20 20
    [ "$output" = "8483" ]

    run lp_port nope 0 0
    [ "$status" -ne 0 ]
}

@test "info.sh prints the shifted port of a bundle" {
    export ENABLE_PORT_OFFSET=yes PORT_BASELINE=8100
    _lp_write_worktree_properties "$HOME/dev/projects/liferay-portal-feature" "$HOME/dev/bundles/feature"
    mkdir -p "$HOME/dev/bundles/feature"
    echo 20 > "$HOME/dev/bundles/feature/.worktree-port-offset"

    run "$_LP_SCRIPTS_DIR/commands/bundle/info.sh" feature

    [ "$status" -eq 0 ]
    [[ "$output" == *"8120"* ]]
}

@test "info.sh, list.sh, env.sh and worktree list.sh stop with one error for an invalid PORT_BASELINE" {
    export ENABLE_PORT_OFFSET=yes PORT_BASELINE=abc
    mkdir -p "$HOME/dev/bundles/master"
    local script
    for script in bundle/info.sh bundle/list.sh bundle/env.sh worktree/list.sh; do
        run "$_LP_SCRIPTS_DIR/commands/$script"
        [ "$status" -ne 0 ]
        [ "$(grep -c "Invalid PORT_BASELINE" <<< "$output")" -eq 1 ]
    done
}

setup_build() {
    BUILD_BUNDLE="$HOME/dev/bundles/master"
    _lp_write_worktree_properties "$HOME/dev/projects/liferay-portal" "$BUILD_BUNDLE"
    mkdir -p "$BUILD_BUNDLE"
    : > "$BUILD_BUNDLE/old-build"
    echo "DEFAULT_DATABASE=\"$1\"" >> "$XDG_CONFIG_HOME/lp/config"
    lp_stub ant 0
}

run_build_command() {
    run "$_LP_SCRIPTS_DIR/commands/bundle/build.sh" "$@" master
}

calls_of() {
    grep -E "^($1) " "$CALLS_LOG" || true
}

@test "build.sh with a failing engine keeps the old bundle and never runs ant" {
    setup_build hypersonic
    lp_stub docker 'echo "Cannot connect to the engine" >&2; exit 1'

    local db
    for db in mysql postgresql; do
        : > "$CALLS_LOG"

        run_build_command -y -d "$db"

        [ "$status" -ne 0 ]
        [[ "$output" == *"Cannot connect to the engine"* ]]
        [ -f "$BUILD_BUNDLE/old-build" ]
        [ -z "$(calls_of ant)" ]
    done
}

@test "build.sh checks the engine for DEFAULT_DATABASE when -d is absent" {
    local db
    for db in mysql postgresql; do
        setup_build "$db"
        : > "$CALLS_LOG"

        run_build_command -y

        [ "$status" -ne 0 ]
        [ -n "$(calls_of docker)" ]
        [ -f "$BUILD_BUNDLE/old-build" ]
        [ -z "$(calls_of ant)" ]
    done
}

@test "build.sh --from-base with a failing engine keeps the old bundle" {
    setup_build mysql
    mkdir -p "$HOME/dev/bundles/.base/base1"

    run_build_command -y --from-base base1 --no-refresh

    [ "$status" -ne 0 ]
    [ -f "$BUILD_BUNDLE/old-build" ]
}

@test "build.sh names a missing engine and keeps the old bundle" {
    setup_build mysql
    lp_hide_bins docker podman

    run_build_command -y

    [ "$status" -ne 0 ]
    [[ "$output" == *"podman is not installed"* ]]
    [ -f "$BUILD_BUNDLE/old-build" ]
    [ -z "$(calls_of ant)" ]
}

@test "build.sh -s still checks the engine when there is no bundle to skip" {
    setup_build mysql
    rm -rf "$BUILD_BUNDLE"

    run_build_command -s

    [ "$status" -ne 0 ]
    [ ! -d "$BUILD_BUNDLE" ]
    [ -z "$(calls_of ant)" ]
}

@test "build.sh -s that skips the build makes no engine call" {
    setup_build mysql

    run_build_command -s

    [ "$status" -eq 0 ]
    [[ "$output" == *"Skipping build"* ]]
    [ -z "$(calls_of 'docker|podman|flatpak-spawn')" ]
}

@test "build.sh for Hypersonic builds without an engine call" {
    setup_build mysql

    run_build_command -y -d hypersonic

    [ "$status" -eq 0 ]
    [ -n "$(calls_of ant)" ]
    [ -z "$(calls_of 'docker|podman|flatpak-spawn')" ]
}

@test "build.sh for the default Hypersonic database makes no engine call" {
    setup_build hypersonic

    run_build_command -y

    [ "$status" -eq 0 ]
    [ -n "$(calls_of ant)" ]
    [ -z "$(calls_of 'docker|podman|flatpak-spawn')" ]
}

@test "build.sh with a working engine goes on to build" {
    setup_build mysql
    lp_stub docker 0

    run_build_command -y

    [ "$status" -eq 0 ]
    [ ! -e "$BUILD_BUNDLE/old-build" ]
    [ -n "$(calls_of ant)" ]
}
