#!/bin/bash
source "$_LP_SCRIPTS_DIR/lib/init.sh"
lp_init_command "worktree" "remove" "$@"
source "$_LP_SCRIPTS_DIR/lib/database.sh"
source "$_LP_SCRIPTS_DIR/lib/session.sh"

parse_arguments() {
    DELETE_BRANCH=0
    ASSUME_YES=0
    BRANCHES=()

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --backend)
                _lp_session_backend_take_flag "$2" || return $?
                shift 2
                ;;
            --branch|-b)  DELETE_BRANCH=1; shift ;;
            --yes|-y)     ASSUME_YES=1; shift ;;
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

validate_arguments() {
    _lp_session_backend_choose >/dev/null || return $?
    for branch in "${BRANCHES[@]}"; do
        if [[ "$branch" == "master" || "$branch" == "ee" ]]; then
            lp_error "Cannot remove the $branch branch."
            return 1 2>/dev/null || exit 1
        fi
    done
}

session_backend_of() {
    _lp_session_backend_find "$(_lp_session_name "$1")"
}

database_not_checked_reason() {
    local backend
    backend=$(lp_database_stopped_backend "$1") || return 1
    echo "not checked, the $backend container is not running"
}

confirm_removal() {
    [[ "$ASSUME_YES" -eq 1 ]] && return 0

    local reason
    lp_info "The following will be removed:"
    for branch in "${BRANCHES[@]}"; do
        lp_branch_vars "$branch"
        echo "  Branch '$branch':"
        echo "    - worktree: $WORKTREE_DIR"
        echo "    - bundle:   $BUNDLE_DIR"
        session_backend_of "$branch" >/dev/null && echo "    - session:  $(_lp_session_name "$branch")"
        lp_database_exists "$branch" && echo "    - database: $branch"
        reason=$(database_not_checked_reason "$branch") && echo "    - database: $reason"
        [[ "$DELETE_BRANCH" -eq 1 ]] && echo "    - branch:   $branch"
    done

    if ! lp_confirm "Proceed?"; then
        lp_info "Aborted."
        exit 0
    fi
}

count_branch_steps() {
    local branch="$1"
    local backend="$2"
    local total=2
    [[ -n "$backend" ]] && ((total++))
    lp_database_exists "$branch" && ((total++))
    [[ "$DELETE_BRANCH" -eq 1 ]] && ((total++))
    echo "$total"
}

process_branch() {
    local branch="$1"
    lp_branch_vars "$branch"

    local session
    session=$(_lp_session_name "$branch")
    local backend
    backend=$(session_backend_of "$branch")
    local total
    total=$(count_branch_steps "$branch" "$backend")
    local step=1

    if [[ -n "$backend" ]]; then
        lp_step $step $total "Stopping active session"
        lp_run _lp_session_backend "$backend" kill "$session" || return $?
        ((step++))
    fi

    local reason
    reason=$(database_not_checked_reason "$branch") \
        && lp_info "Warning: database '$branch' $reason. It may be left behind."

    if lp_database_exists "$branch"; then
        lp_step $step $total "Dropping database '$branch'"
        lp_run lp_database_drop "$branch" || return $?
        ((step++))
    fi

    lp_step $step $total "Removing worktree '$WORKTREE_DIR'"
    lp_run git -C "$MAIN_REPO_DIR" worktree remove "$WORKTREE_DIR" --force || return $?
    ((step++))

    lp_step $step $total "Removing bundle '$BUNDLE_DIR'"
    lp_run rm -rf "$BUNDLE_DIR" || return $?
    ((step++))

    if [[ "$DELETE_BRANCH" -eq 1 ]]; then
        lp_step $step $total "Deleting local branch '$branch'"
        lp_run git -C "$MAIN_REPO_DIR" branch -D "$branch" || return $?
        ((step++))
    fi
}

main() {
    parse_arguments "$@" || return $?
    validate_arguments || return $?
    confirm_removal || return $?

    local total=${#BRANCHES[@]}
    local idx=1
    local failed=()
    for branch in "${BRANCHES[@]}"; do
        lp_section "$idx" "$total" "Branch '$branch'" \
            process_branch "$branch" || failed+=("$branch")
        ((idx++))
    done

    lp_report_failures "Failed to remove" "${failed[@]}" || return $?
    lp_success "Done!"
}

main "$@"
