#!/bin/bash
source "$_LP_SCRIPTS_DIR/lib/init.sh"
lp_init_command "session" "start" "$@"
source "$_LP_SCRIPTS_DIR/lib/session.sh"

check_dependencies() {
    if ! _lp_session_backend "$BACKEND" installed; then
        lp_error "'$BACKEND' is not installed. Please install it to use sessions."
        return 1 2>/dev/null || exit 1
    fi
    _lp_session_backend "$BACKEND" check_start || return $?
}

parse_arguments() {
    SKIP_BUNDLE=false
    BUILD_ONLY=false
    BRANCH=""
    DESCRIPTION=""
    STATUS_NAME=""
    FROM_BASE=""

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --no-build|-n) SKIP_BUNDLE=true; shift ;;
            --build-only|-b) BUILD_ONLY=true; shift ;;
            --description|-d) DESCRIPTION="$2"; shift 2 ;;
            --status|-s)  STATUS_NAME="$2"; shift 2 ;;
            --from-base|-f)
                if [[ -n "$2" && "$2" != -* ]]; then
                    FROM_BASE="$2"; shift 2
                else
                    lp_error "Option $1 requires a base bundle name."
                    return 1 2>/dev/null || exit 1
                fi
                ;;
            --verbose|-v)  shift ;;
            -*)
                lp_error "Unknown option: $1"
                lp_error "Usage: lp session start [options] [branch]"
                return 1 2>/dev/null || exit 1
                ;;
            *)
                if [[ -z "$BRANCH" ]]; then
                    BRANCH="$1"
                else
                    lp_error "Too many arguments: $1"
                    return 1 2>/dev/null || exit 1
                fi
                shift
                ;;
        esac
    done

    if [[ -n "$FROM_BASE" && "$SKIP_BUNDLE" == "true" ]]; then
        lp_error "--from-base cannot be combined with --no-build."
        return 1 2>/dev/null || exit 1
    fi

    lp_resolve_branch --reference --default-master
}

handle_existing_session() {
    SESSION_NAME=$(_lp_session_name "$BRANCH")
    if _lp_session_backend "$BACKEND" has "$SESSION_NAME"; then
        lp_info "Session '$SESSION_NAME' already exists. Attaching..."
        _lp_session_backend "$BACKEND" attach "$SESSION_NAME"
        return 0 2>/dev/null || exit 0
    fi
}

get_bundle_command() {
    local build_cmd="lp bundle build -s -c"
    [[ -n "$FROM_BASE" ]] && build_cmd+=" --from-base \"$FROM_BASE\""

    if [[ "$SKIP_BUNDLE" == "true" ]]; then
        echo "source \"$_LP_SCRIPTS_DIR/lp.sh\"; lp worktree cd \"$BRANCH\" > /dev/null 2>&1;
        echo \"\";
        echo \"  Note: Automatic bundle build and start was skipped because the --no-build flag was provided.\";
        echo \"\";
        echo \"  To build and start the bundle, run:\";
        echo \"\";
        echo \"    $build_cmd && lp bundle start\";
        echo \"\""
    elif [[ "$BUILD_ONLY" == "true" ]]; then
        echo "source \"$_LP_SCRIPTS_DIR/lp.sh\"; lp worktree cd \"$BRANCH\" > /dev/null 2>&1 && $build_cmd;
        echo \"\";
        echo \"  Note: Automatic server start was skipped because the --build-only flag was provided.\";
        echo \"\";
        echo \"  To start the server, run:\";
        echo \"\";
        echo \"    lp bundle start\";
        echo \"\""
    else
        echo "source \"$_LP_SCRIPTS_DIR/lp.sh\"; lp worktree cd \"$BRANCH\" > /dev/null 2>&1 && $build_cmd && lp bundle start"
    fi
}

get_git_command() {
    echo "source \"$_LP_SCRIPTS_DIR/lp.sh\"; lp worktree cd \"$BRANCH\" > /dev/null 2>&1;
    if command -v lazygit >/dev/null 2>&1; then
        lazygit;
    else
        echo \"\";
        echo \"  This window is intended for git usage.\";
        echo \"  If you install lazygit, it will automatically start here.\";
        echo \"\";
        echo \"  Check it out at: https://github.com/jesseduffield/lazygit\";
        echo \"\";
    fi"
}

get_workspace_preamble() {
    cat <<EOF
source "$_LP_SCRIPTS_DIR/lp.sh";
lp worktree cd "$BRANCH" > /dev/null 2>&1;
echo "";
echo "  Welcome to your Liferay development session!";
echo "";
echo "  Window Roles:";
echo "    1: bundle       -> The portal bundle and its console output.";
echo "    2: git          -> Runs lazygit (if installed) for version control.";
echo "    3: workspace    -> Your main shell for navigating and editing the repo.";
$( [[ -n "$SESSION_CUSTOM_WINDOWS" ]] && echo "echo \"    4+: custom      -> Extra windows from your configuration.\";" )
echo "";
echo "  Navigation (tmux shortcuts):";
echo "    Ctrl+b c       Create a new window (parallel terminal session)";
echo "    Ctrl+b &       Kill the current window";
echo "    Ctrl+b n       Next window";
echo "    Ctrl+b p       Previous window";
echo "    Ctrl+b 1-3     Go to specific window (e.g., Ctrl+b 1 for workspace)";
echo "    Ctrl+b d       Detach from session (keep it running in background)";
echo "";
echo "  Scrolling:";
echo "    Ctrl+b [       Enter scroll mode (copy mode)";
echo "    Use Arrows/PgUp/PgDn to scroll, or mouse wheel if supported.";
echo "    Press q to exit scroll mode and return to prompt.";
echo "";
echo "  Session Commands:";
echo "    lp session add <name>     Add a new window to this session";
echo "    lp session describe <msg> Update the session description";
echo "    lp session status <status> Update the session status (e.g. ready)";
echo "    lp session exit (or detach) Detach from this session (same as Ctrl+b d)";
echo "    lp session enter          Re-enter an existing session";

echo "";
EOF
}

