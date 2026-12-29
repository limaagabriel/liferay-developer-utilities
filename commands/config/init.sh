#!/bin/bash
source "$_LP_SCRIPTS_DIR/lib/init.sh"
source "$_LP_SCRIPTS_DIR/lib/bundle.sh"
lp_init_command "config" "init" "$@"

check_existing_config() {
    local config_file="${XDG_CONFIG_HOME:-$HOME/.config}/lp/config"

    [[ -f "$config_file" ]] || return 0

    lp_info "A config file already exists at '$config_file'."
    if lp_confirm "Overwrite it?"; then
        return 0
    fi
    lp_info "Aborted. Existing config left unchanged."
    return 1
}

prompt_for_value() {
    local var_name="$1"
    local description="$2"
    local default_value="$3"
    local input_value

    printf "%s [%s]: " "$description" "$default_value"
    read -r input_value

    if [[ -z "$input_value" ]]; then
        printf -v "$var_name" '%s' "$default_value"
    else
        printf -v "$var_name" '%s' "$input_value"
    fi
}

prompt_for_all_values() {
    lp_info "Creating per-user lp configuration."
    lp_info "Press Enter to accept the default shown in brackets."
    echo ""

    prompt_for_value BASE_PROJECT_DIR_VAL "Base project directory" "${BASE_PROJECT_DIR:-$HOME/dev/projects}"
    prompt_for_value MAIN_REPO_NAME_VAL "Main repository name" "${MAIN_REPO_NAME:-liferay-portal}"
    prompt_for_value EE_REPO_NAME_VAL "EE repository name" "${EE_REPO_NAME:-liferay-portal-ee}"
    prompt_for_value BUNDLES_DIR_VAL "Bundles directory" "${BUNDLES_DIR:-$HOME/dev/bundles}"
    prompt_for_value BASE_BUNDLES_DIR_VAL "Base bundles directory" "${BASE_BUNDLES_DIR:-$BUNDLES_DIR_VAL/.base}"
    prompt_for_value LIFERAY_USER_VAL "Liferay user name (for property files)" "${LIFERAY_USER:-$(whoami)}"
    prompt_for_value ENABLE_AUTOCOMPLETE_VAL "Enable tab completion (yes/no)" "${ENABLE_AUTOCOMPLETE:-yes}"
    prompt_for_value ENABLE_ALIASES_VAL "Enable simplified aliases (yes/no)" "${ENABLE_ALIASES:-yes}"
    prompt_for_value WORKTREE_LIMIT_VAL "Worktree limit" "${WORKTREE_LIMIT:-8}"
    prompt_for_value DEFAULT_DATABASE_VAL "Default database (hypersonic|mysql|postgresql)" "${DEFAULT_DATABASE:-hypersonic}"
    prompt_for_value SESSION_CUSTOM_WINDOWS_VAL "Custom session windows (name1:cmd1,name2:cmd2)" "${SESSION_CUSTOM_WINDOWS:-}"
    prompt_for_value ENABLE_PORT_OFFSET_VAL "Enable per-bundle port offsets for parallel servers (yes/no)" "${ENABLE_PORT_OFFSET:-no}"
    prompt_for_value PORT_BASELINE_VAL "Port baseline: master's HTTP port when port offsets are on" "${PORT_BASELINE:-8080}"
    prompt_for_value SESSION_BACKEND_VAL "Session backend (tmux|zellij)" "${SESSION_BACKEND:-tmux}"
    prompt_for_value CONTAINER_ENGINE_VAL "Container engine (auto|docker|podman)" "${CONTAINER_ENGINE:-auto}"
}

quote_for_config() {
    local value="$1"
    local quote="'"
    local escaped_quote="'\\''"

    printf "'%s'" "${value//$quote/$escaped_quote}"
}

write_config_file() {
    local config_file="${XDG_CONFIG_HOME:-$HOME/.config}/lp/config"
    local config_dir="$(dirname "$config_file")"

    if [[ ! -d "$config_dir" ]]; then
        mkdir -p "$config_dir"
    fi

    local session_custom_windows_literal
    session_custom_windows_literal="$(quote_for_config "$SESSION_CUSTOM_WINDOWS_VAL")"

    cat > "$config_file" <<EOF
# lp per-user configuration
# This file is sourced as bash (KEY=value format).
# Do NOT add executable statements, function definitions, or arbitrary code.
# Regenerate with: lp config init

BASE_PROJECT_DIR=$BASE_PROJECT_DIR_VAL
MAIN_REPO_NAME=$MAIN_REPO_NAME_VAL
EE_REPO_NAME=$EE_REPO_NAME_VAL
BUNDLES_DIR=$BUNDLES_DIR_VAL
BASE_BUNDLES_DIR=$BASE_BUNDLES_DIR_VAL
LIFERAY_USER=$LIFERAY_USER_VAL
ENABLE_AUTOCOMPLETE=$ENABLE_AUTOCOMPLETE_VAL
ENABLE_ALIASES=$ENABLE_ALIASES_VAL
WORKTREE_LIMIT=$WORKTREE_LIMIT_VAL
DEFAULT_DATABASE=$DEFAULT_DATABASE_VAL
SESSION_CUSTOM_WINDOWS=$session_custom_windows_literal
ENABLE_PORT_OFFSET=$ENABLE_PORT_OFFSET_VAL
PORT_BASELINE=$PORT_BASELINE_VAL
SESSION_BACKEND=$SESSION_BACKEND_VAL
CONTAINER_ENGINE=$CONTAINER_ENGINE_VAL
EOF
}

new_answers_enable_port_offset() {
    local ENABLE_PORT_OFFSET="$ENABLE_PORT_OFFSET_VAL"

    lp_port_offset_enabled
}

report_baseline_change() {
    local previous_baseline="$1"

    [[ "$PORT_BASELINE_VAL" != "$previous_baseline" ]] || return 0
    new_answers_enable_port_offset || return 0
    lp_info "PORT_BASELINE changed from $previous_baseline to $PORT_BASELINE_VAL."
    lp_info "Existing bundles keep their ports until you run 'lp bundle ports <branch>' for each one."
    lp_info "Restart running bundles after re-running lp bundle ports."
}

main() {
    check_existing_config || return 0
    local previous_baseline="${PORT_BASELINE:-8080}"
    prompt_for_all_values || return $?
    write_config_file || return $?

    local config_file="${XDG_CONFIG_HOME:-$HOME/.config}/lp/config"
    echo ""
    lp_success "Config written to '$config_file'."
    lp_info "Run 'lp config' to verify the resolved values."
    report_baseline_change "$previous_baseline" || return $?
}

main "$@"
