#!/bin/bash

_LP_BUNDLE_CLONE_MODE_FILE="${BUNDLES_DIR}/.clone-mode"
_LP_BUNDLE_META_FILE=".lp-bundle-meta"
_LP_BUNDLE_OFFSET_FILE=".worktree-port-offset"

_LP_PORT_KINDS="http https shutdown ajp osgi es-http es-transport arquillian dataguard glowroot jpda"
_LP_MAX_PORT_OFFSET=99
_LP_MIN_PORT=1024
_LP_MAX_PORT=65535

_lp_port_base() {
    case "$1" in
        http)         echo 8080 ;;
        https)        echo 8443 ;;
        shutdown)     echo 8005 ;;
        ajp)          echo 8009 ;;
        osgi)         echo 11311 ;;
        es-http)      echo 9201 ;;
        es-transport) echo 9301 ;;
        arquillian)   echo 32763 ;;
        dataguard)    echo 42763 ;;
        glowroot)     echo 4000 ;;
        jpda)         echo 8000 ;;
        *)            echo "" ;;
    esac
}

# lp_port_offset_enabled — returns 0 if ENABLE_PORT_OFFSET is truthy.
lp_port_offset_enabled() {
    local val
    val=$(printf '%s' "${ENABLE_PORT_OFFSET:-no}" | tr '[:upper:]' '[:lower:]')
    case "$val" in
        yes|true|1) return 0 ;;
        *)          return 1 ;;
    esac
}

# lp_bundle_offset <branch> — echo the offset for a bundle.
# Returns 0 for master, contents of .worktree-port-offset otherwise, 0 if missing.
lp_bundle_offset() {
    local branch="$1"
    [[ -z "$branch" ]] && { echo 0; return; }
    [[ "$branch" == "master" ]] && { echo 0; return; }

    local offset_file="$BUNDLES_DIR/$branch/$_LP_BUNDLE_OFFSET_FILE"
    if [[ -f "$offset_file" ]]; then
        cat "$offset_file"
    else
        echo 0
    fi
}

# lp_is_plain_integer <value> — returns 0 for a non-negative integer without leading zeros.
lp_is_plain_integer() {
    local plain_integer='^(0|[1-9][0-9]*)$'
    [[ "$1" =~ $plain_integer ]]
}

