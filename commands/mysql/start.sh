#!/bin/bash
source "$_LP_SCRIPTS_DIR/lib/init.sh"
lp_init_command "mysql" "start" "$@"
source "$_LP_SCRIPTS_DIR/lib/container.sh"

BRANCH=""
RESET_DB=0

while [[ $# -gt 0 ]]; do
    case "$1" in
        --reset-db|-r) RESET_DB=1; shift ;;
        --verbose|-v) shift ;;
        -*)
            lp_error "Unknown option: $1"
            return 1 2>/dev/null || exit 1
            ;;
        *) BRANCH="$1"; shift ;;
    esac
done

BRANCH="${BRANCH:-$(lp_get_reference_branch)}"

start_mysql_container() {
    lp_step 1 3 "Starting MySQL container"

    local state
    state=$(lp_container_state mysql) || return $?

    if [[ "$state" == "stopped" ]]; then
        lp_run lp_container start mysql || return $?
    elif [[ "$state" == "missing" ]]; then
        lp_run lp_container run -d --name mysql -e MYSQL_ROOT_PASSWORD=root -p 3307:3306 \
            docker.io/library/mysql:8.0.31 --max_allowed_packet=24M || return $?
    fi
}

probe_mysql_ready() {
    lp_container exec -e MYSQL_PWD=root mysql mysql -h 127.0.0.1 -uroot -e "select 1" &> /dev/null
}

wait_for_mysql_ready() {
    lp_step 2 3 "Waiting for MySQL to be ready"
    if ! lp_wait_until 120 probe_mysql_ready; then
        lp_error "MySQL did not become ready in time."
        lp_error "Check '$(lp_container_engine) logs mysql'."
        return 1
    fi
}

initialize_database() {
    lp_step 3 3 "Creating database '$BRANCH'"
    
    local exists=0
    if lp_container exec -e MYSQL_PWD=root mysql mysql -uroot -e "show databases;" | grep -q "^$BRANCH$"; then
        exists=1
    fi

    if [[ $exists -eq 1 && $RESET_DB -eq 1 ]]; then
        lp_info "Resetting database '$BRANCH'."
        lp_run lp_container exec -e MYSQL_PWD=root mysql mysql -uroot -e "drop database if exists \`$BRANCH\`;" || return $?
        exists=0
    fi

    if [[ $exists -eq 1 ]]; then
        lp_info "Database '$BRANCH' already exists, skipping creation."
    else
        lp_run lp_container exec -e MYSQL_PWD=root mysql mysql -uroot -e "create schema \`$BRANCH\` default character set utf8;" || return $?
    fi
}

main() {
    start_mysql_container || return $?
    wait_for_mysql_ready || return $?
    initialize_database || return $?
    lp_success "MySQL is ready."
}

main "$@"
