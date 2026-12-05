#!/usr/bin/env bash
# auspex:summary=Set a short faillock lockout: deny = 10, unlock_time = 60
# auspex:args=check | apply | undo
# auspex:level=3
# auspex:requires-sudo=true
# auspex:reads=system/files/faillock.conf

STEP_NAME=090-faillock
if [[ -z "${AUSPEX_STEP_DIR:-}" ]]; then
    AUSPEX_STEP_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd -P)"
fi
AUSPEX_REPO="${AUSPEX_REPO:-$(cd "$AUSPEX_STEP_DIR/../.." && pwd -P)}"
STEP_SOURCE="${AUSPEX_READS_DIR:-$AUSPEX_REPO}/system/files/faillock.conf"
STEP_TARGET="${AUSPEX_FAILLOCK_CONF:-/etc/security/faillock.conf}"
STEP_BACKUP="${AUSPEX_SYSTEM_STATE:-/var/lib/auspex}/$STEP_NAME.conf.orig"

# Print "key value" for each active line of the wanted file.
step_wanted() {
    local key value
    [[ -r "$STEP_SOURCE" ]] || {
        echo "cannot read $STEP_SOURCE" >&2
        return 1
    }
    while IFS='=' read -r key value; do
        key="${key//[[:space:]]/}"
        value="${value//[[:space:]]/}"
        [[ "$key" =~ ^[a-z_]+$ && "$value" =~ ^[0-9]+$ ]] || continue
        printf '%s %s\n' "$key" "$value"
    done <"$STEP_SOURCE"
}

# True when the line is an active (not commented) setting of the key.
step_is_key_line() {
    [[ "$1" =~ ^[[:space:]]*$2[[:space:]]*= ]]
}

check() {
    local key value line found
    [[ -r "$STEP_TARGET" ]] || return 1
    while read -r key value; do
        found=0
        while IFS= read -r line || [[ -n "$line" ]]; do
            step_is_key_line "$line" "$key" || continue
            line="${line#*=}"
            [[ "${line//[[:space:]]/}" == "$value" ]] || return 1
            found=1
        done <"$STEP_TARGET"
        ((found)) || return 1
    done < <(step_wanted)
}

apply() {
    local dir tmp key value line wanted
    local -A want=() seen=()
    wanted="$(step_wanted)" || return 1
    while read -r key value; do
        [[ -n "$key" ]] && want[$key]="$value"
    done <<<"$wanted"
    ((${#want[@]})) || {
        echo "no setting in $STEP_SOURCE" >&2
        return 1
    }
    [[ -f "$STEP_TARGET" ]] || {
        echo "missing $STEP_TARGET" >&2
        return 1
    }
    mkdir -p "$(dirname "$STEP_BACKUP")" || return 1
    if [[ ! -f "$STEP_BACKUP" ]]; then
        cp -p "$STEP_TARGET" "$STEP_BACKUP.tmp" || return 1
        mv -f -T "$STEP_BACKUP.tmp" "$STEP_BACKUP" || return 1
    fi
    dir="$(dirname "$STEP_TARGET")"
    tmp="$(mktemp "$dir/.faillock.conf.XXXXXX")" || return 1
    {
        while IFS= read -r line || [[ -n "$line" ]]; do
            for key in "${!want[@]}"; do
                if step_is_key_line "$line" "$key"; then
                    line="$key = ${want[$key]}"
                    seen[$key]=1
                    break
                fi
            done
            printf '%s\n' "$line"
        done <"$STEP_TARGET"
        while read -r key value; do
            [[ -n "${seen[$key]:-}" ]] || printf '%s = %s\n' "$key" "$value"
        done <<<"$wanted"
    } >"$tmp" || {
        rm -f "$tmp"
        return 1
    }
    if ! { chmod 644 "$tmp" && mv -f -T "$tmp" "$STEP_TARGET"; }; then
        rm -f "$tmp"
        return 1
    fi
}

undo() {
    local dir tmp
    [[ -f "$STEP_BACKUP" ]] || return 0
    dir="$(dirname "$STEP_TARGET")"
    tmp="$(mktemp "$dir/.faillock.conf.XXXXXX")" || return 1
    if ! { cp "$STEP_BACKUP" "$tmp" && chmod 644 "$tmp" && mv -f -T "$tmp" "$STEP_TARGET"; }; then
        rm -f "$tmp"
        return 1
    fi
    rm -f "$STEP_BACKUP"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    case "${1:-}" in
        check | apply | undo) "$1" ;;
        *)
            printf 'usage: %s check|apply|undo\n' "$0" >&2
            exit 2
            ;;
    esac
fi
