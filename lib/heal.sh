#!/usr/bin/env bash
# Probes for auspex heal (docs/specs/self-heal.md). Each probe is read-only:
# it prints 0 or more fault lines and writes no file outside the heal dir.
# A fault line is "<id>\t<class>\t<subject>\t<text>", and the id is
# "<class>:<first 12 hex of sha256(class\tsubject\tnormalized text)>".
# shellcheck source-path=SCRIPTDIR source=common.sh
source "${AUSPEX:-$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/..}/lib/common.sh"

HEAL_MAX_AGENT_STARTS_PER_DAY=6
HEAL_MAX_ATTEMPTS_PER_DAY=2
HEAL_COOLDOWN=1800
HEAL_DAY=86400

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

heal_now() {
    printf '%s\n' "${AUSPEX_HEAL_NOW:-$(date +%s)}"
}

heal_iso() {
    date -u -d "@$(heal_now)" +%Y-%m-%dT%H:%M:%SZ
}

heal_one_line() {
    local text="${1//$'\t'/ }"
    printf '%s\n' "${text//$'\n'/ }"
}

heal_log() {
    local run="$1" fault="$2" step="$3" outcome="$4" dir
    dir="$(heal_state_dir)"
    mkdir -p "$dir" || return 1
    printf '%s\t%s\t%s\t%s\t%s\n' "$(heal_iso)" "$run" "$fault" "$step" "$outcome" >>"$dir/heal.log"
}

heal_log_not_hyprland_once_a_day() {
    local now day log
    now="$(heal_iso)"
    day="${now%%T*}"
    log="$(heal_state_dir)/heal.log"
    grep -qP "^${day}T[^\t]*\t-\t-\tgate\tnot Hyprland$" "$log" 2>/dev/null && return 0
    heal_log - - gate "not Hyprland"
}

heal_gate() {
    if [[ -e "$(heal_state_dir)/off" || "${AUSPEX_HEAL:-}" == 0 ]]; then
        echo "self-heal is off"
        return 1
    fi
    if [[ "${XDG_CURRENT_DESKTOP:-}" != *Hyprland* ]] || ! heal_hypr_instance >/dev/null; then
        heal_log_not_hyprland_once_a_day || true
        echo "not Hyprland"
        return 1
    fi
}

heal_kick() {
    local dir
    heal_gate || return 0
    dir="$(heal_state_dir)"
    mkdir -p "$dir" || return 0
    printf '%s\t%s\n' "$(heal_iso)" "$(heal_one_line "$1")" >>"$dir/triggers" || return 0
    [[ -n "${AUSPEX_HEAL_RUN:-}" ]] && return 0
    systemctl --user start --no-block auspex-heal.service >/dev/null 2>&1 || true
}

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

heal_wait_apply() {
    local fd rc=0
    mkdir -p "$AUSPEX_STATE" || return 1
    exec {fd}>>"$AUSPEX_STATE/lock" || return 1
    flock -w "${AUSPEX_HEAL_LOCK_WAIT:-60}" -s "$fd" || rc=1
    exec {fd}>&-
    return "$rc"
}

# heal_run_time <dir name>: the epoch time in a run dir name (YYYYMMDDTHHMMSSZ[-N]).
heal_run_time() {
    local re='^([0-9]{4})([0-9]{2})([0-9]{2})T([0-9]{2})([0-9]{2})([0-9]{2})Z(-[0-9]+)?$'
    [[ "$1" =~ $re ]] || return 1
    local m=("${BASH_REMATCH[@]}")
    date -u -d "${m[1]}-${m[2]}-${m[3]} ${m[4]}:${m[5]}:${m[6]}" +%s 2>/dev/null
}

heal_prune() {
    local dir="$1" limit path t
    limit=$(($(heal_now) - 30 * 86400))
    for path in "$dir"/*/; do
        path="${path%/}"
        t="$(heal_run_time "${path##*/}")" || continue
        ((t < limit)) && rm -rf -- "$path"
    done
    return 0
}

HEAL_OWN_GENS=()

heal_newest_gen() {
    auspex_gen_list | tail -n 1
}

