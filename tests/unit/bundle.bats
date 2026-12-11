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
        if [[ "$*" == *"compose"* && "$*" == *"up"* ]]; then exit 1; fi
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
