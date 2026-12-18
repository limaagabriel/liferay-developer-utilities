#!/bin/bash

_LP_ZELLIJ_SESSION=""
_LP_ZELLIJ_ENV=()
_LP_ZELLIJ_TABS=()
_LP_ZELLIJ_FOCUS=""

_lp_session_zellij_installed() {
    command -v zellij >/dev/null 2>&1
}

_lp_session_zellij_inside() {
    [[ -n "$ZELLIJ" ]]
}

_lp_session_zellij_check_start() {
    return 0
}

# _lp_session_zellij_names <running|exited> — session names from `zellij list-sessions`;
# status 1 when zellij reports no sessions at all.
_lp_session_zellij_names() {
    local wanted="$1"
    local marker=" [Created "
    local lines line name rest

    lines=$(zellij list-sessions --no-formatting 2>/dev/null) || return 1
    while IFS= read -r line; do
        [[ "$line" == *"$marker"* ]] || continue
        name="${line%%"$marker"*}"
        rest="${line#*"$marker"}"
        if [[ "$rest" == *"(EXITED"* ]]; then
            [[ "$wanted" == "exited" ]] && echo "$name"
        else
            [[ "$wanted" == "running" ]] && echo "$name"
        fi
    done <<< "$lines"
    return 0
}

_lp_session_zellij_has() {
    _lp_session_zellij_names running | grep -qxF -- "$1"
}

_lp_session_zellij_kdl_string() {
    local value="$1"
    value="${value//\\/\\\\}"
    value="${value//\"/\\\"}"
    value="${value//$'\n'/\\n}"
    printf '"%s"' "$value"
}

_lp_session_zellij_reset() {
    _LP_ZELLIJ_SESSION=""
    _LP_ZELLIJ_ENV=()
    _LP_ZELLIJ_TABS=()
    _LP_ZELLIJ_FOCUS=""
}

_lp_session_zellij_queue_tab() {
    _LP_ZELLIJ_TABS+=("$1"$'\t'"$2"$'\t'"$3")
}

# zellij cannot add tabs to a session that does not exist yet, so new_session,
# new_window and select_window only queue state; attach commits it in one layout.
_lp_session_zellij_require_queued() {
    local session="$1"
    local op="$2"

    [[ -n "$_LP_ZELLIJ_SESSION" && "$_LP_ZELLIJ_SESSION" == "$session" ]] && return 0
    lp_error "'$op' needs 'new_session' for '$session' first: zellij creates the session when attaching."
    return 1
}

# _lp_session_zellij_new_session <session> <window> <cwd> <script> [VAR=value…]
_lp_session_zellij_new_session() {
    _lp_session_zellij_reset
    _LP_ZELLIJ_SESSION="$1"
    _LP_ZELLIJ_ENV=("${@:5}")
    _lp_session_zellij_queue_tab "$2" "$3" "$4"
}

_lp_session_zellij_decorate() {
    return 0
}

# _lp_session_zellij_new_window <session> <window> <cwd> <script>
_lp_session_zellij_new_window() {
    _lp_session_zellij_require_queued "$1" new_window || return $?
    _lp_session_zellij_queue_tab "$2" "$3" "$4"
}

_lp_session_zellij_select_window() {
    _lp_session_zellij_require_queued "$1" select_window || return $?
    _LP_ZELLIJ_FOCUS="$2"
}

# zellij refuses to create a session while a resurrectable (EXITED) one has the same name.
_lp_session_zellij_delete_exited() {
    local session="$1"

    _lp_session_zellij_names exited | grep -qxF -- "$session" || return 0
    zellij delete-session "$session"
}

_lp_session_zellij_layout_header() {
    echo "layout {"
    echo "    default_tab_template {"
    echo "        pane size=1 borderless=true {"
    echo "            plugin location=\"zellij:tab-bar\""
    echo "        }"
    echo "        children"
    echo "        pane size=2 borderless=true {"
    echo "            plugin location=\"zellij:status-bar\""
    echo "        }"
    echo "    }"
}