heal_drop_own_kicks() {
    local file="$1" tmp
    ((${#HEAL_OWN_GENS[@]})) && [[ -s "$file" ]] || return 0
    tmp="$(mktemp "$file.XXXXXX")" || return 0
    awk -F'\t' -v own=" ${HEAL_OWN_GENS[*]} " '
        { n = $2; if (sub(/^(apply|undo):/, "", n) && n ~ /^[0-9]+$/ && index(own, " " (n + 0) " ")) next; print }
    ' "$file" >"$tmp" && mv "$tmp" "$file"
}

heal_new_triggers() {
    local f tmp
    f="$(heal_state_dir)/triggers"
    [[ -s "$f" ]] || return 1
    tmp="$(mktemp "$f.XXXXXX")" || return 1
    mv "$f" "$tmp" || return 1
    heal_drop_own_kicks "$tmp"
    cat "$tmp" >>"$f"
    rm -f "$tmp"
    [[ -s "$f" ]]
}

heal_fault_file() {
    printf '%s\n' "$(heal_state_dir)/faults/$1.json"
}

heal_fault_get() {
    local f filter="$2"
    f="$(heal_fault_file "$1")"
    shift 2
    [[ -f "$f" ]] || return 0
    jq -r "$@" "$filter // empty" "$f" 2>/dev/null || true
}

heal_fault_set() {
    local id="$1" filter="$2" f tmp
    shift 2
    f="$(heal_fault_file "$id")"
    mkdir -p "${f%/*}" || return 1
    [[ -f "$f" ]] || printf '{"attempts":[]}\n' >"$f"
    tmp="$f.tmp"
    jq "$@" "$filter" "$f" >"$tmp" && mv "$tmp" "$f"
}

heal_fault_seen() {
    # shellcheck disable=SC2016 # $now and $day are jq variables
    heal_fault_set "$1" '.first_seen //= $now | .last_seen = $now | .attempts //= []
        | if .state == "fixed" and (.attempts | length) > 0
              and $now - (.attempts | last | .time) < $day
          then .attempts[-1].outcome = "came back" | .state = "open"
          else . end
        | .state //= "open" | if .state == "fixed" then .state = "open" else . end' \
        --argjson now "$(heal_now)" --argjson day "$HEAL_DAY"
}

heal_notify() {
    notify-send --app-name=auspex -u "$1" "$2" >/dev/null 2>&1 && return 0
    logger -t auspex-heal "$2" 2>/dev/null || printf '%s\n' "$2" >&2
}

heal_what_broke() {
    local id class subject text
    IFS=$'\t' read -r id class subject text <<<"$1"
    text="$(heal_one_line "$subject: $text")"
    printf '%s\n' "${text:0:80}"
}

heal_report() {
    local rundir="$1" file
    file="$rundir/report.md"
    [[ -f "$file" ]] || printf '# auspex heal run %s\n\n' "${rundir##*/}" >"$file"
    printf -- '- %s\n' "$2" >>"$file"
}

heal_probe_class() {
    case "$1" in
        hypr-config) probe_hypr_config ;;
        unit-failed) probe_unit_failed ;;
        apply-drift) probe_apply_drift ;;
        system-step) probe_system_step ;;
    esac
}

heal_still() {
    heal_probe_class "$2" | cut -f1 | grep -qxF "$1"
}

heal_debounce() {
    local run="$1" faults="$2" line id class
    if grep -qvP '^[^\t]+\tsystem-step\t' <<<"$faults"; then
        sleep "${AUSPEX_HEAL_DEBOUNCE:-10}"
    fi
    while IFS= read -r line; do
        IFS=$'\t' read -r id class _ <<<"$line"
        if [[ "$class" == system-step ]] || heal_still "$id" "$class"; then
            printf '%s\n' "$line"
        else
            heal_log "$run" "$id" debounce transient
        fi
    done <<<"$faults"
}

heal_remedy_do() {
    local sig
    case "$1" in
        hypr-config)
            sig="$(heal_hypr_instance)" || return 1
            hyprctl -i "$sig" reload >/dev/null 2>&1 || return 1
            sleep "${AUSPEX_HEAL_REMEDY_WAIT:-2}"
            echo "Reloaded Hyprland"
            ;;
        unit-failed)
            systemctl --user reset-failed "$2" >/dev/null 2>&1 || true
            systemctl --user restart "$2" >/dev/null 2>&1 || return 1
            sleep "${AUSPEX_HEAL_REMEDY_WAIT:-5}"
            echo "Restarted $2"
            ;;
        *) return 1 ;;
    esac
}

