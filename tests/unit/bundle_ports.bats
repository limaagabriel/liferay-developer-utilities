#!/usr/bin/env bats

load "../command_helper"

setup() {
    lp_command_setup
}

teardown() {
    lp_command_teardown
}

_lp_write_server_xml() {
    local shutdown="$1" http="$2" https="$3" ajp="$4"
    cat <<XML
<Server port="$shutdown" shutdown="SHUTDOWN">
  <Service name="Catalina">
    <Connector maxThreads="75" port="$http" protocol="HTTP/1.1"
               connectionTimeout="20000"
               redirectPort="$https"
               />
    <Connector executor="tomcatThreadPool" protocol="HTTP/1.1"
               connectionTimeout="20000"
               port="$http"
               redirectPort="$https"
               />
    <Connector port="$https" protocol="org.apache.coyote.http11.Http11NioProtocol"
               maxThreads="150" SSLEnabled="true"
               />
    <Connector protocol="HTTP/1.1"
               SSLEnabled="true"
               port="$https"
               />
    <Connector protocol="HTTP/1.1" />
    <Listener port="7777" className="HTTP/1.1"/>
    <Connector protocol="AJP/1.3"
               address="::1"
               port="$ajp"
               redirectPort="$https"
               />
    <Connector port="$ajp" protocol="AJP/1.3"
               redirectPort="$https"
               />
    <Connector protocol="AJP/1.3" />
    <Listener port="7777" className="AJP/1.3"/>
  </Service>
</Server>
XML
}

_lp_make_port_fixture() {
    local branch="${1:-feature}"
    local offset="${2:-3}"
    local bundle_dir="$HOME/dev/bundles/$branch"

    _lp_write_worktree_properties "$HOME/dev/projects/liferay-portal-$branch" "$bundle_dir"
    mkdir -p "$bundle_dir/tomcat-x/bin" "$bundle_dir/tomcat-x/conf"
    echo "module.framework.properties.osgi.console=localhost:11312" > "$bundle_dir/portal-ext.properties"
    printf 'export JPDA_ADDRESS=localhost:8000\nJPDA_ADDRESS="8000"\n' > "$bundle_dir/tomcat-x/bin/setenv.sh"
    _lp_write_server_xml 8005 8080 8443 8009 > "$bundle_dir/tomcat-x/conf/server.xml"
    echo "$offset" > "$bundle_dir/.worktree-port-offset"
    lp_stub nc 1
}

_lp_set_property() {
    run bash -c 'source "$_LP_SCRIPTS_DIR/lib/output.sh"; source "$_LP_SCRIPTS_DIR/lib/bundle.sh"; lp_set_property "$@"' _ "$@"
}

@test "lp_set_property creates a missing file" {
    _lp_set_property "$TEST_HOME/new.properties" a.b 1

    [ "$status" -eq 0 ]
    [ "$(cat "$TEST_HOME/new.properties")" = "a.b=1" ]
}

@test "lp_set_property starts a new line when the file has no trailing newline" {
    printf 'first=1' > "$TEST_HOME/f.properties"

    _lp_set_property "$TEST_HOME/f.properties" a.b 2

    [ "$status" -eq 0 ]
    [ "$(cat "$TEST_HOME/f.properties")" = $'first=1\na.b=2' ]
}

@test "lp_set_property treats dots in the key literally" {
    printf 'axb=1\na.b=old\n' > "$TEST_HOME/f.properties"

    _lp_set_property "$TEST_HOME/f.properties" a.b new

    [ "$status" -eq 0 ]
    [ "$(cat "$TEST_HOME/f.properties")" = $'axb=1\na.b=new' ]
}

@test "lp_set_property is idempotent" {
    printf 'x=1\n' > "$TEST_HOME/f.properties"

    _lp_set_property "$TEST_HOME/f.properties" a.b 1
    _lp_set_property "$TEST_HOME/f.properties" a.b 1

    [ "$(grep -c '^a\.b=' "$TEST_HOME/f.properties")" -eq 1 ]
    [ "$(wc -l < "$TEST_HOME/f.properties")" -eq 2 ]
}

