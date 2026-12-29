#!/bin/bash
source "$_LP_SCRIPTS_DIR/lib/init.sh"
lp_init_command "mysql" "drop" "$@"
source "$_LP_SCRIPTS_DIR/lib/container.sh"

parse_arguments() {
    ASSUME_YES=0
    BRANCHES=()

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --yes|-y) ASSUME_YES=1; shift ;;
            --verbose|-v) shift ;;
            -*)
                lp_error "Unknown option: $1"
                return 1 2>/dev/null || exit 1
                ;;
            *) BRANCHES+=("$1"); shift ;;
        esac
    done

    if [[ ${#BRANCHES[@]} -eq 0 ]]; then
        local fallback="$(lp_get_reference_branch)"
        BRANCHES=("$fallback")
    fi
}

confirm_drop() {
    [[ "$ASSUME_YES" -eq 1 ]] && return 0

    if [[ ${#BRANCHES[@]} -eq 1 ]]; then
        if ! lp_confirm "Drop the database '${BRANCHES[0]}'?"; then
            lp_info "Aborted."
            exit 0
        fi
        return 0
    fi

    lp_info "The following databases will be dropped:"
    for branch in "${BRANCHES[@]}"; do
        lp_info "  - $branch"
    done

    if ! lp_confirm "Proceed?"; then
        lp_info "Aborted."
        exit 0
    fi
}

drop_database() {
    local branch="$1"
    lp_step "$CURRENT_STEP" "$TOTAL_STEPS" "Dropping database '$branch'"
    lp_run lp_container exec -e MYSQL_PWD=root mysql mysql -uroot -e "drop database if exists \`$branch\`;" || return $?
    ((CURRENT_STEP++))
}

main() {
    parse_arguments "$@" || return $?
    confirm_drop || return $?

    TOTAL_STEPS=${#BRANCHES[@]}
    CURRENT_STEP=1
    local failed=()
    for branch in "${BRANCHES[@]}"; do
        drop_database "$branch" || failed+=("$branch")
    done

    lp_report_failures "Failed to drop" "${failed[@]}" || return $?
    lp_success "Done!"
}

main "$@"