heal_remedy() {
    local run="$1" rundir="$2" line="$3" id class subject last did now
    IFS=$'\t' read -r id class subject _ <<<"$line"
    now="$(heal_now)"
    last="$(heal_fault_get "$id" .last_remedy)"
    if [[ -n "$last" ]] && ((now - last < 86400)); then
        heal_log "$run" "$id" remedy "skipped: 1 a day"
        return 1
    fi
    # shellcheck disable=SC2016 # $now is a jq variable
    heal_fault_set "$id" '.last_remedy = $now' --argjson now "$now"
    if ! did="$(heal_remedy_do "$class" "$subject")"; then
        heal_log "$run" "$id" remedy failed
        return 1
    fi
    mkdir -p "$rundir/$id"
    heal_probe_class "$class" >"$rundir/$id/probe-after.txt"
    if grep -q "^$id"$'\t' "$rundir/$id/probe-after.txt"; then
        heal_log "$run" "$id" remedy "not fixed"
        return 1
    fi
    heal_log "$run" "$id" remedy fixed
    heal_report "$rundir" "$id: $(heal_what_broke "$line"). $did."
    heal_notify low "auspex fixed: $(heal_what_broke "$line"). $did."
}

heal_hand_edit() {
    local run="$1" line="$2" id subject
    IFS=$'\t' read -r id _ subject _ <<<"$line"
    if [[ "$(heal_fault_get "$id" .state)" == hand-edit ]]; then
        heal_log "$run" "$id" hand-edit known
        return 0
    fi
    heal_notify normal "auspex: $subject differs from the last apply (hand edit?). Not changed. Report: auspex heal log"
    heal_fault_set "$id" '.state = "hand-edit"'
    heal_log "$run" "$id" hand-edit notified
}

heal_system() {
    local run="$1" rundir="$2" line="$3" id step prep=prepared
    IFS=$'\t' read -r id _ step _ <<<"$line"
    [[ "$(heal_fault_get "$id" .state)" != system ]] || return 0
    "$AUSPEX/bin/auspex" system prepare "$step" >/dev/null 2>&1 || prep="prepare failed"
    heal_notify critical "auspex: system step $step needs you. Run: auspex system apply $step"
    heal_fault_set "$id" '.state = "system"'
    heal_log "$run" "$id" system "$prep"
    heal_report "$rundir" "$id: $(heal_what_broke "$line"). System step $step: $prep. Run: auspex system apply $step"
}

heal_repo_busy() {
    local out paths=()
    out="$( (auspex_manifest_load >/dev/null 2>&1 && printf '%s\n' "${M_PATHS[@]}") 2>/dev/null)" || return 0
    [[ -n "$out" ]] && mapfile -t paths <<<"$out"
    out="$(git -C "$AUSPEX" status --porcelain -- manifest/user.tsv "${paths[@]}" 2>&1)" || return 0
    [[ -n "$out" ]]
}

heal_input_gens() {
    local n
    while IFS= read -r n; do
        [[ -n "$n" ]] || continue
        jq -c '{number, kind, actor, reason, targets: [.targets[]?.path]}' \
            "$(auspex_gen_dir "$n")/meta.json" 2>/dev/null || true
    done < <(auspex_gen_list 2>/dev/null | tail -3)
}