# lp_is_integer_in_range <value> <low> <high> — returns 0 if value is a plain integer within [low, high].
# The digit-count check keeps the numeric comparison clear of overflow.
lp_is_integer_in_range() {
    local value="$1"
    local low="$2"
    local high="$3"
    lp_is_plain_integer "$value" || return 1
    [[ ${#value} -le ${#high} ]] || return 1
    [[ "$value" -ge "$low" && "$value" -le "$high" ]]
}

# lp_port_baseline_range — echo "<low> <high>": the HTTP ports for which every kind, up to the largest
# offset, stays within the unprivileged port range.
lp_port_baseline_range() {
    local http_base kind base min_base max_base
    http_base=$(_lp_port_base http)
    for kind in $_LP_PORT_KINDS; do
        base=$(_lp_port_base "$kind")
        [[ -z "$min_base" || "$base" -lt "$min_base" ]] && min_base=$base
        [[ -z "$max_base" || "$base" -gt "$max_base" ]] && max_base=$base
    done
    echo "$((_LP_MIN_PORT - min_base + http_base)) $((_LP_MAX_PORT - _LP_MAX_PORT_OFFSET - max_base + http_base))"
}

_lp_port_baseline_is_default() {
    [[ -z "$PORT_BASELINE" || "$PORT_BASELINE" == "$(_lp_port_base http)" ]]
}

_lp_port_baseline_shift() {
    local low high
    read -r low high <<< "$(lp_port_baseline_range)"
    lp_is_integer_in_range "$PORT_BASELINE" "$low" "$high" || {
        lp_error "Invalid PORT_BASELINE '$PORT_BASELINE': expected an integer between $low and $high."
        return 1
    }
    echo $((PORT_BASELINE - $(_lp_port_base http)))
}

# lp_port_shift — echo how far PORT_BASELINE moves every port from its Liferay default.
# 0 when offsets are off or the baseline is unset or the default; returns 1 for an invalid baseline.
lp_port_shift() {
    lp_port_offset_enabled || { echo 0; return 0; }
    _lp_port_baseline_is_default && { echo 0; return 0; }
    _lp_port_baseline_shift
}

# lp_port <kind> <offset> <shift> — echo the port of a kind: Liferay default + shift + offset.
lp_port() {
    local base
    base=$(_lp_port_base "$1")
    [[ -n "$base" ]] || return 1
    echo $((base + $3 + $2))
}

# lp_bundle_port <kind> <branch> — echo computed port for a kind.
lp_bundle_port() {
    local kind="$1"
    local branch="$2"
    local port_shift offset
    port_shift=$(lp_port_shift) || return $?
    offset=$(lp_bundle_offset "$branch")
    lp_port "$kind" "$offset" "$port_shift"
}

# lp_bundle_port_table <branch> — print "kind\tport" lines for every known kind.
lp_bundle_port_table() {
    local branch="$1"
    local kind port_shift offset
    port_shift=$(lp_port_shift) || return $?
    offset=$(lp_bundle_offset "$branch")
    for kind in $_LP_PORT_KINDS; do
        printf '%s\t%s\n' "$kind" "$(lp_port "$kind" "$offset" "$port_shift")"
    done
}

_lp_regex_escape() {
    printf '%s' "$1" | sed 's/[][\.*^$/]/\\&/g'
}

_lp_ensure_trailing_newline() {
    local file="$1"
    [[ -s "$file" && -n "$(tail -c 1 "$file")" ]] || return 0
    echo >> "$file"
}

# lp_set_property <file> <key> <value> — make <file> hold exactly one "key=value" line.
lp_set_property() {
    local file="$1"
    local key="$2"
    local value="$3"
    local pattern
    pattern=$(_lp_regex_escape "$key")

    [[ -f "$file" ]] || : > "$file" || return $?
    [[ -w "$file" ]] || { lp_error "Cannot write to $file"; return 1; }
    sed -i "/^[[:space:]]*${pattern}=/d" "$file" || return $?
    _lp_ensure_trailing_newline "$file" || return $?
    printf '%s=%s\n' "$key" "$value" >> "$file"
}

# lp_get_property <file> <key> — echo the value of the first "key=value" line (whitespace around "="
# allowed); empty when absent.
lp_get_property() {
    local file="$1"
    local key="$2"
    local pattern
    pattern=$(_lp_regex_escape "$key")

    [[ -f "$file" ]] || return 1
    sed -n "s/^[[:space:]]*${pattern}[[:space:]]*=[[:space:]]*//p" "$file" 2>/dev/null | head -n 1
}

# lp_bundle_tomcat_dir [bundle_dir] — echo the first tomcat-* dir of the bundle (default $BUNDLE_DIR).
lp_bundle_tomcat_dir() {
    local bundle_dir="${1:-$BUNDLE_DIR}"
    find "$bundle_dir" -maxdepth 1 -type d -name "tomcat-*" 2>/dev/null | head -n 1
}

# lp_server_xml_element <kind> — echo the server.xml element holding the port of a kind.
lp_server_xml_element() {
    case "$1" in
        shutdown)            echo "Server" ;;
        http|ajp|https)      echo "Connector" ;;
        *)                   return 1 ;;
    esac
}

# lp_server_xml_marker <kind> — echo the sed regex that picks the element of a kind; empty for Server.
lp_server_xml_marker() {
    case "$1" in
        shutdown) echo "" ;;
        http)     echo 'protocol="HTTP/1\.1"' ;;
        ajp)      echo 'protocol="AJP/1\.3"' ;;
        https)    echo '\(SSLEnabled="true"\|Http11NioProtocol\)' ;;
        *)        return 1 ;;
    esac
}

_lp_server_xml_element_tags() {
    local server_xml="$1"
    local element="$2"
    tr '\n' ' ' < "$server_xml" \
        | sed 's/<!--\([^-]\|-[^-]\)*-->//g' \
        | grep -o "<${element}[[:space:]][^>]*>"
}