@test "lp_set_property fails when the file is not writable" {
    if [[ "$(id -u)" -eq 0 ]]; then
        skip "permissions are not enforced when running as root"
    fi
    printf 'x=1\n' > "$TEST_HOME/f.properties"
    chmod a-w "$TEST_HOME/f.properties"

    _lp_set_property "$TEST_HOME/f.properties" a.b 1

    [ "$status" -ne 0 ]
    [ "$(cat "$TEST_HOME/f.properties")" = "x=1" ]
}

@test "ports.sh is idempotent and writes offset ports once" {
    _lp_make_port_fixture feature 3
    local bundle_dir="$HOME/dev/bundles/feature"

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature
    [ "$status" -eq 0 ]
    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature
    [ "$status" -eq 0 ]

    local ext="$bundle_dir/portal-ext.properties"
    local setenv="$bundle_dir/tomcat-x/bin/setenv.sh"
    [ "$(grep -c '^module.framework.properties.osgi.console=localhost:11314$' "$ext")" -eq 1 ]
    [ "$(grep -c '^portal.instance.inet.socket.address=localhost:8083$' "$ext")" -eq 1 ]
    [ "$(grep -c '^JPDA_ADDRESS="localhost:8003"$' "$setenv")" -eq 1 ]
    [ "$(grep -c 'JPDA_ADDRESS' "$setenv")" -eq 1 ]
    [ "$(grep -c 'export JPDA_ADDRESS' "$setenv")" -eq 0 ]
    grep -q '<Server port="8008"' "$bundle_dir/tomcat-x/conf/server.xml"
}

@test "ports.sh moves every tomcat port in multi-line connectors and is idempotent" {
    _lp_make_port_fixture feature 3
    local server_xml="$HOME/dev/bundles/feature/tomcat-x/conf/server.xml"
    local expected="$TEST_HOME/expected-server.xml"
    _lp_write_server_xml 8008 8083 8446 8012 > "$expected"

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature
    [ "$status" -eq 0 ]
    diff "$expected" "$server_xml"

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature
    [ "$status" -eq 0 ]
    diff "$expected" "$server_xml"
}

@test "ports.sh stops without reporting success when portal-ext.properties can't be written" {
    if [[ "$(id -u)" -eq 0 ]]; then
        skip "permissions are not enforced when running as root"
    fi
    _lp_make_port_fixture feature 3
    chmod a-w "$HOME/dev/bundles/feature/portal-ext.properties"

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature

    [ "$status" -ne 0 ]
    [[ "$output" != *"Ports configured"* ]]
}

@test "ports.sh writes Arquillian and DataGuard configs under the real connector PIDs" {
    _lp_make_port_fixture feature 3
    local configs="$HOME/dev/bundles/feature/osgi/configs"

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature

    [ "$status" -eq 0 ]
    [ "$(cat "$configs/com.liferay.arquillian.extension.junit.bridge.connector.ArquillianConnector.config")" = 'port="32766"' ]
    [ "$(cat "$configs/com.liferay.data.guard.connector.DataGuardConnector.config")" = 'port="42766"' ]
}

@test "ports.sh removes the old wrong-name Arquillian and DataGuard configs" {
    _lp_make_port_fixture feature 3
    local configs="$HOME/dev/bundles/feature/osgi/configs"
    mkdir -p "$configs"
    echo 'port="1"' > "$configs/com.liferay.arquillian.extension.portal.configuration.ArquillianConnector.config"
    echo 'port="2"' > "$configs/com.liferay.portal.dataguard.configuration.DataGuardConnector.config"

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature

    [ "$status" -eq 0 ]
    [ ! -e "$configs/com.liferay.arquillian.extension.portal.configuration.ArquillianConnector.config" ]
    [ ! -e "$configs/com.liferay.portal.dataguard.configuration.DataGuardConnector.config" ]
}

_lp_touch_osgi_jar() {
    local jar_dir="$HOME/dev/bundles/feature/osgi/portal"
    mkdir -p "$jar_dir"
    touch "$jar_dir/$1"
}