heal_input_hypr() {
    local subject="$1" text="$2" file dir n
    [[ "$text" =~ ${subject//./\\.}:([0-9]+) ]] || return 0
    n="${BASH_REMATCH[1]}"
    for dir in "$HOME/.config/hypr" "$AUSPEX/config/hypr"; do
        file="$dir/$subject"
        [[ -f "$file" ]] || continue
        printf '%s, lines %s to %s:\n' "$file" "$((n > 10 ? n - 10 : 1))" "$((n + 10))"
        awk -v n="$n" 'NR >= n - 10 && NR <= n + 10 { printf "%d: %s\n", NR, $0 }' "$file"
        return 0
    done
}

heal_input_context() {
    local class="$1" subject="$2" text="$3"
    case "$class" in
        hypr-config) heal_input_hypr "$subject" "$text" ;;
        unit-failed)
            systemctl --user status "$subject" --no-pager 2>&1 | head -40 || true
            journalctl --user -u "$subject" -n 20 --no-pager 2>&1 || true
            ;;
    esac
}

heal_md_section() {
    local fence='```'
    printf '## %s\n\n%s\n%s\n%s\n\n' "$1" "$fence" "$2" "$fence"
}

heal_write_input() {
    local rundir="$1" line="$2" also="$3" id class subject text
    IFS=$'\t' read -r id class subject text <<<"$line"
    mkdir -p "$rundir/$id" || return 1
    {
        printf '# auspex heal fault %s\n\n' "$id"
        printf -- '- class: %s\n- subject: %s\n- id: %s\n\n' "$class" "$subject" "$id"
        heal_md_section "Probe line" "$line"
        heal_md_section Triggers "$(cat "$rundir/triggers" 2>/dev/null)"
        heal_md_section "Last 3 generations" "$(heal_input_gens)"
        heal_md_section "git status --short" "$(git -C "$AUSPEX" status --short 2>&1)"
        heal_md_section "git log --oneline -5" "$(git -C "$AUSPEX" log --oneline -5 2>&1)"
        heal_md_section Context "$(heal_input_context "$class" "$subject" "$text")"
        heal_md_section "Earlier attempts" "$(heal_fault_get "$id" '.attempts[]? | tojson')"
        [[ -z "$also" ]] || heal_md_section "Also seen" "$also"
    } >"$rundir/$id/input.md"
}

heal_own_gens_since() {
    local n after
    after="$(heal_newest_gen)"
    for ((n = ${1:-0} + 1; n <= ${after:-0}; n++)); do
        HEAL_OWN_GENS+=("$n")
    done
}

heal_check_repo() {
    local run="$1" dir="$2" id="$3" step="$4" start rc=0 cmd=("$AUSPEX/bin/auspex" check --no-display)
    [[ -z "${AUSPEX_HEAL_CHECK:-}" ]] || cmd=("$AUSPEX_HEAL_CHECK")
    start="$SECONDS"
    "${cmd[@]}" >"$dir/$step.txt" 2>&1 || rc=$?
    if ((rc == 0)); then
        heal_log "$run" "$id" "$step" "pass ($((SECONDS - start)) s)"
    else
        heal_log "$run" "$id" "$step" "fail ($((SECONDS - start)) s)"
    fi
    return "$rc"
}

heal_fault_gone() {
    local rundir="$1" id="$2" class="$3" after="$1/$2/probe-after.txt" new
    sleep "${AUSPEX_HEAL_DEBOUNCE:-10}"
    heal_probe_class "$class" >"$after"
    cut -f1 "$after" | grep -qxF "$id" && return 1
    new="$(cut -f1 "$after" | grep -vxFf <(cut -f1 "$rundir/probe-before.txt" 2>/dev/null))"
    [[ -z "$new" ]]
}

heal_dirty_paths() {
    git -C "$AUSPEX" status --porcelain --untracked-files=all 2>/dev/null || true
}

heal_save_patch() {
    local dir="$1" head="$2"
    [[ -n "$head" ]] || return 0
    {
        git -C "$AUSPEX" diff "$head" HEAD
        git -C "$AUSPEX" diff HEAD
    } >"$dir/agent.patch" 2>/dev/null || true
}

heal_gen_meta() {
    jq -r "$2" "$(auspex_gen_dir "$1")/meta.json" 2>/dev/null || true
}

heal_gens_after() {
    auspex_gen_list 2>/dev/null | awk -v n="${1:-0}" '$1 > n + 0'
}

heal_operator_acted() {
    local gen="$1" head="$2" n
    while IFS= read -r n; do
        [[ "$(heal_gen_meta "$n" '.actor // empty')" == agent ]] || return 0
    done < <(heal_gens_after "$gen")
    [[ -n "$head" ]] || return 1
    git -C "$AUSPEX" log --format=%s "$head..HEAD" 2>/dev/null | grep -qv '^heal '
}

heal_undo_gens() {
    local id="$1" gen="$2" n found=""
    while IFS= read -r n; do
        [[ "$(heal_gen_meta "$n" '.reason // empty')" == "heal $id"* ]] && found=1
    done < <(heal_gens_after "$gen")
    [[ -n "$found" ]] || return 0
    AUSPEX_ACTOR=agent "$AUSPEX/bin/auspex" undo --to "${gen:-0}" >/dev/null 2>&1 || return 1
    heal_own_gens_since "$gen"
}

heal_revert_commits() {
    local id="$1" head="$2" sha subject
    [[ -n "$head" ]] || return 0
    while IFS=' ' read -r sha subject; do
        [[ "$subject" == "heal $id"* ]] || continue
        git -C "$AUSPEX" revert --no-edit "$sha" >/dev/null 2>&1 && continue
        git -C "$AUSPEX" revert --abort >/dev/null 2>&1 || true
        return 1
    done < <(git -C "$AUSPEX" log --format='%H %s' "$head..HEAD" 2>/dev/null)
}

heal_drop_changes() {
    local dirty_before="$1" line path
    while IFS= read -r line; do
        [[ -n "$line" ]] || continue
        grep -qxF -- "$line" <<<"$dirty_before" && continue
        path="${line:3}"
        if git -C "$AUSPEX" cat-file -e "HEAD:$path" 2>/dev/null; then
            git -C "$AUSPEX" checkout HEAD -- "$path" 2>/dev/null || return 1
        else
            git -C "$AUSPEX" rm -q --cached --ignore-unmatch -- "$path" >/dev/null 2>&1 || true
            rm -f -- "${AUSPEX:?}/$path" || return 1
        fi
    done < <(heal_dirty_paths)
}

heal_undo_agent() {
    local dir="$1" id="$2" gen="$3" head="$4" dirty="$5"
    heal_save_patch "$dir" "$head"
    if heal_operator_acted "$gen" "$head"; then
        echo "not undone"
    elif heal_undo_gens "$id" "$gen" && heal_revert_commits "$id" "$head" && heal_drop_changes "$dirty"; then
        echo undone
    else
        echo "not undone"
    fi
}

heal_call_agent() {
    local run="$1" rundir="$2" line="$3" id class outcome rc=0 files gen head dirty check=0 undo=""
    IFS=$'\t' read -r id class _ <<<"$line"
    gen="$(heal_newest_gen)"
    head="$(git -C "$AUSPEX" rev-parse HEAD 2>/dev/null)" || head=""
    dirty="$(heal_dirty_paths)"
    heal_check_repo "$run" "$rundir/$id" "$id" check-before || check=1
    AUSPEX_HEAL_RUN="$run" timeout 15m "$AUSPEX/bin/auspex-agent" --heal \
        --prompt-file "$rundir/$id/input.md" --report "$rundir/$id/agent.md" \
        >"$rundir/$id/agent.out" 2>&1 || rc=$?
    heal_own_gens_since "$gen"
    files="$(heal_changed_files "$head")"
    if ((rc != 0)); then
        outcome="failed (exit $rc)"
    elif ! heal_fault_gone "$rundir" "$id" "$class"; then
        outcome="not fixed"
    elif ! heal_check_repo "$run" "$rundir/$id" "$id" check-after && ((check == 0)); then
        outcome="not fixed"
    else
        outcome=fixed
    fi
    if [[ "$outcome" != fixed ]]; then
        undo="$(heal_undo_agent "$rundir/$id" "$id" "$gen" "$head" "$dirty")"
        heal_log "$run" "$id" undo "$undo"
    fi
    # shellcheck disable=SC2016 # $now, $run, $outcome and $undo are jq variables
    heal_fault_set "$id" '.attempts += [{time: $now, run: $run, outcome: $outcome}
            + (if $undo == "" then {} else {undo: $undo} end)]
        | .state = (if $outcome == "fixed" then "fixed" else "open" end)' \
        --argjson now "$(heal_now)" --arg run "$run" --arg outcome "$outcome" --arg undo "$undo"
    heal_log "$run" "$id" agent "$outcome"
    heal_agent_report "$rundir" "$id" "$(heal_what_broke "$line")" "$outcome" "$undo" "$files"
    heal_agent_notify "$id" "$(heal_what_broke "$line")" "$outcome" "$undo" "$files"
}

