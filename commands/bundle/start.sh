#!/bin/bash
source "$_LP_SCRIPTS_DIR/lib/init.sh"
lp_init_command "bundle" "start" "$@"
source "$_LP_SCRIPTS_DIR/lib/bundle.sh"

parse_arguments() {
    BRANCH=""
    WARMUP="yes"
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --verbose|-v) shift ;;
            --no-warmup) WARMUP=""; shift ;;
            -*)
                lp_error "Unknown option: $1"
                return 1 2>/dev/null || exit 1
                ;;
            *) BRANCH="$1"; shift ;;
        esac
    done
    BRANCH="${BRANCH:-$(lp_get_reference_branch)}"
}

start_warmup() {
    [[ -n "$WARMUP" ]] || return 0
    local port
    port=$(lp_bundle_server_xml_port http) || { lp_info "Warm-up skipped: no HTTP port in server.xml"; return 0; }
    lp_bundle_warmup "$port" &
    WARMUP_PID=$!
    trap stop_warmup EXIT
    trap 'exit 130' INT TERM HUP
}

stop_warmup() {
    [[ -n "$WARMUP_PID" ]] || return 0
    kill "$WARMUP_PID" 2>/dev/null
    WARMUP_PID=""
}

# Catalina output is always streamed regardless of --verbose
run_catalina() {
    local tomcat_dir
    tomcat_dir=$(lp_bundle_tomcat_dir)
    [[ -n "$tomcat_dir" ]] || { lp_error "No Tomcat found in $BUNDLE_DIR"; return 1; }
    cd "$tomcat_dir/bin" || return $?
    start_warmup
    ./catalina.sh jpda run
}

main() {
    parse_arguments "$@" || return $?
    lp_branch_vars "$BRANCH" || return $?
    lp_validate_worktree || return $?
    lp_load_bundle_dir || return $?
    cd "$WORKTREE_DIR" || return $?

    lp_step 1 1 "Starting server from $BUNDLE_DIR"
    run_catalina
}

main "$@"
