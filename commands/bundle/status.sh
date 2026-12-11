#!/bin/bash
# lp bundle status [<branch>] — read-only; prints these lines, in this order, to stdout.
# A value that cannot be read is `unknown` (plus one stderr line). The password is never printed.
#   BRANCH=<branch>
#   WORKTREE_DIR=<path>
#   BUNDLE_DIR=<path>
#   PORT_OFFSET=<number>|none
#   HTTP_PORT=<number>|unknown
#   AJP_PORT=<number>|unknown
#   SHUTDOWN_PORT=<number>|unknown
#   OSGI_PORT=<number>|unknown
#   DB_BACKEND=mysql|postgresql|hypersonic|unknown
#   DB_HOST=<host>|unknown
#   DB_PORT=<number>|unknown
#   DB_NAME=<name>|unknown
#   DB_USER=<user>|unknown
#   DB_PASSWORD_SET=yes|no
#   BUILT_COMMIT=<sha>|unknown
#   BUILT_AT=<UTC timestamp>|unknown
#   WORKTREE_HEAD=<sha>|unknown
#   BUNDLE_STATE=fresh|stale-ahead|stale-diverged|unknown
#   COMMITS_AHEAD=<count when stale-ahead, otherwise empty>
# Exits 1 with empty stdout when the branch, worktree or bundle directory cannot be resolved.
source "$_LP_SCRIPTS_DIR/lib/init.sh"
lp_init_command "bundle" "status" "$@"
source "$_LP_SCRIPTS_DIR/lib/bundle.sh"
source "$_LP_SCRIPTS_DIR/lib/database.sh"

parse_arguments() {
    BRANCH=""

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --verbose|-v) shift ;;
            -*)
                lp_error "Unknown option: $1"
                return 1 2>/dev/null || exit 1
                ;;
            *)
                if [[ -n "$BRANCH" ]]; then
                    lp_error "Too many arguments: $1"
                    return 1 2>/dev/null || exit 1
                fi
                BRANCH="$1"
                shift
                ;;
        esac
    done
}

resolve_target() {
    lp_resolve_branch --require || return $?
    lp_branch_vars "$BRANCH" || return $?
    # WHY: lp_validate_worktree prints its tip on stdout; failure must leave stdout empty.
    lp_validate_worktree >&2 || return $?
    lp_load_bundle_dir || return $?

    [[ -d "$BUNDLE_DIR" ]] && return 0
    lp_error "Bundle for '$BRANCH' not found at $BUNDLE_DIR."
    return 1
}

warn_missing_inputs() {
    local tomcat_dir
    tomcat_dir=$(lp_bundle_tomcat_dir "$BUNDLE_DIR")
    [[ -n "$tomcat_dir" && -f "$tomcat_dir/conf/server.xml" ]] \
        || lp_error "Warning: server.xml not found in $BUNDLE_DIR; ports reported as unknown."
    [[ -f "$BUNDLE_DIR/portal-ext.properties" ]] \
        || lp_error "Warning: portal-ext.properties not found in $BUNDLE_DIR; OSGi port and database reported as unknown."
    [[ -f "$BUNDLE_DIR/$_LP_BUNDLE_META_FILE" ]] \
        || lp_error "Warning: $_LP_BUNDLE_META_FILE not found in $BUNDLE_DIR; built commit reported as unknown."
}

emit() {
    printf '%s=%s\n' "$1" "$2"
}

or_unknown() {
    if [[ -n "$1" ]]; then
        printf '%s\n' "$1"
    else
        echo "unknown"
    fi
}

properties_value() {
    lp_get_property "$BUNDLE_DIR/portal-ext.properties" "$1" 2>/dev/null | tr -d '\r'
}

port_offset() {
    local offset_file="$BUNDLE_DIR/$_LP_BUNDLE_OFFSET_FILE"
    [[ -f "$offset_file" ]] || { echo "none"; return 0; }
    or_unknown "$(tr -d '[:space:]' < "$offset_file")"
}

server_xml_port() {
    or_unknown "$(lp_bundle_server_xml_port "$1" "$BUNDLE_DIR")"
}