heal_changed_files() {
    [[ -n "$1" ]] || return 0
    git -C "$AUSPEX" diff --name-only "$1" HEAD 2>/dev/null | awk 'NR > 1 { printf ", " } { printf "%s", $0 }'
}

heal_agent_report() {
    local rundir="$1" id="$2" what="$3" outcome="$4" undo="$5" files="$6" l
    heal_report "$rundir" "$id: $what. Agent: $outcome${undo:+, $undo}. Changed: ${files:-none}. Report: $rundir/$id/agent.md"
    while IFS= read -r l; do
        printf '  - %s\n' "$l" >>"$rundir/report.md"
    done < <(grep -E '^(RESULT|CHANGED):' "$rundir/$id/agent.md" 2>/dev/null)
}

heal_agent_notify() {
    local id="$1" what="$2" outcome="$3" undo="$4" files="$5"
    if [[ "$outcome" == fixed ]]; then
        heal_notify normal "auspex fixed: $what. Changed: ${files:-none} (commit heal $id). Undo: auspex undo"
    elif [[ "$undo" == undone ]]; then
        heal_notify critical "auspex could not fix: $what. Its change is undone and reverted. Report: auspex heal log"
    else
        heal_notify critical "auspex could not fix: $what. Not undone: you changed the repo during the attempt. Report: auspex heal log"
    fi
}