_lp_es_config() {
    echo "$HOME/dev/bundles/feature/osgi/configs/com.liferay.portal.search.$1.configuration.ElasticsearchConfiguration.config"
}

@test "ports.sh configures the ES8 sidecar on offset ports bound to loopback" {
    _lp_make_port_fixture feature 3
    _lp_touch_osgi_jar com.liferay.portal.search.elasticsearch8.impl.jar
    mkdir -p "$(dirname "$(_lp_es_config elasticsearch8)")"
    echo 'productionModeEnabled="false"' > "$(_lp_es_config elasticsearch8)"

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature

    local config
    config=$(_lp_es_config elasticsearch8)
    [ "$status" -eq 0 ]
    [ ! -e "$(_lp_es_config elasticsearch7)" ]
    [ "$(grep -c '^sidecarHttpPort="9204"$' "$config")" -eq 1 ]
    [ "$(grep -c '^transportTcpPort="9304"$' "$config")" -eq 1 ]
    [ "$(grep -c '^networkBindHost="127.0.0.1"$' "$config")" -eq 1 ]
    [ "$(grep -c '^networkPublishHost="127.0.0.1"$' "$config")" -eq 1 ]
    [ "$(grep -c '^productionModeEnabled="false"$' "$config")" -eq 1 ]
}

@test "ports.sh configures the ES7 sidecar when only the ES7 engine jar exists" {
    _lp_make_port_fixture feature 3
    _lp_touch_osgi_jar com.liferay.portal.search.elasticsearch7.impl.jar

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature

    [ "$status" -eq 0 ]
    [ ! -e "$(_lp_es_config elasticsearch8)" ]
    [ "$(grep -c '^sidecarHttpPort="9204"$' "$(_lp_es_config elasticsearch7)")" -eq 1 ]
}

@test "ports.sh ignores the commerce elasticsearch7 jar when detecting an ES8 bundle" {
    _lp_make_port_fixture feature 3
    _lp_touch_osgi_jar com.liferay.portal.search.elasticsearch8.impl.jar
    _lp_touch_osgi_jar com.liferay.commerce.elasticsearch7.jar

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature

    [ "$status" -eq 0 ]
    [ -f "$(_lp_es_config elasticsearch8)" ]
    [ ! -e "$(_lp_es_config elasticsearch7)" ]
}

@test "ports.sh skips search config without an engine jar" {
    _lp_make_port_fixture feature 3

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature

    [ "$status" -eq 0 ]
    [ ! -e "$(_lp_es_config elasticsearch7)" ]
    [ ! -e "$(_lp_es_config elasticsearch8)" ]
}

@test "ports.sh does not duplicate search config keys when run twice" {
    _lp_make_port_fixture feature 3
    _lp_touch_osgi_jar com.liferay.portal.search.elasticsearch8.impl.jar

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature
    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature

    [ "$status" -eq 0 ]
    [ "$(wc -l < "$(_lp_es_config elasticsearch8)")" -eq 4 ]
}

_lp_ports_at() {
    local base
    for base in 8080 8443 8005 8009 11311 9201 9301 32763 42763 4000 8000; do
        echo $((base + $1))
    done
}

_lp_claim_offsets() {
    local offset
    for offset in "$@"; do
        mkdir -p "$HOME/dev/bundles/other$offset"
        echo "$offset" > "$HOME/dev/bundles/other$offset/.worktree-port-offset"
    done
}

_lp_fresh_port_fixture() {
    _lp_make_port_fixture feature 3
    rm "$HOME/dev/bundles/feature/.worktree-port-offset"
}

@test "ports.sh skips an offset whose ajp port is busy" {
    _lp_fresh_port_fixture
    lp_stub nc '[[ "${@: -1}" == 8019 ]] && exit 0; exit 1'

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature

    [ "$status" -eq 0 ]
    [ "$(cat "$HOME/dev/bundles/feature/.worktree-port-offset")" = "20" ]
}

