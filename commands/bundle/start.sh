#!/bin/bash
source "$_LP_SCRIPTS_DIR/lib/init.sh"
lp_init_command "bundle" "start" "$@"
source "$_LP_SCRIPTS_DIR/lib/bundle.sh"

BRANCH=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --verbose|-v) shift ;; # Already handled by lp_init_command
        -*)
            lp_error "Unknown option: $1"
            return 1 2>/dev/null || exit 1
            ;;
        *) BRANCH="$1"; shift ;;
    esac
done

BRANCH="${BRANCH:-$(lp_get_reference_branch)}"

lp_branch_vars "$BRANCH"
lp_validate_worktree || return $?
lp_load_bundle_dir || return $?

cd "$WORKTREE_DIR"

lp_step 1 1 "Starting server from $BUNDLE_DIR"

# Catalina output is always streamed regardless of --verbose
TOMCAT_DIR=$(lp_bundle_tomcat_dir)
[[ -n "$TOMCAT_DIR" ]] || { lp_error "No Tomcat found in $BUNDLE_DIR"; return 1 2>/dev/null || exit 1; }
cd "$TOMCAT_DIR/bin" || { return 1 2>/dev/null || exit 1; }
./catalina.sh jpda run
