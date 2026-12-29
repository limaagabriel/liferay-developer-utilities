#!/bin/bash
source "$_LP_SCRIPTS_DIR/lib/init.sh"
lp_init_command "mysql" "remove" "$@"
source "$_LP_SCRIPTS_DIR/lib/container.sh"

parse_arguments() {
    ASSUME_YES=0

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --yes|-y) ASSUME_YES=1; shift ;;
            --verbose|-v) shift ;;
            -*)
                lp_error "Unknown option: $1"
                return 1 2>/dev/null || exit 1
                ;;
            *)
                lp_error "Unexpected argument: $1"
                return 1 2>/dev/null || exit 1
                ;;
        esac
    done
}

confirm_removal() {
    [[ "$ASSUME_YES" -eq 1 ]] && return 0

    if ! lp_confirm "Remove the shared MySQL container? This will destroy ALL databases."; then
        lp_info "Aborted."
        return 1
    fi
}

remove_mysql_container() {
    lp_step 1 1 "Removing MySQL container"
    lp_run lp_container rm -f -v mysql || return $?
}

main() {
    parse_arguments "$@" || return $?
    confirm_removal || return 0
    remove_mysql_container || return $?
    lp_success "MySQL has been removed."
}

main "$@"
