#!/bin/bash
source "$_LP_SCRIPTS_DIR/lib/init.sh"
lp_init_command "mysql" "status" "$@"
source "$_LP_SCRIPTS_DIR/lib/container.sh"

list_databases() {
    local all
    all=$(lp_container exec -e MYSQL_PWD=root mysql mysql -uroot -N -e "show databases;") || return 1
    grep -vE '^(information_schema|mysql|performance_schema|sys)$' <<< "$all" || true
}

show_mysql_status() {
    local state
    state=$(lp_container_state mysql) || return $?

    if [[ "$state" != "running" ]]; then
        lp_info "MySQL container is not running."
        return 0
    fi

    lp_success "MySQL container is running."

    local dbs
    dbs=$(list_databases) || {
        lp_error "The MySQL server did not answer."
        return 1
    }

    if [[ -z "$dbs" ]]; then
        lp_info "No user databases."
        return 0
    fi

    local count
    count=$(echo "$dbs" | wc -l)
    lp_info ""
    lp_info "Databases ($count):"
    while IFS= read -r db; do
        lp_info "  - $db"
    done <<< "$dbs"
}

main() {
    show_mysql_status
}

main "$@"