osgi_port() {
    local port
    port=$(properties_value "module.framework.properties.osgi.console")
    port="${port##*:}"
    case "$port" in
        ''|*[!0-9]*) echo "unknown" ;;
        *)           echo "$port" ;;
    esac
}

database_backend() {
    [[ -f "$BUNDLE_DIR/portal-ext.properties" ]] || { echo "unknown"; return 0; }
    _lp_database_backend_from_file "$BUNDLE_DIR/portal-ext.properties"
}

# WHY: only mysql and postgresql use host:port/name URLs; hypersonic URLs point at a file.
database_url_part() {
    local backend="$1"
    local index="$2"
    local url
    case "$backend" in
        mysql|postgresql) ;;
        *) echo "unknown"; return 0 ;;
    esac
    url=$(properties_value "jdbc.default.url")
    [[ -n "$url" ]] || { echo "unknown"; return 0; }
    or_unknown "$(lp_database_jdbc_url_parts "$url" | sed -n "${index}p")"
}

database_password_set() {
    if [[ -n "$(properties_value "jdbc.default.password")" ]]; then
        echo "yes"
    else
        echo "no"
    fi
}

built_commit() {
    local commit
    commit=$(_lp_bundle_meta_get "$BUNDLE_DIR" "LP_BUNDLE_COMMIT")
    [[ "$commit" == "unknown" ]] && commit=""
    or_unknown "$commit"
}

built_at() {
    or_unknown "$(_lp_bundle_meta_get "$BUNDLE_DIR" "LP_BUNDLE_BUILT_AT")"
}

worktree_head() {
    or_unknown "$(git -C "$WORKTREE_DIR" rev-parse HEAD 2>/dev/null)"
}

bundle_state() {
    local built="$1"
    local head="$2"
    [[ "$built" != "unknown" && "$head" != "unknown" ]] || { echo "unknown"; return 0; }
    [[ "$built" == "$head" ]] && { echo "fresh"; return 0; }
    if git -C "$WORKTREE_DIR" merge-base --is-ancestor "$built" "$head" 2>/dev/null; then
        echo "stale-ahead"
    else
        echo "stale-diverged"
    fi
}

commits_ahead() {
    local state="$1"
    local built="$2"
    local head="$3"
    [[ "$state" == "stale-ahead" ]] || return 0
    git -C "$WORKTREE_DIR" rev-list --count "$built..$head" 2>/dev/null
}

print_location() {
    emit BRANCH "$BRANCH"
    emit WORKTREE_DIR "$WORKTREE_DIR"
    emit BUNDLE_DIR "$BUNDLE_DIR"
}

print_ports() {
    emit PORT_OFFSET "$(port_offset)"
    emit HTTP_PORT "$(server_xml_port http)"
    emit AJP_PORT "$(server_xml_port ajp)"
    emit SHUTDOWN_PORT "$(server_xml_port shutdown)"
    emit OSGI_PORT "$(osgi_port)"
}

print_database() {
    local backend
    backend=$(database_backend)
    emit DB_BACKEND "$backend"
    emit DB_HOST "$(database_url_part "$backend" 1)"
    emit DB_PORT "$(database_url_part "$backend" 2)"
    emit DB_NAME "$(database_url_part "$backend" 3)"
    emit DB_USER "$(or_unknown "$(properties_value "jdbc.default.username")")"
    emit DB_PASSWORD_SET "$(database_password_set)"
}

print_provenance() {
    local built head state
    built=$(built_commit)
    head=$(worktree_head)
    state=$(bundle_state "$built" "$head")
    emit BUILT_COMMIT "$built"
    emit BUILT_AT "$(built_at)"
    emit WORKTREE_HEAD "$head"
    emit BUNDLE_STATE "$state"
    emit COMMITS_AHEAD "$(commits_ahead "$state" "$built" "$head")"
}

main() {
    parse_arguments "$@" || return $?
    resolve_target || return $?
    warn_missing_inputs || return $?
    print_location || return $?
    print_ports || return $?
    print_database || return $?
    print_provenance
}

main "$@"