@test "ports.sh picks offset 10 first when nothing is claimed or busy" {
    _lp_fresh_port_fixture
    lp_stub nc 1

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature

    [ "$status" -eq 0 ]
    [ "$(cat "$HOME/dev/bundles/feature/.worktree-port-offset")" = "10" ]
}

@test "ports.sh picks an offset sharing no port with master or other claimed offsets" {
    _lp_fresh_port_fixture
    _lp_claim_offsets 10 20 30 40

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature

    [ "$status" -eq 0 ]
    local chosen taken
    chosen=$(cat "$HOME/dev/bundles/feature/.worktree-port-offset")
    [ $((chosen % 10)) -eq 0 ]
    [ "$chosen" -gt 40 ]
    taken=" $(for offset in 0 10 20 30 40; do _lp_ports_at "$offset"; done | tr '\n' ' ') "
    for port in $(_lp_ports_at "$chosen"); do
        [[ "$taken" != *" $port "* ]]
    done
}

@test "ports.sh skips offset 80 because its jpda port is master's http port" {
    _lp_fresh_port_fixture
    lp_stub nc 'case "${@: -1}" in 8019|8029|8039|8049|8059|8069|8079) exit 0 ;; esac; exit 1'

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature

    [ "$status" -eq 0 ]
    [ "$(cat "$HOME/dev/bundles/feature/.worktree-port-offset")" = "90" ]
}

@test "ports.sh fails when every step-10 offset is busy or clashing" {
    _lp_fresh_port_fixture
    _lp_claim_offsets 10 20 30 40 50 60 70
    lp_stub nc 1

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature

    [ "$status" -ne 0 ]
    [[ "$output" == *"No free port offset"* ]]
    [ ! -e "$HOME/dev/bundles/feature/.worktree-port-offset" ]
}

@test "ports.sh reuses an existing offset file unchanged" {
    _lp_make_port_fixture feature 7
    _lp_claim_offsets 1 2 3

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature

    [ "$status" -eq 0 ]
    [ "$(cat "$HOME/dev/bundles/feature/.worktree-port-offset")" = "7" ]
}

@test "ports.sh fails without writing an offset file when no offset is free" {
    _lp_fresh_port_fixture
    lp_stub nc 0

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature

    [ "$status" -ne 0 ]
    [[ "$output" == *"No free port offset"* ]]
    [[ "$output" != *"Ports configured"* ]]
    [ ! -e "$HOME/dev/bundles/feature/.worktree-port-offset" ]
}

_lp_feature_worktree() {
    echo "$HOME/dev/projects/liferay-portal-feature"
}

@test "ports.sh points the worktree's test.<user>.properties at the offset portal and Arquillian port" {
    _lp_make_port_fixture feature 3
    local properties="$(_lp_feature_worktree)/test.testuser.properties"
    printf 'test.url=http://remote:8080\nkeep.me=1\n' > "$properties"

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature

    [ "$status" -eq 0 ]
    [[ "$output" == *"$properties"* ]]
    [ "$(grep -c '^default.portal.url=http://localhost:8083$' "$properties")" -eq 1 ]
    [ "$(grep -c '^instance.url=http://localhost:8083$' "$properties")" -eq 1 ]
    [ "$(grep -c '^test.url=http://localhost:8083$' "$properties")" -eq 1 ]
    [ "$(grep -c '^systemProp.liferay.arquillian.port=32766$' "$properties")" -eq 1 ]
    [ "$(grep -c '^keep.me=1$' "$properties")" -eq 1 ]
}

@test "ports.sh updates an existing .gradle/gradle.properties and never creates one" {
    _lp_make_port_fixture feature 3
    local gradle_dir="$(_lp_feature_worktree)/.gradle"

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature
    [ "$status" -eq 0 ]
    [ ! -e "$gradle_dir/gradle.properties" ]

    printf 'org.gradle.daemon=false\n' > "$gradle_dir/gradle.properties"
    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature

    [ "$status" -eq 0 ]
    [[ "$output" == *"$gradle_dir/gradle.properties"* ]]
    [ "$(grep -c '^systemProp.liferay.arquillian.port=32766$' "$gradle_dir/gradle.properties")" -eq 1 ]
    [ "$(grep -c '^org.gradle.daemon=false$' "$gradle_dir/gradle.properties")" -eq 1 ]
}