heal_in_cooldown() {
    local last
    last="$(heal_fault_get "$1" '.attempts | last | .time')"
    [[ -n "$last" ]] && (($(heal_now) - last < HEAL_COOLDOWN))
}

heal_attempts_today() {
    # shellcheck disable=SC2016 # $since is a jq variable
    heal_fault_get "$1" '[.attempts[]? | select(.time > $since)] | length' \
        --argjson since "$(($(heal_now) - HEAL_DAY))"
}

heal_given_up() {
    local run="$1" line="$2" id n last now
    id="${line%%$'\t'*}"
    n="$(heal_attempts_today "$id")"
    ((${n:-0} >= HEAL_MAX_ATTEMPTS_PER_DAY)) || return 1
    now="$(heal_now)"
    last="$(heal_fault_get "$id" .given_up_notified)"
    if [[ -n "$last" ]] && ((now - last < HEAL_DAY)); then
        heal_fault_set "$id" '.state = "given-up"'
        heal_log "$run" "$id" agent given-up
        return 0
    fi
    # shellcheck disable=SC2016 # $now is a jq variable
    heal_fault_set "$id" '.state = "given-up" | .given_up_notified = $now' --argjson now "$now"
    heal_log "$run" "$id" agent "given-up, notified"
    heal_report "$(heal_state_dir)/$run" "$id: $(heal_what_broke "$line"). Given up after $n attempts in 24 h."
    heal_notify critical "auspex stopped trying: $(heal_what_broke "$line"). Report: auspex heal log"
}

heal_starts_today() {
    local f tmp
    f="$(heal_state_dir)/agent-starts"
    [[ -f "$f" ]] || { echo 0; return 0; }
    tmp="$(mktemp "$f.XXXXXX")" || return 1
    awk -F'\t' -v since="$(($(heal_now) - HEAL_DAY))" '$1 > since' "$f" >"$tmp" && mv "$tmp" "$f"
    wc -l <"$f"
}

heal_daily_cap() {
    local run="$1" line="$2" id n mark last
    id="${line%%$'\t'*}"
    n="$(heal_starts_today)"
    ((${n:-0} >= HEAL_MAX_AGENT_STARTS_PER_DAY)) || return 1
    heal_log "$run" "$id" agent "daily cap"
    heal_report "$(heal_state_dir)/$run" "$id: $(heal_what_broke "$line"). No agent: the daily cap of $HEAL_MAX_AGENT_STARTS_PER_DAY agent starts is reached."
    mark="$(heal_state_dir)/daily-cap-notified"
    last="$(cat "$mark" 2>/dev/null)"
    [[ -n "$last" ]] && (($(heal_now) - last < HEAL_DAY)) && return 0
    heal_now >"$mark"
    heal_notify normal "auspex found: $(heal_what_broke "$line"). Not fixed: the daily cap of $HEAL_MAX_AGENT_STARTS_PER_DAY agent starts is reached. Report: auspex heal log"
}

