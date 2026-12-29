#!/bin/bash
source "$_LP_SCRIPTS_DIR/lib/init.sh"
lp_init_command "postgresql" "status" "$@"
source "$_LP_SCRIPTS_DIR/lib/container.sh"

list_databases() {
    local all
    all=$(lp_container exec postgresql psql -U postgres -tAc \
        "select datname from pg_database order by datname;") || return 1
    grep -vE '^(postgres|template0|template1)$' <<< "$all" || true
}

show_postgresql_status() {
    local state
    state=$(lp_container_state postgresql) || return $?

    if [[ "$state" != "running" ]]; then
        lp_info "PostgreSQL container is not running."
        return 0
    fi

    lp_success "PostgreSQL container is running."

    local dbs
    dbs=$(list_databases) || {
        lp_error "The PostgreSQL server did not answer."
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
    show_postgresql_status
}

main "$@"