@test "ports.sh writes a Gradle init script that moves the integration Tomcat to the offset http port" {
    _lp_make_port_fixture feature 3
    local init_script="$(_lp_feature_worktree)/.gradle/init.d/worktree-ports.gradle"
    local expected="$TEST_HOME/expected.gradle"
    printf '%s\n' \
        'allprojects {' \
        $'\tafterEvaluate { project ->' \
        $'\t\tdef extension = project.extensions.findByName("testIntegrationTomcat")' \
        '' \
        $'\t\tif (extension != null) {' \
        $'\t\t\textension.portNumber = 8083' \
        $'\t\t}' \
        $'\t}' \
        '}' > "$expected"

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature

    [ "$status" -eq 0 ]
    [[ "$output" == *"$init_script"* ]]
    diff "$expected" "$init_script"
}

@test "ports.sh sets PORTAL_URL in the Playwright .env.local and keeps other keys" {
    _lp_make_port_fixture feature 3
    local playwright_dir="$(_lp_feature_worktree)/modules/test/playwright"
    mkdir -p "$playwright_dir"
    printf 'PORTAL_URL=http://localhost:8080\nOTHER_KEY=kept\n' > "$playwright_dir/.env.local"

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature

    [ "$status" -eq 0 ]
    [[ "$output" == *"$playwright_dir/.env.local"* ]]
    [ "$(grep -c '^PORTAL_URL=http://localhost:8083$' "$playwright_dir/.env.local")" -eq 1 ]
    [ "$(grep -c '^OTHER_KEY=kept$' "$playwright_dir/.env.local")" -eq 1 ]
    [ "$(grep -c '^PORTAL_URL=' "$playwright_dir/.env.local")" -eq 1 ]
}

@test "ports.sh does not create the Playwright directory or .env.local when absent" {
    _lp_make_port_fixture feature 3

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature

    [ "$status" -eq 0 ]
    [ ! -e "$(_lp_feature_worktree)/modules" ]
}

@test "ports.sh leaves no duplicate test keys when run twice" {
    _lp_make_port_fixture feature 3
    local worktree="$(_lp_feature_worktree)"
    mkdir -p "$worktree/modules/test/playwright" "$worktree/.gradle"
    echo 'a=1' > "$worktree/.gradle/gradle.properties"

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature
    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature

    [ "$status" -eq 0 ]
    [ "$(wc -l < "$worktree/test.testuser.properties")" -eq 4 ]
    [ "$(wc -l < "$worktree/.gradle/gradle.properties")" -eq 2 ]
    [ "$(wc -l < "$worktree/modules/test/playwright/.env.local")" -eq 1 ]
}

@test "ports.sh writes no worktree test files for master" {
    local master_dir="$HOME/dev/projects/liferay-portal"
    local bundle_dir="$HOME/dev/bundles/master"
    _lp_write_worktree_properties "$master_dir" "$bundle_dir"
    mkdir -p "$bundle_dir/tomcat-x/conf" "$bundle_dir/tomcat-x/bin" "$master_dir/modules/test/playwright" "$master_dir/.gradle"
    echo "module.framework.properties.osgi.console=localhost:11311" > "$bundle_dir/portal-ext.properties"
    _lp_write_server_xml 8005 8080 8443 8009 > "$bundle_dir/tomcat-x/conf/server.xml"
    echo 'a=1' > "$master_dir/.gradle/gradle.properties"

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" master

    [ "$status" -eq 0 ]
    [ ! -e "$master_dir/test.testuser.properties" ]
    [ ! -e "$master_dir/.gradle/init.d" ]
    [ ! -e "$master_dir/modules/test/playwright/.env.local" ]
    [ "$(cat "$master_dir/.gradle/gradle.properties")" = "a=1" ]
}

