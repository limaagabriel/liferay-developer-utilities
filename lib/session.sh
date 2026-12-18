#!/bin/bash
# lib/session.sh — Session management helpers for lp.

source "$_LP_SCRIPTS_DIR/lib/session_backend.sh"

# _lp_session_name <branch> — translate a branch name into a multiplexer-safe session name.
# tmux reserves '.' and ':' as target separators (session:window.pane), so any
# branch containing them (e.g. release-7.4.13.149) breaks `tmux -t` lookups.
# zellij rejects '/' in session names ("Session name cannot contain '/'").
_lp_session_name() {
    local name="$1"
    name="${name//./_}"
    name="${name//:/_}"
    name="${name//\//_}"
    echo "$name"
}

# _lp_status_emoji <status> — return emoji for a session status
_lp_status_emoji() {
    case "$1" in
        pending)     echo "⏳" ;;
        progress)    echo "🚧" ;;
        review)      echo "👀" ;;
        important)   echo "🚨" ;;
        ready)       echo "✅" ;;
        *)           echo "" ;;
    esac
}

# _lp_bundle_pane_processes <session_name> — print the command lines running
# in the session's 'bundle' window (falls back to window index 2).
_lp_bundle_pane_processes() {
    local session="$1"
    local bundle_pane_tty

    bundle_pane_tty=$(tmux list-panes -t "$session:bundle" -F "#{pane_tty}" 2>/dev/null | head -n 1)
    if [[ -z "$bundle_pane_tty" ]]; then
        bundle_pane_tty=$(tmux list-panes -t "$session:2" -F "#{pane_tty}" 2>/dev/null | head -n 1)
    fi

    [[ -n "$bundle_pane_tty" ]] || return 1
    ps -t "$bundle_pane_tty" -o args=
}

# _lp_is_bundle_running <session_name> — check if bundle process is running
_lp_is_bundle_running() {
    _lp_bundle_pane_processes "$1" | grep -qE "java|ant|catalina\.sh|/start\.sh|/build\.sh|worktree (build|start)"
}

# _lp_is_bundle_building <session_name> — check if a bundle build is running
_lp_is_bundle_building() {
    _lp_bundle_pane_processes "$1" | grep -qE "/build\.sh|(^|/)ant( |$)|ant\.launch|worktree build"
}

# _lp_bundle_window_idle <session_name> — true when the 'bundle' window's
# pane is back at a shell prompt (the server process has exited).
_lp_bundle_window_idle() {
    local session="$1"
    local shell_name="${SHELL##*/}"
    [[ -z "$shell_name" ]] && shell_name="bash"

    local current_cmd
    current_cmd=$(tmux display-message -t "$session:bundle" -p "#{pane_current_command}")

    [[ "$current_cmd" == "$shell_name" || "$current_cmd" == "zsh" || "$current_cmd" == "bash" ]]
}

# _lp_update_tmux_status_line <session_name> — update tmux status-left
_lp_update_tmux_status_line() {
    local session="$1"
    local description status_name emoji status_part
    
    description=$(tmux show-option -t "$session" -qv @lp-description)
    status_name=$(tmux show-option -t "$session" -qv @lp-status)
    emoji=$(_lp_status_emoji "$status_name")
    
    status_part="${emoji:+$emoji }#($_LP_SCRIPTS_DIR/commands/session/icon.sh #S)"

    if [[ -n "$description" ]]; then
        status_part="$status_part($description)  "
    fi

    local label='#{?#{@lp-branch},#{@lp-branch},#S}'
    tmux set-option -t "$session" status-left "  $label  $status_part" || return $?
    tmux set-option -t "$session" status-left-length 100 || return $?
    tmux set-option -t "$session" status-interval 5 || return $?

    # Also update the terminal title
    _lp_set_tmux_titles "$session"
}

# _lp_set_tmux_titles <session_name> — set the host terminal title via tmux
_lp_set_tmux_titles() {
    local session="$1"
    local description status_name emoji title_string
    
    description=$(tmux show-option -t "$session" -qv @lp-description)
    status_name=$(tmux show-option -t "$session" -qv @lp-status)
    emoji=$(_lp_status_emoji "$status_name")
    
    # Note: Terminal title also supports #(...) format
    local label='#{?#{@lp-branch},#{@lp-branch},#S}'
    title_string="$label ${emoji:+$emoji }#($_LP_SCRIPTS_DIR/commands/session/icon.sh #S)"
    
    if [[ -n "$description" ]]; then
        title_string="$title_string- $description"
    fi
    
    tmux set-option -t "$session" set-titles on || return $?
    tmux set-option -t "$session" set-titles-string "$title_string"
}
