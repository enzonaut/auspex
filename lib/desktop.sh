# shellcheck shell=bash
# Shared helpers for the desktop commands (audio, net, bt, display, window,
# proc, look). Source it after lib/common.sh:
#   source "$AUSPEX/lib/desktop.sh"
#
# Exit codes: 1 tool failed, 2 usage, 3 tool not installed, 4 not a live
# Hyprland session, 5 the selector matched 0 or 2+ items.
#
# A function that must stop the command exits. When you call it in $(...),
# add "|| exit $?" so the command stops too.

if [[ -n "${AUSPEX_DESKTOP_LOADED:-}" ]]; then
    return 0
fi
AUSPEX_DESKTOP_LOADED=1

DESKTOP_JSON=0
DESKTOP_ARGS=()
DESKTOP_JQ=""

# desktop_die <code> <message>: print <message> to stderr and exit <code>.
desktop_die() {
    printf '%s\n' "$2" >&2
    exit "$1"
}

desktop_words() {
    printf '%s\n' "${DESKTOP_WORDS:-$(auspex_command_words "$0")}"
}

desktop_package() {
    case "$1" in
        wpctl) echo wireplumber ;;
        pw-dump) echo pipewire ;;
        nmcli) echo networkmanager ;;
        bluetoothctl) echo bluez-utils ;;
        hyprctl) echo hyprland ;;
        *) printf '%s\n' "$1" ;;
    esac
}

# desktop_tool <name>: print the path to call. The seam AUSPEX_<NAME> (with
# "-" as "_") wins over PATH. Exit 3 when the tool is not found.
desktop_tool() {
    local name="$1" seam path
    seam="AUSPEX_${name^^}"
    seam="${seam//-/_}"
    if [[ -n "${!seam:-}" ]]; then
        path="${!seam}"
        [[ -f "$path" && -x "$path" ]] || path=""
    else
        path="$(command -v "$name" 2>/dev/null)" || path=""
    fi
    [[ -n "$path" ]] ||
        desktop_die 3 "$name is not installed (package $(desktop_package "$name"))"
    printf '%s\n' "$path"
}

# desktop_timeout <tool> <args...>: print the time limit in seconds for this
# call, or nothing when the tool runs with no limit.
desktop_timeout() {
    case "$1" in
        bluetoothctl)
            if [[ -n "${AUSPEX_BT_TIMEOUT:-}" ]]; then
                echo "$AUSPEX_BT_TIMEOUT"
            elif [[ "${2:-}" == connect || "${2:-}" == disconnect ]]; then
                echo 20
            else
                echo 5
            fi
            ;;
        wpctl | nmcli) echo 5 ;;
    esac
}

# desktop_run <tool> <args...>: run the tool with its time limit. stdout
# passes through. On a failure, exit 1 with the first line of its stderr.
desktop_run() {
    local tool="$1" path secs errfile err rc=0
    shift
    path="$(desktop_tool "$tool")" || exit $?
    secs="$(desktop_timeout "$tool" "$@")"
    errfile="$(mktemp)"
    if [[ -n "$secs" ]]; then
        timeout "$secs" "$path" "$@" 2>"$errfile" || rc=$?
    else
        "$path" "$@" 2>"$errfile" || rc=$?
    fi
    err="$(head -n 1 "$errfile")"
    rm -f "$errfile"
    ((rc == 0)) && return 0
    if [[ -n "$secs" && $rc -eq 124 ]]; then
        [[ "$tool" == bluetoothctl ]] &&
            desktop_die 1 "bluetoothctl did not answer (is bluetooth.service running?)"
        desktop_die 1 "$tool did not answer in $secs s"
    fi
    desktop_die 1 "$tool failed: ${err:-exit $rc}"
}

# desktop_hypr: print the signature of the newest live Hyprland instance.
# The logic is a copy of heal_hypr_instance in lib/heal.sh. It reads
# "hyprctl instances -j", never HYPRLAND_INSTANCE_SIGNATURE. Exit 4 on KDE
# or when no instance is live.
desktop_hypr() {
    local words json sig="" pid=""
    words="$(desktop_words)"
    [[ "${XDG_CURRENT_DESKTOP:-}" == *KDE* ]] &&
        desktop_die 4 "auspex $words works only on Hyprland; this session is KDE Plasma"
    json="$(desktop_run hyprctl instances -j 2>/dev/null)" || json=""
    IFS=$'\t' read -r sig pid < <("$(desktop_tool jq)" -r \
        'if type == "array" and length > 0 then (max_by(.time) | "\(.instance)\t\(.pid)") else empty end' \
        <<<"$json" 2>/dev/null) || true
    [[ -n "$sig" && "$pid" =~ ^[0-9]+$ && -d "${AUSPEX_PROC:-/proc}/$pid" ]] ||
        desktop_die 4 "auspex $words works only on Hyprland; no running Hyprland instance"
    printf '%s\n' "$sig"
}

