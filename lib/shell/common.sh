#!/usr/bin/env bash

# Shared shell helpers. Callers are expected to enable errexit/nounset/pipefail.

log() {
    local level=$1
    shift
    printf '%s [%s] %s\n' "$(date --iso-8601=seconds)" "$level" "$*" >&2
}

fatal() {
    log ERROR "$*"
    exit 1
}

require_command() {
    command -v "$1" >/dev/null 2>&1 || fatal "Required command not found: $1"
}

require_root() {
    if [[ ${OMV_CUSTOMIZATIONS_TESTING:-0} != 1 && $EUID -ne 0 ]]; then
        fatal "This command must run as root"
    fi
}

trim() {
    local value=$1
    value=${value#"${value%%[![:space:]]*}"}
    value=${value%"${value##*[![:space:]]}"}
    printf '%s' "$value"
}

config_validate() {
    local file=$1 line number=0 key
    [[ -f $file && ! -L $file ]] || fatal "Configuration is not a regular file: $file"

    declare -A seen=()
    while IFS= read -r line || [[ -n $line ]]; do
        ((number += 1))
        line=$(trim "$line")
        [[ -z $line || $line == \#* ]] && continue
        [[ $line =~ ^[A-Z][A-Z0-9_]*= ]] || fatal "Invalid configuration at $file:$number"
        key=${line%%=*}
        [[ -z ${seen[$key]+present} ]] || fatal "Duplicate key $key in $file"
        seen[$key]=1
    done < "$file"
}

config_get() {
    local file=$1 wanted=$2 default=${3-} line key value
    while IFS= read -r line || [[ -n $line ]]; do
        line=$(trim "$line")
        [[ -z $line || $line == \#* ]] && continue
        key=${line%%=*}
        if [[ $key == "$wanted" ]]; then
            value=${line#*=}
            trim "$value"
            return 0
        fi
    done < "$file"
    printf '%s' "$default"
}

require_bool() {
    case $2 in
        true|false) ;;
        *) fatal "$1 must be true or false (got: $2)" ;;
    esac
}

require_uint() {
    [[ $2 =~ ^[0-9]+$ ]] || fatal "$1 must be an unsigned integer (got: $2)"
}

require_safe_id() {
    [[ $2 =~ ^[a-z0-9][a-z0-9_-]*$ ]] || fatal "$1 contains unsafe characters: $2"
}

atomic_write() {
    local path=$1 value=$2 directory temporary
    directory=$(dirname -- "$path")
    mkdir -p -- "$directory"
    temporary=$(mktemp --tmpdir="$directory" .state.XXXXXX)
    chmod 600 "$temporary"
    printf '%s\n' "$value" > "$temporary"
    mv -f -- "$temporary" "$path"
}

read_timestamp() {
    local path=$1
    [[ -f $path ]] || return 1
    local value
    IFS= read -r value < "$path"
    [[ $value =~ ^[0-9]+$ ]] || return 1
    printf '%s' "$value"
}

run_hooks() {
    local phase=$1 directory=$2 hook
    [[ -d $directory ]] || return 0
    while IFS= read -r -d '' hook; do
        log INFO "Running $phase hook: $(basename -- "$hook")"
        "$hook" "$phase"
    done < <(find "$directory" -maxdepth 1 -type f -perm /111 -print0 | sort -z)
}

