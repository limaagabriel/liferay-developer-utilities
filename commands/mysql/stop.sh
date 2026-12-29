#!/bin/bash
source "$_LP_SCRIPTS_DIR/lib/init.sh"
lp_init_command "mysql" "stop" "$@"
source "$_LP_SCRIPTS_DIR/lib/container.sh"

confirm_stop() {
    if ! lp_confirm "Stop the shared MySQL container? This will affect all running bundles using it."; then
        lp_info "Aborted."
        return 1
    fi
}

stop_mysql_container() {
    lp_step 1 1 "Stopping MySQL container"
    lp_run lp_container stop mysql || return $?
}

main() {
    confirm_stop || return 0
    stop_mysql_container || return $?
    lp_success "MySQL has been stopped."
}

main "$@"