heal_agent() {
    local run="$1" rundir="$2" eligible="$3" line pick="" id also
    while IFS= read -r line; do
        id="${line%%$'\t'*}"
        if heal_given_up "$run" "$line"; then
            continue
        elif heal_in_cooldown "$id"; then
            heal_log "$run" "$id" agent cooldown
        elif [[ -z "$pick" ]]; then
            pick="$line"
        fi
    done <<<"$eligible"
    [[ -n "$pick" ]] || return 0
    id="${pick%%$'\t'*}"
    if heal_repo_busy; then
        heal_log "$run" "$id" agent "repo busy"
        heal_notify normal "auspex found: $(heal_what_broke "$pick"). Not fixed: the repo has uncommitted changes. Commit them, then auspex heal run"
        return 0
    fi
    heal_daily_cap "$run" "$pick" && return 0
    also="$(grep -vxF "$pick" <<<"$eligible")"
    heal_write_input "$rundir" "$pick" "$also" || return 0
    [[ -z "$also" ]] || heal_report "$rundir" "Also seen: $(cut -f1,3,4 <<<"$also" | tr '\t\n' ' ;')"
    printf '%s\t%s\t%s\n' "$(heal_now)" "$run" "$id" >>"$(heal_state_dir)/agent-starts"
    heal_call_agent "$run" "$rundir" "$pick"
}

heal_handle() {
    local run="$1" rundir="$2" faults line class text eligible=""
    faults="$(heal_debounce "$run" "$3")"
    while IFS= read -r line; do
        [[ -n "$line" ]] || continue
        IFS=$'\t' read -r _ class _ text <<<"$line"
        heal_fault_seen "${line%%$'\t'*}"
        case "$class:$text" in
            system-step:*) heal_system "$run" "$rundir" "$line" ;;
            apply-drift:hand-edit) heal_hand_edit "$run" "$line" ;;
            apply-drift:*) eligible+="$line"$'\n' ;;
            *) heal_remedy "$run" "$rundir" "$line" || eligible+="$line"$'\n' ;;
        esac
    done <<<"$faults"
    [[ -n "$eligible" ]] && heal_agent "$run" "$rundir" "${eligible%$'\n'}"
    return 0
}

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
    heal_handle "$run" "$rundir" "$faults"
}

heal_next_run() {
    local out
    if out="$(systemctl --user list-timers auspex-heal.timer --no-legend 2>/dev/null)" \
        && [[ "$out" == *auspex-heal.timer* ]]; then
        awk 'NR == 1 { print $1, $2, $3, $4 }' <<<"$out"
    else
        echo unknown
    fi
}

heal_status() {
    local dir f reason
    dir="$(heal_state_dir)"
    if [[ -f "$dir/off" ]]; then
        reason="$(cut -f2- "$dir/off")"
        echo "self-heal: off${reason:+ ($reason)}"
    else
        echo "self-heal: on"
    fi
    echo "next run: $(heal_next_run)"
    echo "open faults:"
    for f in "$dir"/faults/*.json; do
        [[ -f "$f" ]] || continue
        jq -r --arg id "$(basename "$f" .json)" \
            'select(.state != "fixed") | "  \($id)  \(.state // "open")  attempts: \(.attempts | length)"' \
            "$f" 2>/dev/null || true
    done
    echo "last outcomes:"
    [[ -f "$dir/heal.log" ]] && tail -n 5 "$dir/heal.log" | tr '\t' ' ' | sed 's/^/  /'
    return 0
}

# heal_show_log [<n>]: print report.md of the newest run, or of the run <n> back.
heal_show_log() {
    local n="${1:-0}" path runs=()
    for path in "$(heal_state_dir)"/*/report.md; do
        [[ -f "$path" ]] && heal_run_time "$(basename "$(dirname "$path")")" >/dev/null \
            && runs+=("$path")
    done
    ((n < ${#runs[@]})) || { auspex_warn "no heal report $n runs back"; return 1; }
    cat "${runs[${#runs[@]} - 1 - n]}"
}

heal_run() {
    local dir lockfd run
    [[ -z "${AUSPEX_HEAL_RUN:-}" ]] || return 0
    heal_gate >/dev/null || return 0
    dir="$(heal_state_dir)"
    mkdir -p "$dir" || return 0
    exec {lockfd}>"$dir/lock" || return 0
    flock -n "$lockfd" || return 0
    heal_wait_apply || return 0
    heal_prune "$dir"
    run="$(date -u -d "@$(heal_now)" +%Y%m%dT%H%M%SZ)"
    heal_pass "$run" 1 || return 0
    heal_new_triggers || return 0
    heal_pass "$run-2" 0 || return 0
    heal_new_triggers || true
}
