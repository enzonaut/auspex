#!/usr/bin/env bash
# Probes for auspex heal (docs/specs/self-heal.md). Each probe is read-only:
# it prints 0 or more fault lines and writes no file outside the heal dir.
# A fault line is "<id>\t<class>\t<subject>\t<text>", and the id is
# "<class>:<first 12 hex of sha256(class\tsubject\tnormalized text)>".
# shellcheck source-path=SCRIPTDIR source=common.sh
source "${AUSPEX:-$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/..}/lib/common.sh"

heal_state_dir() {
    printf '%s\n' "$AUSPEX_STATE/heal"
}

# heal_fault_id <class> <subject> <normalized text>
heal_fault_id() {
    local h
    h="$(auspex_hash_string "$1"$'\t'"$2"$'\t'"$3")" || return 1
    printf '%s:%s\n' "$1" "${h:0:12}"
}

# heal_fault_line <class> <subject> <text> [<normalized text>]: the id uses
# the normalized text, which is the text when no 4th argument is given.
heal_fault_line() {
    local class="$1" subject="$2" text="$3" norm id
    text="${text//$'\t'/ }"
    text="${text//$'\n'/ }"
    norm="${4-$text}"
    id="$(heal_fault_id "$class" "$subject" "$norm")" || return 1
    printf '%s\t%s\t%s\t%s\n' "$id" "$class" "$subject" "$text"
}

# heal_hypr_instance: print the signature of the newest live Hyprland
# instance. It reads "hyprctl instances -j", never the environment. It
# returns 1 when there is no live instance.
heal_hypr_instance() {
    local json sig pid
    json="$(hyprctl instances -j 2>/dev/null)" || return 1
    IFS=$'\t' read -r sig pid < <(jq -r \
        'if type == "array" and length > 0 then (max_by(.time) | "\(.instance)\t\(.pid)") else empty end' \
        <<<"$json" 2>/dev/null) || return 1
    [[ -n "$sig" && "$pid" =~ ^[0-9]+$ && -d "/proc/$pid" ]] || return 1
    printf '%s\n' "$sig"
}

# heal_hypr_normalize <text>: drop line and column numbers, so the same
# error at another line keeps its fault id.
heal_hypr_normalize() {
    sed -E 's/:[0-9]+(:[0-9]+)?:/:/g; s/(line|column|col) [0-9]+/\1 N/g' <<<"$1"
}

probe_hypr_config() {
    local sig json err subject
    sig="$(heal_hypr_instance)" || return 0
    json="$(hyprctl -i "$sig" -j configerrors 2>/dev/null)" || return 0
    while IFS= read -r err; do
        [[ -n "$err" ]] || continue
        subject=hyprland.lua
        [[ "$err" =~ ([^[:space:]:]+\.(lua|conf)) ]] && subject="${BASH_REMATCH[1]}"
        heal_fault_line hypr-config "$subject" "$err" "$(heal_hypr_normalize "$err")"
    done < <(jq -r '.[]? | strings | gsub("[\t\n]"; " ")' <<<"$json" 2>/dev/null)
}

# heal_units: the user units that auspex owns, without the heal units and
# without template units.
heal_units() {
    local f unit
    {
        for f in "$AUSPEX"/systemd/user/*.service; do
            [[ -e "$f" ]] && printf '%s\n' "${f##*/}"
        done
        echo herdr-desktop.service
    } | sort -u | while IFS= read -r unit; do
        [[ "$unit" == auspex-heal* || "$unit" == *@.service ]] && continue
        printf '%s\n' "$unit"
    done
}

probe_unit_failed() {
    local unit state
    while IFS= read -r unit; do
        state="$(systemctl --user is-failed "$unit" 2>/dev/null)" || true
        [[ "$state" == failed ]] && heal_fault_line unit-failed "$unit" failed
    done < <(heal_units)
}

# probe_apply_drift: compare each copy, render and tree target with the
# hash in the apply index. Merge targets are left out: auspex owns only
# some keys in them, so a hand edit there is normal.
probe_apply_drift() {
    local index hash mode rel now shown
    index="$(auspex_index_file)"
    [[ -f "$index" ]] || return 0
    while IFS=$'\t' read -r hash mode rel; do
        [[ -n "$rel" ]] || continue
        case "$mode" in copy | render | tree) ;; *) continue ;; esac
        shown='~'"/$rel"
        if [[ ! -e "$HOME/$rel" ]]; then
            heal_fault_line apply-drift "$shown" missing
            continue
        fi
        now="$(auspex_hash_file "$HOME/$rel" 2>/dev/null)" || now=""
        [[ "$now" == "$hash" ]] || heal_fault_line apply-drift "$shown" hand-edit
    done <"$index"
}

probe_system_step() {
    local out rc=0 line step err
    out="$("$AUSPEX/bin/auspex-check-system-steps" --static 2>/dev/null)" || rc=$?
    [[ "$rc" -eq 77 ]] && return 0
    while IFS= read -r line; do
        [[ "$line" =~ ^FAIL\ ([^:]+):\ ?(.*)$ ]] || continue
        step="${BASH_REMATCH[1]}"
        err="${BASH_REMATCH[2]}"
        heal_fault_line system-step "$step" "$err"
    done <<<"$out"
}

# heal_check: run the 4 probes in a fixed order and print their faults.
heal_check() {
    probe_hypr_config
    probe_unit_failed
    probe_apply_drift
    probe_system_step
}
