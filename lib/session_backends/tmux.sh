#!/bin/bash

_lp_session_tmux_installed() {
    command -v tmux >/dev/null 2>&1
}

_lp_session_tmux_inside() {
    [[ -n "$TMUX" ]]
}

_lp_session_tmux_check_start() {
    local version major minor
    version=$(tmux -V | sed -n 's/^tmux \([0-9][0-9]*\)\.\([0-9][0-9]*\).*/\1 \2/p')
    [[ -n "$version" ]] || return 0
    read -r major minor <<< "$version"
    (( major > 3 || (major == 3 && minor >= 2) )) && return 0
    lp_error "tmux 3.2 or newer is required to set session environment variables (found: $(tmux -V))."
    return 1
}

_lp_session_tmux_has() {
    tmux has-session -t "$1" 2>/dev/null
}

_lp_session_tmux_launch_command() {
    local script="$1"
    local shell="${SHELL:-bash}"
    echo "$shell -ic \"source $script; exec $shell\""
}

# _lp_session_tmux_new_session <session> <window> <cwd> <script> [VAR=value…]
_lp_session_tmux_new_session() {
    local session="$1"
    local window="$2"
    local cwd="$3"
    local script="$4"
    shift 4

    local env_args=()
    local var
    for var in "$@"; do
        env_args+=(-e "$var")
    done

    tmux new-session -d -s "$session" "${env_args[@]}" -n "$window" -c "$cwd" "$(_lp_session_tmux_launch_command "$script")" || return $?

    tmux set-option -t "$session" base-index 1 || return $?
    tmux move-window -t "$session:0" -t "$session:1" 2>/dev/null || true
}

_lp_session_tmux_set_metadata() {
    local session="$1"
    local branch="$2"
    local description="$3"
    local status_name="$4"

    tmux set-option -t "$session" @lp-branch "$branch" || return $?

    if [[ -n "$description" ]]; then
        tmux set-option -t "$session" @lp-description "$description" || return $?
    fi

    if [[ -n "$status_name" ]]; then
        tmux set-option -t "$session" @lp-status "$status_name" || return $?
    fi
}

# _lp_session_tmux_decorate <session> <branch> <description> <status>
_lp_session_tmux_decorate() {
    local session="$1"

    _lp_session_tmux_set_metadata "$@" || return $?
    _lp_set_tmux_titles "$session" || return $?
    _lp_update_tmux_status_line "$session" || return $?
    tmux set-window-option -t "$session" window-status-format "  #I:#W#F " || return $?
    tmux set-window-option -t "$session" window-status-current-format "  #I:#W#F "
}

# _lp_session_tmux_new_window <session> <window> <cwd> <script>
_lp_session_tmux_new_window() {
    local session="$1"
    local window="$2"
    local cwd="$3"
    local script="$4"

    tmux new-window -t "$session" -n "$window" -c "$cwd" "$(_lp_session_tmux_launch_command "$script")"
}

_lp_session_tmux_select_window() {
    tmux select-window -t "$1:$2"
}

_lp_session_tmux_attach() {
    _lp_set_tmux_titles "$1" || return $?
    tmux attach-session -t "$1"
}

# _lp_session_tmux_new_detached <session> <cwd> <script> — a one-window session, running in the background.
_lp_session_tmux_new_detached() {
    tmux new-session -d -s "$1" -c "$2" "$(_lp_session_tmux_launch_command "$3")"
}

_lp_session_tmux_attach_hint() {
    echo "tmux attach -t $1"
}

_lp_session_tmux_kill() {
    tmux kill-session -t "$1"
}

_lp_session_tmux_detach() {
    tmux detach-client
}

_lp_session_tmux_welcome_text() {
    cat <<'EOF'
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
EOF
}

_lp_session_tmux_is_lp_session() {
    local branch
    branch=$(tmux show-option -t "$1" -qv @lp-branch)
    [[ -n "$branch" ]]
}

_lp_session_tmux_state_text() {
    local session="$1"
    local attached="$2"
    local states=()

    [[ "$attached" -gt 0 ]] && states+=("attached")
    _lp_is_bundle_running "$session" && states+=("bundle running")
    [[ ${#states[@]} -gt 0 ]] || return 0

    local IFS=','
    echo " (${states[*]})"
}

_lp_session_tmux_decoration_text() {
    local session="$1"
    local description status_name emoji text=""

    status_name=$(tmux show-option -t "$session" -qv @lp-status)
    emoji=$(_lp_status_emoji "$status_name")
    [[ -z "$emoji" ]] || text=" $emoji"

    description=$(tmux show-option -t "$session" -qv @lp-description)
    [[ -z "$description" ]] || text="$text — $description"
    echo "$text"
}

_lp_session_tmux_describe() {
    local session="$1"
    local windows="$2"
    local attached="$3"

    echo "  $session ($windows windows)$(_lp_session_tmux_state_text "$session" "$attached")$(_lp_session_tmux_decoration_text "$session")"
}

# _lp_session_tmux_list — one display line per lp session; status 1 when tmux has no sessions at all
_lp_session_tmux_list() {
    local info session windows attached
    info=$(tmux list-sessions -F '#{session_name}|#{session_windows}|#{session_attached}' 2>/dev/null)
    [[ -n "$info" ]] || return 1

    while IFS='|' read -r session windows attached; do
        [[ -n "$session" ]] || continue
        _lp_session_tmux_is_lp_session "$session" || continue
        _lp_session_tmux_describe "$session" "$windows" "$attached"
    done <<< "$info"
    return 0
}