@test "ports.sh -p saves the requested offset and configures ports with it" {
    _lp_make_port_fixture feature 3
    local bundle_dir="$HOME/dev/bundles/feature"

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" -p 7 feature

    [ "$status" -eq 0 ]
    [ "$(cat "$bundle_dir/.worktree-port-offset")" = "7" ]
    grep -q 'port="8087" protocol="HTTP/1.1"' "$bundle_dir/tomcat-x/conf/server.xml"
}

@test "ports.sh --port-offset overrides a saved offset and a later plain run keeps it" {
    _lp_make_port_fixture feature 3
    local bundle_dir="$HOME/dev/bundles/feature"

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" --port-offset 12 feature
    [ "$status" -eq 0 ]
    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature

    [ "$status" -eq 0 ]
    [ "$(cat "$bundle_dir/.worktree-port-offset")" = "12" ]
    grep -q 'port="8092" protocol="HTTP/1.1"' "$bundle_dir/tomcat-x/conf/server.xml"
}

@test "ports.sh -p without a value fails and keeps the saved offset" {
    _lp_make_port_fixture feature 3

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature -p

    [ "$status" -ne 0 ]
    [[ "$output" == *"Missing value for -p"* ]]
    [ "$(cat "$HOME/dev/bundles/feature/.worktree-port-offset")" = "3" ]
}

@test "ports.sh -p rejects non-numeric, out-of-range and zero-padded offsets" {
    _lp_make_port_fixture feature 3
    local bad

    for bad in abc 100 -5 00 07 1.5 99999999999999999999; do
        run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" -p "$bad" feature

        [ "$status" -ne 0 ]
        [[ "$output" == *"Invalid port offset"* ]]
        [ "$(cat "$HOME/dev/bundles/feature/.worktree-port-offset")" = "3" ]
    done
}

@test "ports.sh -p accepts the boundary offsets 0, 1 and 99" {
    _lp_make_port_fixture feature 3
    local offset

    for offset in 0 1 99; do
        run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" -p "$offset" feature

        [ "$status" -eq 0 ]
        [ "$(cat "$HOME/dev/bundles/feature/.worktree-port-offset")" = "$offset" ]
    done
}

@test "ports.sh -p fails for master without touching its files" {
    local master_dir="$HOME/dev/projects/liferay-portal"
    local bundle_dir="$HOME/dev/bundles/master"
    _lp_write_worktree_properties "$master_dir" "$bundle_dir"
    mkdir -p "$bundle_dir/tomcat-x/conf"
    _lp_write_server_xml 8005 8080 8443 8009 > "$bundle_dir/tomcat-x/conf/server.xml"

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" -p 5 master

    [ "$status" -ne 0 ]
    [[ "$output" == *"master always uses port offset 0"* ]]
    [ ! -e "$bundle_dir/.worktree-port-offset" ]
    grep -q '<Server port="8005"' "$bundle_dir/tomcat-x/conf/server.xml"
}

@test "ports.sh -p 0 pins default ports, refreshes worktree test settings and survives a plain run" {
    _lp_make_port_fixture feature 3
    local bundle_dir="$HOME/dev/bundles/feature"
    local worktree="$HOME/dev/projects/liferay-portal-feature"

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature
    [ "$status" -eq 0 ]
    grep -q 'localhost:8083' "$worktree/test.testuser.properties"

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" -p 0 feature

    [ "$status" -eq 0 ]
    [ "$(cat "$bundle_dir/.worktree-port-offset")" = "0" ]
    grep -q 'port="8080" protocol="HTTP/1.1"' "$bundle_dir/tomcat-x/conf/server.xml"
    grep -q '^default.portal.url=http://localhost:8080$' "$worktree/test.testuser.properties"
    ! grep -q '8083' "$worktree/test.testuser.properties"

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature

    [ "$status" -eq 0 ]
    [ "$(cat "$bundle_dir/.worktree-port-offset")" = "0" ]
}