# desktop_hyprctl <args...>: run hyprctl against the live instance.
desktop_hyprctl() {
    local sig
    sig="$(desktop_hypr)" || exit $?
    desktop_run hyprctl -i "$sig" "$@"
}

# desktop_init <args...>: read --json (any position) and -h/--help. Sets
# DESKTOP_JSON (0 or 1), DESKTOP_ARGS (the other arguments) and DESKTOP_JQ.
# Exit 3 when jq is missing.
desktop_init() {
    local a
    DESKTOP_JSON=0
    DESKTOP_ARGS=()
    for a in "$@"; do
        case "$a" in
            --json) DESKTOP_JSON=1 ;;
            -h | --help)
                desktop_usage_line
                exit 0
                ;;
            *) DESKTOP_ARGS+=("$a") ;;
        esac
    done
    DESKTOP_JQ="$(desktop_tool jq)" || exit $?
}

desktop_usage_line() {
    local args=""
    [[ -f "$0" ]] && args="$(auspex_header "$0" args 2>/dev/null || true)"
    printf 'usage: auspex %s%s\n' "$(desktop_words)" "${args:+ $args}"
}

# desktop_usage: print the usage line to stderr and exit 2.
desktop_usage() {
    desktop_usage_line >&2
    exit 2
}

desktop_jq() {
    "$DESKTOP_JQ" "$@"
}

# desktop_split_tabs <line>: set the array "cells" to the tab-separated
# fields of <line>. An empty field stays (read -a drops it, because a tab
# is IFS white space).
desktop_split_tabs() {
    local rest="$1"
    cells=()
    while [[ "$rest" == *$'\t'* ]]; do
        cells+=("${rest%%$'\t'*}")
        rest="${rest#*$'\t'}"
    done
    cells+=("$rest")
}

# desktop_table: read tab-separated lines (the first is the header) and
# print them with the columns aligned and 2 spaces between them.
desktop_table() {
    local -a lines widths cells
    local line i n w out
    mapfile -t lines
    for line in "${lines[@]}"; do
        desktop_split_tabs "$line"
        for i in "${!cells[@]}"; do
            w="${widths[i]:-0}"
            ((${#cells[i]} > w)) && widths[i]=${#cells[i]} || widths[i]=$w
        done
    done
    for line in "${lines[@]}"; do
        desktop_split_tabs "$line"
        n=${#cells[@]}
        out=""
        for ((i = 0; i < n - 1; i++)); do
            out+="$(printf '%-*s' "${widths[i]}" "${cells[i]}")  "
        done
        printf '%s%s\n' "$out" "${cells[n - 1]:-}"
    done
}

# desktop_json_or_text <json> <text jq filter>: print <json> compact with
# --json, else the lines of the jq filter applied to <json>.
desktop_json_or_text() {
    if ((DESKTOP_JSON)); then
        desktop_jq -c . <<<"$1"
    else
        desktop_jq -r "$2" <<<"$1"
    fi
}

# desktop_json_or_table <json array> <header> <row jq filter>: print the
# array with --json, else a table. <header> and each row are tab-separated.
desktop_json_or_table() {
    if ((DESKTOP_JSON)); then
        desktop_jq -c . <<<"$1"
    else
        {
            printf '%s\n' "$2"
            desktop_jq -r ".[] | $3" <<<"$1"
        } | desktop_table
    fi
}

# desktop_match_fail <text> <candidates json array> <line jq filter>:
# report a selector that matched 0 or 2+ items, and exit 5. With --json,
# stdout is the candidate array.
desktop_match_fail() {
    local text="$1" json="$2" filter="$3" n
    n="$(desktop_jq length <<<"$json")"
    if ((n == 0)); then
        printf "no match for '%s'\n" "$text" >&2
    else
        printf "'%s' matches %s items:\n" "$text" "$n" >&2
        desktop_jq -r ".[] | $filter" <<<"$json" >&2
    fi
    ((DESKTOP_JSON)) && desktop_jq -c . <<<"$json"
    exit 5
}
