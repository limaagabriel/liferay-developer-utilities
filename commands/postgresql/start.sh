#!/bin/bash
source "$_LP_SCRIPTS_DIR/lib/init.sh"
lp_init_command "postgresql" "start" "$@"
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

start_postgresql_container() {
    lp_step 1 3 "Starting PostgreSQL container"

    local state
    state=$(lp_container_state postgresql) || return $?

    if [[ "$state" == "stopped" ]]; then
        lp_run lp_container start postgresql || return $?
    elif [[ "$state" == "missing" ]]; then
        lp_run lp_container run -d --name postgresql -e POSTGRES_PASSWORD=postgres -p 5433:5432 \
            docker.io/library/postgres:16-alpine || return $?
    fi
}

probe_postgresql_ready() {
    lp_container exec postgresql psql -h 127.0.0.1 -U postgres -c "select 1" &> /dev/null
}

wait_for_postgresql_ready() {
    lp_step 2 3 "Waiting for PostgreSQL to be ready"
    if ! lp_wait_until 120 probe_postgresql_ready; then
        lp_error "PostgreSQL did not become ready in time."
        lp_error "Check '$(lp_container_engine) logs postgresql'."
        return 1
    fi
}

initialize_database() {
    lp_step 3 3 "Creating database '$BRANCH'"

    local exists=0
    if lp_container exec postgresql psql -U postgres -tAc \
            "select 1 from pg_database where datname='$BRANCH'" 2>/dev/null | grep -q 1; then
        exists=1
    fi

    if [[ $exists -eq 1 && $RESET_DB -eq 1 ]]; then
        lp_info "Resetting database '$BRANCH'."
        lp_run lp_container exec postgresql psql -U postgres -c "drop database if exists \"$BRANCH\";" || return $?
        exists=0
    fi

    if [[ $exists -eq 1 ]]; then
        lp_info "Database '$BRANCH' already exists, skipping creation."
    else
        lp_run lp_container exec postgresql psql -U postgres -c "create database \"$BRANCH\";" || return $?
    fi
}

main() {
    start_postgresql_container || return $?
    wait_for_postgresql_ready || return $?
    initialize_database || return $?
    lp_success "PostgreSQL is ready."
}

main "$@"