@test "ports.sh fails when the saved offset file is empty" {
    _lp_make_port_fixture feature 3
    : > "$HOME/dev/bundles/feature/.worktree-port-offset"

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature

    [ "$status" -ne 0 ]
    [[ "$output" == *"Could not determine a valid port offset"* ]]
}

@test "ports.sh -r replaces the saved offset with the lowest free one and reconfigures ports" {
    _lp_make_port_fixture feature 3
    local bundle_dir="$HOME/dev/bundles/feature"
    _lp_claim_offsets 10

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" -r feature

    [ "$status" -eq 0 ]
    [ "$(cat "$bundle_dir/.worktree-port-offset")" = "20" ]
    grep -q 'port="8100" protocol="HTTP/1.1"' "$bundle_dir/tomcat-x/conf/server.xml"
}

@test "ports.sh --reassign keeps the saved offset when no offset is free" {
    _lp_make_port_fixture feature 3
    lp_stub nc 0

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" --reassign feature

    [ "$status" -ne 0 ]
    [[ "$output" == *"No free port offset"* ]]
    [ "$(cat "$HOME/dev/bundles/feature/.worktree-port-offset")" = "3" ]
}

@test "ports.sh -r with -p fails and keeps the saved offset" {
    _lp_make_port_fixture feature 3

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" -r -p 7 feature

    [ "$status" -ne 0 ]
    [[ "$output" == *"cannot be used together"* ]]
    [ "$(cat "$HOME/dev/bundles/feature/.worktree-port-offset")" = "3" ]
}

@test "ports.sh -r fails for master" {
    local master_dir="$HOME/dev/projects/liferay-portal"
    _lp_write_worktree_properties "$master_dir" "$HOME/dev/bundles/master"

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" -r master

    [ "$status" -ne 0 ]
    [[ "$output" == *"--reassign is not allowed"* ]]
    [ ! -e "$HOME/dev/bundles/master/.worktree-port-offset" ]
}

_lp_make_master_fixture() {
    MASTER_DIR="$HOME/dev/projects/liferay-portal"
    MASTER_BUNDLE="$HOME/dev/bundles/master"
    _lp_write_worktree_properties "$MASTER_DIR" "$MASTER_BUNDLE"
    mkdir -p "$MASTER_BUNDLE/tomcat-x/conf" "$MASTER_BUNDLE/tomcat-x/bin" "$MASTER_DIR/modules/test/playwright"
    echo "module.framework.properties.osgi.console=localhost:11311" > "$MASTER_BUNDLE/portal-ext.properties"
    _lp_write_server_xml 8005 8080 8443 8009 > "$MASTER_BUNDLE/tomcat-x/conf/server.xml"
    lp_stub nc 1
}

_lp_http_connector_port() {
    sed -n 's#.*port="\([0-9]*\)" protocol="HTTP/1.1".*#\1#p' "$1" | head -1
}

@test "ports.sh writes baseline-shifted ports into server.xml and the worktree test targets" {
    export ENABLE_PORT_OFFSET=yes PORT_BASELINE=8100
    _lp_make_port_fixture feature 20
    local worktree="$(_lp_feature_worktree)"
    local server_xml="$HOME/dev/bundles/feature/tomcat-x/conf/server.xml"
    mkdir -p "$worktree/modules/test/playwright"

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature

    [ "$status" -eq 0 ]
    [[ "$output" == *"Using port baseline: 8100 (HTTP port 8120)"* ]]
    grep -q '<Server port="8045"' "$server_xml"
    grep -q 'port="8120" protocol="HTTP/1.1"' "$server_xml"
    grep -q 'port="8049"' "$server_xml"
    grep -q 'port="8483"' "$server_xml"
    grep -q 'redirectPort="8483"' "$server_xml"
    [ "$(grep -c '^default.portal.url=http://localhost:8120$' "$worktree/test.testuser.properties")" -eq 1 ]
    [ "$(grep -c '^systemProp.liferay.arquillian.port=32803$' "$worktree/test.testuser.properties")" -eq 1 ]
    grep -q 'extension.portNumber = 8120$' "$worktree/.gradle/init.d/worktree-ports.gradle"
    [ "$(cat "$worktree/modules/test/playwright/.env.local")" = "PORTAL_URL=http://localhost:8120" ]
}

