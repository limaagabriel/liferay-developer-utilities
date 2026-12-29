#!/bin/bash
# lp_container_engine — echo the engine CONTAINER_ENGINE selects.
lp_container_engine() {
    case "${CONTAINER_ENGINE:-auto}" in
        docker|podman) echo "$CONTAINER_ENGINE" ;;
        auto)
            if command -v docker &> /dev/null; then
                echo "docker"
            else
                echo "podman"
            fi
            ;;
        *)
            lp_error "Unknown CONTAINER_ENGINE '$CONTAINER_ENGINE'. Use one of: auto, docker, podman."
            return 1
            ;;
    esac
}

_lp_container_require() {
    command -v "$1" &> /dev/null || {
        lp_error "$1 is not installed (CONTAINER_ENGINE=${CONTAINER_ENGINE:-auto})."
        return 1
    }
}

_lp_container_docker() {
    _lp_container_require docker || return 1
    docker "$@"
}

_lp_in_toolbox() {
    [[ -e "${_LP_TOOLBOX_MARKER:-/run/.toolboxenv}" ]]
}

# A toolbox has to share the host's containers, so its own podman is ignored.
_lp_container_host_podman() {
    _lp_container_require flatpak-spawn || return 1
    flatpak-spawn --host podman "$@"
}

_lp_container_podman() {
    if _lp_in_toolbox; then
        _lp_container_host_podman "$@"
        return
    fi
    _lp_container_require podman || return 1
    podman "$@"
}

# lp_container <args...> — run the selected container engine with <args>.
lp_container() {
    local engine
    engine=$(lp_container_engine) || return 1
    "_lp_container_$engine" "$@"
}

# lp_container_logs_hint <name> — echo how to read <name>'s logs.
lp_container_logs_hint() {
    local engine note=""
    engine=$(lp_container_engine) || return 1
    if [[ "$engine" == "podman" ]] && _lp_in_toolbox; then
        note=" (run it on the host)"
    fi
    echo "'$engine logs $1'$note"
}

# lp_container_state <name> — echo running, stopped or missing; return 1 when the
# engine cannot tell.
lp_container_state() {
    local name="$1"
    local running existing

    running=$(lp_container ps --format '{{.Names}}') || return 1
    if grep -qx -- "$name" <<< "$running"; then
        echo "running"
        return 0
    fi

    existing=$(lp_container ps -a --format '{{.Names}}') || return 1
    if grep -qx -- "$name" <<< "$existing"; then
        echo "stopped"
    else
        echo "missing"
    fi
}