# lp_bundle_server_xml_port <kind> [bundle_dir] — echo the port server.xml holds for a kind
# (shutdown|http|ajp|https), ignoring XML comments. Prints nothing and returns 1 when absent or not a plain number.
lp_bundle_server_xml_port() {
    local kind="$1"
    local bundle_dir="${2:-$BUNDLE_DIR}"
    local element marker tomcat_dir port
    element=$(lp_server_xml_element "$kind") || return 1
    marker=$(lp_server_xml_marker "$kind") || return 1
    tomcat_dir=$(lp_bundle_tomcat_dir "$bundle_dir")
    [[ -n "$tomcat_dir" && -f "$tomcat_dir/conf/server.xml" ]] || return 1

    port=$(_lp_server_xml_element_tags "$tomcat_dir/conf/server.xml" "$element" \
        | grep -e "$marker" | head -n 1 \
        | sed -n 's#.*[[:space:]]port="\([^"]*\)".*#\1#p')
    case "$port" in
        ''|*[!0-9]*) return 1 ;;
    esac
    echo "$port"
}

_lp_bundle_probe_clone_mode() {
    if [[ -f "$_LP_BUNDLE_CLONE_MODE_FILE" ]]; then
        cat "$_LP_BUNDLE_CLONE_MODE_FILE"
        return 0
    fi

    mkdir -p "$BUNDLES_DIR" || return 1

    local probe_src probe_dst mode
    probe_src=$(mktemp -p "$BUNDLES_DIR" .clone-probe-src.XXXXXX) || return 1
    probe_dst="${probe_src}.dst"
    echo "probe" > "$probe_src"

    if cp --reflink=always "$probe_src" "$probe_dst" 2>/dev/null; then
        mode="reflink"
    else
        mode="copy"
    fi

    rm -f "$probe_src" "$probe_dst"
    echo "$mode" > "$_LP_BUNDLE_CLONE_MODE_FILE"
    echo "$mode"
}

_lp_bundle_clone() {
    local src="$1"
    local dst="$2"

    [[ -d "$src" ]] || { lp_error "Source bundle not found: $src"; return 1; }
    [[ -e "$dst" ]] && { lp_error "Destination already exists: $dst"; return 1; }

    local mode
    mode=$(_lp_bundle_probe_clone_mode)

    case "$mode" in
        reflink)
            lp_run cp --reflink=always -a "$src" "$dst"
            ;;
        copy)
            lp_run cp -a "$src" "$dst"
            ;;
        *)
            lp_error "Unknown clone mode: $mode"
            return 1
            ;;
    esac
}

_lp_bundle_init_mutable_state() {
    local bundle_dir="$1"
    [[ -d "$bundle_dir" ]] || { lp_error "Bundle dir not found: $bundle_dir"; return 1; }

    local dir
    for dir in data osgi/state work logs; do
        rm -rf "$bundle_dir/$dir"
        mkdir -p "$bundle_dir/$dir"
    done

    local tomcat_dir
    for tomcat_dir in "$bundle_dir"/tomcat-*/; do
        [[ -d "$tomcat_dir" ]] || continue
        for dir in temp work logs; do
            rm -rf "$tomcat_dir/$dir"
            mkdir -p "$tomcat_dir/$dir"
        done
    done
}

_lp_bundle_resolve_base() {
    local name="$1"
    local path="$BASE_BUNDLES_DIR/$name"

    [[ -z "$name" ]] && { lp_error "Base bundle name is required."; return 1; }
    [[ -d "$path" ]] || {
        lp_error "Base bundle '$name' not found at $path."
        lp_error "Run 'lp base build $name' first."
        return 1
    }

    echo "$path"
}

_lp_bundle_meta_get() {
    local bundle_dir="$1"
    local key="$2"
    local file="$bundle_dir/$_LP_BUNDLE_META_FILE"

    [[ -f "$file" ]] || { echo ""; return 0; }
    sed -n "s/^${key}=//p" "$file" | head -n 1
}