@test "ports.sh puts master on the baseline and writes its test targets" {
    export ENABLE_PORT_OFFSET=yes PORT_BASELINE=8100
    _lp_make_master_fixture

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" master

    [ "$status" -eq 0 ]
    [ "$(_lp_http_connector_port "$MASTER_BUNDLE/tomcat-x/conf/server.xml")" = "8100" ]
    grep -q '^default.portal.url=http://localhost:8100$' "$MASTER_DIR/test.testuser.properties"
    grep -q 'extension.portNumber = 8100$' "$MASTER_DIR/.gradle/init.d/worktree-ports.gradle"
    [ "$(cat "$MASTER_DIR/modules/test/playwright/.env.local")" = "PORTAL_URL=http://localhost:8100" ]
}

@test "ports.sh restores master's test targets to 8080 when the baseline returns to the default" {
    export ENABLE_PORT_OFFSET=yes PORT_BASELINE=8100
    _lp_make_master_fixture
    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" master
    [ "$status" -eq 0 ]

    export PORT_BASELINE=8080
    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" master

    [ "$status" -eq 0 ]
    [[ "$output" != *"port baseline"* ]]
    grep -q '^default.portal.url=http://localhost:8080$' "$MASTER_DIR/test.testuser.properties"
    grep -q 'extension.portNumber = 8080$' "$MASTER_DIR/.gradle/init.d/worktree-ports.gradle"
    [ "$(cat "$MASTER_DIR/modules/test/playwright/.env.local")" = "PORTAL_URL=http://localhost:8080" ]
}

@test "ports.sh leaves a never-shifted master untouched at the default baseline" {
    export ENABLE_PORT_OFFSET=yes PORT_BASELINE=8080
    _lp_make_master_fixture

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" master

    [ "$status" -eq 0 ]
    [[ "$output" != *"port baseline"* ]]
    [ ! -e "$MASTER_DIR/test.testuser.properties" ]
    [ ! -e "$MASTER_DIR/.gradle/init.d" ]
    [ ! -e "$MASTER_DIR/modules/test/playwright/.env.local" ]
}

@test "ports.sh rejects an out-of-range PORT_BASELINE before writing anything" {
    export ENABLE_PORT_OFFSET=yes PORT_BASELINE=30754
    _lp_make_port_fixture feature 3
    rm "$HOME/dev/bundles/feature/.worktree-port-offset"
    local server_xml="$HOME/dev/bundles/feature/tomcat-x/conf/server.xml"
    cp "$server_xml" "$TEST_HOME/server.xml.before"

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature

    [ "$status" -ne 0 ]
    [[ "$output" == *"between 5104 and 30753"* ]]
    [ ! -e "$HOME/dev/bundles/feature/.worktree-port-offset" ]
    cmp "$TEST_HOME/server.xml.before" "$server_xml"
}

@test "ports.sh picks the first offset whose shifted ports are free" {
    export ENABLE_PORT_OFFSET=yes PORT_BASELINE=8100
    _lp_fresh_port_fixture
    lp_stub nc '[[ "${@: -1}" == 8039 ]] && exit 0; exit 1'

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature

    [ "$status" -eq 0 ]
    [ "$(cat "$HOME/dev/bundles/feature/.worktree-port-offset")" = "20" ]
}

@test "ports.sh ignores PORT_BASELINE when offsets are off" {
    export ENABLE_PORT_OFFSET=no PORT_BASELINE=8100
    _lp_make_port_fixture feature 3

    run "$_LP_SCRIPTS_DIR/commands/bundle/ports.sh" feature

    [ "$status" -eq 0 ]
    [[ "$output" != *"port baseline"* ]]
    [ "$(_lp_http_connector_port "$HOME/dev/bundles/feature/tomcat-x/conf/server.xml")" = "8083" ]
}