setup_session() {
    lp_step "$CURRENT_STEP" "$TOTAL_STEPS" "Starting new session '$SESSION_NAME' at $WORKTREE_DIR"

    local tmp_workspace
    tmp_workspace=$(write_workspace_script)

    _lp_session_backend "$BACKEND" new_session "$SESSION_NAME" "workspace" "$WORKTREE_DIR" "$tmp_workspace" \
        "LP_SESSION_NAME=$SESSION_NAME" "LP_BRANCH=$BRANCH" "LP_WORKTREE_DIR=$WORKTREE_DIR" "LP_BUNDLE_DIR=$BUNDLE_DIR" || return $?
    _lp_session_backend "$BACKEND" decorate "$SESSION_NAME" "$BRANCH" "$DESCRIPTION" "$STATUS_NAME" || return $?

    ((CURRENT_STEP++))
}

write_workspace_script() {
    local tmp_workspace
    tmp_workspace=$(mktemp)
    echo "clear" > "$tmp_workspace"
    get_workspace_preamble >> "$tmp_workspace"
    echo "rm -f \"$tmp_workspace\"" >> "$tmp_workspace"
    echo "$tmp_workspace"
}

add_bundle_window() {
    local tmp_bundle
    tmp_bundle=$(mktemp)
    get_bundle_command > "$tmp_bundle"
    echo "rm -f \"$tmp_bundle\"" >> "$tmp_bundle"
    _lp_session_backend "$BACKEND" new_window "$SESSION_NAME" "bundle" "$WORKTREE_DIR" "$tmp_bundle"
}

add_git_window() {
    local tmp_git
    tmp_git=$(mktemp)
    get_git_command > "$tmp_git"
    echo "rm -f \"$tmp_git\"" >> "$tmp_git"
    _lp_session_backend "$BACKEND" new_window "$SESSION_NAME" "git" "$WORKTREE_DIR" "$tmp_git"
}

add_standard_windows() {
    lp_step "$CURRENT_STEP" "$TOTAL_STEPS" "Adding standard windows (bundle, git)"
    add_bundle_window || return $?
    add_git_window || return $?
    ((CURRENT_STEP++))
}

add_custom_windows() {
    if [[ -n "$SESSION_CUSTOM_WINDOWS" ]]; then
        IFS=',' read -ra ADDR <<< "$SESSION_CUSTOM_WINDOWS"
        for i in "${ADDR[@]}"; do
            IFSOLD=$IFS
            IFS=':' read -r CUSTOM_NAME CUSTOM_CMD <<< "$i"
            IFS=$IFSOLD
            
            if [[ -n "$CUSTOM_NAME" && -n "$CUSTOM_CMD" ]]; then
                lp_step "$CURRENT_STEP" "$TOTAL_STEPS" "Adding custom window '$CUSTOM_NAME'"
                local tmp_custom
                tmp_custom=$(mktemp)
                echo "source \"$_LP_SCRIPTS_DIR/lp.sh\"; lp worktree cd \"$BRANCH\" > /dev/null 2>&1; $CUSTOM_CMD" > "$tmp_custom"
                echo "rm -f \"$tmp_custom\"" >> "$tmp_custom"
                _lp_session_backend "$BACKEND" new_window "$SESSION_NAME" "$CUSTOM_NAME" "$WORKTREE_DIR" "$tmp_custom" || return $?
                ((CURRENT_STEP++))
            fi
        done
    fi
}

get_total_steps() {
    local total=2 # setup session, standard windows
    if [[ -n "$SESSION_CUSTOM_WINDOWS" ]]; then
        IFS=',' read -ra ADDR <<< "$SESSION_CUSTOM_WINDOWS"
        total=$((total + ${#ADDR[@]}))
    fi
    echo "$total"
}

main() {
    BACKEND=$(_lp_session_backend_choose)
    check_dependencies || return 1
    parse_arguments "$@" || return 1
    lp_branch_vars "$BRANCH" || return $?
    lp_validate_worktree || return 1
    handle_existing_session || return 0

    TOTAL_STEPS=$(get_total_steps)
    CURRENT_STEP=1

    setup_session || return $?
    add_standard_windows || return $?
    add_custom_windows || return $?
    _lp_session_backend "$BACKEND" select_window "$SESSION_NAME" "workspace" || return $?
    _lp_session_backend "$BACKEND" attach "$SESSION_NAME"
}

main "$@"
