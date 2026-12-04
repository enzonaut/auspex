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

heal_check() {
    probe_hypr_config
    probe_unit_failed
    probe_apply_drift
    probe_system_step
}

# The clock. AUSPEX_HEAL_NOW (epoch seconds) replaces it in the tests.
heal_now() {
    printf '%s\n' "${AUSPEX_HEAL_NOW:-$(date +%s)}"
}

heal_iso() {
    date -u -d "@$(heal_now)" +%Y-%m-%dT%H:%M:%SZ
}

# heal_one_line <text>: replace tabs and newlines, so the text fits 1 field.
heal_one_line() {
    local text="${1//$'\t'/ }"
    printf '%s\n' "${text//$'\n'/ }"
}

# heal_log <run id> <fault id> <step> <outcome>: add 1 line to heal.log.
heal_log() {
    local dir
    dir="$(heal_state_dir)"
    mkdir -p "$dir" || return 1
    printf '%s\t%s\t%s\t%s\t%s\n' "$(heal_iso)" "$1" "$2" "$3" "$4" >>"$dir/heal.log"
}

# heal_log_not_hyprland: write the "not Hyprland" line at most once per day.
# The timer fires in Plasma too, so a line on each run would fill the log.
heal_log_not_hyprland() {
    local now day log
    now="$(heal_iso)"
    day="${now%%T*}"
    log="$(heal_state_dir)/heal.log"
    grep -qP "^${day}T[^\t]*\t-\t-\tgate\tnot Hyprland$" "$log" 2>/dev/null && return 0
    heal_log - - gate "not Hyprland"
}

# heal_gate: print why self-heal must do nothing now and return 1, or
# return 0. It reads XDG_CURRENT_DESKTOP before it calls hyprctl, so a
# Plasma session never runs hyprctl.
heal_gate() {
    if [[ -e "$(heal_state_dir)/off" || "${AUSPEX_HEAL:-}" == 0 ]]; then
        echo "self-heal is off"
        return 1
    fi
    if [[ "${XDG_CURRENT_DESKTOP:-}" != *Hyprland* ]] || ! heal_hypr_instance >/dev/null; then
        heal_log_not_hyprland || true
        echo "not Hyprland"
        return 1
    fi
}

# heal_kick <trigger>: record the trigger and start the heal unit without a
# wait. A kick from the heal agent (AUSPEX_HEAL_RUN set) only records it.
heal_kick() {
    local dir
    heal_gate || return 0
    dir="$(heal_state_dir)"
    mkdir -p "$dir" || return 0
    printf '%s\t%s\n' "$(heal_iso)" "$(heal_one_line "$1")" >>"$dir/triggers" || return 0
    [[ -n "${AUSPEX_HEAL_RUN:-}" ]] && return 0
    systemctl --user start --no-block auspex-heal.service >/dev/null 2>&1 || true
}

# heal_off <reason>: turn self-heal off until heal_on.
heal_off() {
    local dir
    dir="$(heal_state_dir)"
    mkdir -p "$dir" || return 1
    printf '%s\t%s\n' "$(heal_iso)" "$(heal_one_line "$1")" >"$dir/off" || return 1
    echo "self-heal is off"
}

heal_on() {
    rm -f "$(heal_state_dir)/off" || return 1
    echo "self-heal is on"
}

# heal_wait_apply: wait for the apply and undo lock, then release it at
# once, so an apply that the run starts can take it. It returns 1 when
# the lock is still held after the wait.
heal_wait_apply() {
    local fd rc=0
    mkdir -p "$AUSPEX_STATE" || return 1
    exec {fd}>>"$AUSPEX_STATE/lock" || return 1
    flock -w "${AUSPEX_HEAL_LOCK_WAIT:-60}" -s "$fd" || rc=1
    exec {fd}>&-
    return "$rc"
}

# heal_prune: remove run dirs older than 30 days. A run dir name starts
# with a digit, so the faults dir and other files stay.
heal_prune() {
    local dir="$1" limit
    limit=$(($(heal_now) - 30 * 86400))
    find "$dir" -mindepth 1 -maxdepth 1 -type d -name '[0-9]*' \
        ! -newermt "@$limit" -exec rm -rf {} + 2>/dev/null || true
}

# heal_drop_own_kicks <triggers file>: remove the kicks that the heal
# agent makes. Ticket 08 fills it; until then it keeps all lines.
heal_drop_own_kicks() {
    :
}

# heal_pass <run id> <timer 0|1>: move the triggers into the run dir and
# run the probes. With timer 1, an empty trigger list gets a timer line.
# With timer 0, an empty list after the drop ends the pass with no probe.
heal_pass() {
    local run="$1" timer="$2" dir rundir faults line
    dir="$(heal_state_dir)"
    rundir="$dir/$run"
    mkdir -p "$rundir" || return 1
    if [[ -e "$dir/triggers" ]]; then
        mv "$dir/triggers" "$rundir/triggers" || return 1
    fi
    touch "$rundir/triggers"
    heal_drop_own_kicks "$rundir/triggers"
    if [[ ! -s "$rundir/triggers" ]]; then
        if [[ "$timer" != 1 ]]; then
            rm -rf "$rundir"
            return 0
        fi
        printf '%s\ttimer\n' "$(heal_iso)" >"$rundir/triggers"
    fi
    faults="$(heal_check)"
    if [[ -z "$faults" ]]; then
        heal_log "$run" - probe "no fault"
        rm -rf "$rundir"
        return 0
    fi
    printf '%s\n' "$faults" >"$rundir/probe-before.txt"
    while IFS= read -r line; do
        heal_log "$run" "${line%%$'\t'*}" probe found
    done <<<"$faults"
}

# heal_run: 1 heal run (spec section 6). Only 1 run at a time; a 2nd run
# that finds the heal lock held does nothing.
heal_run() {
    local dir lockfd run
    heal_gate >/dev/null || return 0
    dir="$(heal_state_dir)"
    mkdir -p "$dir" || return 0
    exec {lockfd}>"$dir/lock" || return 0
    flock -n "$lockfd" || return 0
    heal_wait_apply || return 0
    heal_prune "$dir"
    run="$(date -u -d "@$(heal_now)" +%Y%m%dT%H%M%SZ)"
    heal_pass "$run" 1 || return 0
    [[ -s "$dir/triggers" ]] || return 0
    heal_pass "$run-2" 0 || return 0
}