_lp_bundle_write_meta() {
    local bundle_dir="$1"
    local source_label="$2"
    local bundle_name="$3"
    local source_worktree="${4:-$WORKTREE_DIR}"

    [[ -d "$bundle_dir" ]] || { lp_error "Bundle dir not found: $bundle_dir"; return 1; }

    local commit="unknown" commit_short="unknown" branch="unknown"
    if [[ -d "$source_worktree/.git" || -f "$source_worktree/.git" ]]; then
        commit=$(git -C "$source_worktree" rev-parse HEAD 2>/dev/null || echo "unknown")
        commit_short=$(git -C "$source_worktree" rev-parse --short HEAD 2>/dev/null || echo "unknown")
        branch=$(git -C "$source_worktree" rev-parse --abbrev-ref HEAD 2>/dev/null || echo "unknown")
    fi

    local built_at host
    built_at=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
    host=$(hostname)

    local file="$bundle_dir/$_LP_BUNDLE_META_FILE"
    {
        echo "LP_BUNDLE_NAME=$bundle_name"
        echo "LP_BUNDLE_SOURCE=$source_label"
        echo "LP_BUNDLE_COMMIT=$commit"
        echo "LP_BUNDLE_COMMIT_SHORT=$commit_short"
        echo "LP_BUNDLE_BRANCH=$branch"
        echo "LP_BUNDLE_BUILT_AT=$built_at"
        local caller="${BASH_SOURCE[1]:-}"
        if [[ -n "$caller" ]]; then
            caller="$(basename "$(dirname "$caller")")/$(basename "$caller")"
        else
            caller="?"
        fi
        echo "LP_BUNDLE_BUILT_BY=lp/$caller"
        echo "LP_HOST=$host"
    } > "$file"

    if [[ "$source_label" == base:* ]]; then
        local base_name="${source_label#base:}"
        local base_path="$BASE_BUNDLES_DIR/$base_name"
        local base_commit
        base_commit=$(_lp_bundle_meta_get "$base_path" "LP_BUNDLE_COMMIT")
        [[ -z "$base_commit" ]] && base_commit="unknown"
        echo "LP_BASE_NAME=$base_name" >> "$file"
        echo "LP_BASE_COMMIT=$base_commit" >> "$file"
    fi
}

_lp_bundle_format_age() {
    local built_at="$1"
    [[ -z "$built_at" ]] && { echo "?"; return; }

    local built_epoch now_epoch diff
    built_epoch=$(date -u -d "$built_at" +%s 2>/dev/null) || { echo "?"; return; }
    now_epoch=$(date -u +%s)
    diff=$((now_epoch - built_epoch))

    if (( diff < 60 )); then
        echo "${diff}s"
    elif (( diff < 3600 )); then
        echo "$((diff/60))m"
    elif (( diff < 86400 )); then
        echo "$((diff/3600))h"
    else
        echo "$((diff/86400))d"
    fi
}

_LP_WARMUP_WAIT_ATTEMPTS="${_LP_WARMUP_WAIT_ATTEMPTS:-900}"
_LP_WARMUP_REQUESTS="${_LP_WARMUP_REQUESTS:-3}"
_LP_WARMUP_INTERVAL="${_LP_WARMUP_INTERVAL:-5}"

# A timed-out request still counts: Tomcat accepted it, so the portal has seen it.
_lp_bundle_http_reached() {
    curl -s -o /dev/null --max-time 5 "http://localhost:$1/"
    [[ $? -ne 7 ]]
}

# lp_bundle_warmup <http-port> — waits (bounded) for the port to accept
# connections, then sends a few requests so the portal starts initializing.
lp_bundle_warmup() {
    local port="$1"
    lp_wait_until "$_LP_WARMUP_WAIT_ATTEMPTS" _lp_bundle_http_reached "$port" || return 1
    lp_info "Warm-up: port $port answered, sending $_LP_WARMUP_REQUESTS more requests"

    local i
    for ((i = 1; i <= _LP_WARMUP_REQUESTS; i++)); do
        sleep "$_LP_WARMUP_INTERVAL"
        curl -s -o /dev/null --max-time 60 "http://localhost:$port/"
    done
}
