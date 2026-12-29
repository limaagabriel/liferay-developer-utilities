#!/bin/bash
source "$_LP_SCRIPTS_DIR/lib/init.sh"
lp_init_command "postgresql" "stop" "$@"
source "$_LP_SCRIPTS_DIR/lib/container.sh"

confirm_stop() {
    if ! lp_confirm "Stop the shared PostgreSQL container? This will affect all running bundles using it."; then
        lp_info "Aborted."
        return 1
    fi
}

stop_postgresql_container() {
    lp_step 1 1 "Stopping PostgreSQL container"
    lp_run lp_container stop postgresql || return $?
}

main() {
    confirm_stop || return 0
    stop_postgresql_container || return $?
    lp_success "PostgreSQL has been stopped."
}

main "$@"