_lp_session_zellij_pane_args() {
    local script="$1"
    local shell="${SHELL:-bash}"
    local IFS=' '
    local words=()
    local var

    for var in "${_LP_ZELLIJ_ENV[@]}"; do
        words+=("$(_lp_session_zellij_kdl_string "$var")")
    done
    words+=("$(_lp_session_zellij_kdl_string "$shell")" '"-ic"')
    words+=("$(_lp_session_zellij_kdl_string "source $script; exec $shell")")
    echo "${words[*]}"
}

_lp_session_zellij_layout_tab() {
    local name cwd script
    local focus=""

    IFS=$'\t' read -r name cwd script <<< "$1"
    [[ "$name" == "$_LP_ZELLIJ_FOCUS" ]] && focus=" focus=true"
    echo "    tab name=$(_lp_session_zellij_kdl_string "$name") cwd=$(_lp_session_zellij_kdl_string "$cwd")$focus {"
    echo "        pane command=\"env\" {"
    echo "            args $(_lp_session_zellij_pane_args "$script")"
    echo "        }"
    echo "    }"
}

_lp_session_zellij_write_layout() {
    local file="$1"
    local tab

    {
        _lp_session_zellij_layout_header
        for tab in "${_LP_ZELLIJ_TABS[@]}"; do
            _lp_session_zellij_layout_tab "$tab"
        done
        echo "}"
    } > "$file"
}

# The LP_* variables go both into the panes (env args) and into zellij's own
# environment, so tabs the user opens later inherit them, like tmux's new-session -e.
_lp_session_zellij_launch() {
    env "${_LP_ZELLIJ_ENV[@]}" zellij --session "$1" --new-session-with-layout "$2"
}

# zellij silently ignores a layout file without the .kdl extension and opens a default session.
_lp_session_zellij_create_and_attach() {
    local session="$1"
    local base layout rc

    _lp_session_zellij_delete_exited "$session" || return $?
    base=$(mktemp) || return $?
    layout="$base.kdl"
    _lp_session_zellij_write_layout "$layout" || { rm -f "$base" "$layout"; return 1; }
    _lp_session_zellij_launch "$session" "$layout"
    rc=$?
    rm -f "$base" "$layout"
    _lp_session_zellij_reset
    return $rc
}

_lp_session_zellij_attach() {
    local session="$1"

    if [[ "$_LP_ZELLIJ_SESSION" == "$session" ]]; then
        _lp_session_zellij_create_and_attach "$session"
        return $?
    fi
    zellij attach "$session"
}

# _lp_session_zellij_new_detached <session> <cwd> <script> — a one-tab session, running in the background.
_lp_session_zellij_new_detached() {
    local session="$1"
    local cwd="$2"
    local script="$3"
    local shell="${SHELL:-bash}"

    _lp_session_zellij_delete_exited "$session" || return $?
    (cd "$cwd" && zellij attach --create-background "$session" -- "$shell" -ic "source $script; exec $shell")
}

_lp_session_zellij_attach_hint() {
    echo "zellij attach $1"
}

_lp_session_zellij_kill() {
    zellij delete-session --force "$1"
}

_lp_session_zellij_detach() {
    zellij action detach
}

_lp_session_zellij_welcome_text() {
    cat <<'EOF'
echo "  Navigation (zellij):";
echo "    The zellij status bar at the bottom lists the shortcuts of the current mode.";
echo "";
echo "  Session Commands:";
echo "    lp session exit (or detach) Detach from this session";
echo "    lp session enter          Re-enter an existing session";
EOF
}

# _lp_session_zellij_list — one display line per running session named after a known branch;
# status 1 when zellij has no running sessions.
_lp_session_zellij_list() {
    local running branch name

    running=$(_lp_session_zellij_names running) || return 1
    [[ -n "$running" ]] || return 1

    while IFS= read -r branch; do
        [[ -n "$branch" ]] || continue
        name=$(_lp_session_name "$branch")
        grep -qxF -- "$name" <<< "$running" && echo "  $name (zellij)"
    done < <(_lp_get_branches)
    return 0
}
