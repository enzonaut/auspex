# shellcheck shell=bash
# shellcheck disable=SC2016 # The $names in single quotes are jq variables.
# Helpers for the auspex proc commands. Source it after lib/common.sh and
# lib/desktop.sh, and call desktop_init first. The helpers read only files
# under /proc. They do not send a signal to a process. They set globals and
# do not use $(...), so a run over all pids does not fork per pid.

# proc_stat_ticks <stat file>: set PROC_T to utime + stime from 1 stat
# file. The comm field can hold spaces and ")", so the split is after the
# last ")". Fields 14 and 15 are at index 11 and 12 after the comm field.
proc_stat_ticks() {
    local line rest
    local -a f
    { read -r line <"$1"; } 2>/dev/null || return 1
    rest="${line##*) }"
    read -r -a f <<<"$rest"
    [[ "${f[11]:-}" =~ ^[0-9]+$ && "${f[12]:-}" =~ ^[0-9]+$ ]] || return 1
    PROC_T=$((f[11] + f[12]))
}

# proc_status <status file>: set PROC_U to the uid and PROC_R to VmRSS in
# kB. Return 1 when the file has no VmRSS line (a kernel thread) or is gone.
proc_status() {
    local key value
    PROC_U=""
    PROC_R=""
    while IFS=$' \t' read -r key value _; do
        case "$key" in
            Uid:) PROC_U="$value" ;;
            VmRSS:) PROC_R="$value" ;;
        esac
    done 2>/dev/null <"$1" || return 1
    [[ -n "$PROC_U" && -n "$PROC_R" ]]
}

# proc_user <uid>: set PROC_NAME_OF to the user name for <uid>, or to the
# uid when getent finds none. PROC_USERS caches each result.
declare -gA PROC_USERS=()
proc_user() {
    local entry
    if [[ -z "${PROC_USERS[$1]:-}" ]]; then
        if entry="$(getent passwd "$1" 2>/dev/null)" && [[ -n "$entry" ]]; then
            PROC_USERS[$1]="${entry%%:*}"
        else
            PROC_USERS[$1]="$1"
        fi
    fi
    PROC_NAME_OF="${PROC_USERS[$1]}"
}

# proc_snapshot <root>: read each <pid> folder under <root> and fill the
# arrays PROC_TICKS, PROC_UID, PROC_RSS and PROC_NAME. It skips a kernel
# thread and a process that ends while it reads.
declare -gA PROC_TICKS=() PROC_UID=() PROC_RSS=() PROC_NAME=()
proc_snapshot() {
    local dir pid name
    for dir in "$1"/*/; do
        pid="${dir%/}"
        pid="${pid##*/}"
        [[ "$pid" =~ ^[0-9]+$ ]] || continue
        proc_status "$dir/status" || continue
        proc_stat_ticks "$dir/stat" || continue
        { read -r name <"$dir/comm"; } 2>/dev/null || continue
        PROC_TICKS[$pid]="$PROC_T"
        PROC_UID[$pid]="$PROC_U"
        PROC_RSS[$pid]="$PROC_R"
        PROC_NAME[$pid]="${name//$'\t'/ }"
    done
}

# proc_rows <after root>: print 1 tab-separated line per process with
# "pid user delta rss_kib name". The delta is the stat ticks in <after
# root> less the ticks in PROC_TICKS. It skips a pid that is gone.
proc_rows() {
    local pid
    for pid in "${!PROC_TICKS[@]}"; do
        proc_stat_ticks "$1/$pid/stat" || continue
        ((PROC_T >= PROC_TICKS[$pid])) || continue
        proc_user "${PROC_UID[$pid]}"
        printf '%s\t%s\t%s\t%s\t%s\n' "$pid" "$PROC_NAME_OF" \
            "$((PROC_T - PROC_TICKS[$pid]))" "${PROC_RSS[$pid]}" "${PROC_NAME[$pid]}"
    done
}

# proc_top <by> <count> <interval> <hz>: read stdin (the proc_rows lines)
# and print {by, interval, processes}. CPU 100 is 1 full core.
proc_top() {
    desktop_jq -Rsc --arg by "$1" --argjson count "$2" --argjson interval "$3" \
        --argjson hz "$4" '
        [split("\n")[] | select(length > 0) | split("\t")
         | {pid: (.[0] | tonumber), user: .[1], delta: (.[2] | tonumber),
            rss: (.[3] | tonumber), name: (.[4:] | join("\t"))}]
        | (if $by == "cpu" then sort_by(-.delta, -.rss, .pid)
           else sort_by(-.rss, -.delta, .pid) end)
        | {by: $by, interval: $interval,
           processes: [.[:$count][]
               | {pid, user,
                  cpu: ((.delta * 1000 / ($hz * $interval)) | round / 10),
                  ram_mib: ((.rss / 1024) | round), name}]}'
}

# proc_table: read the proc_top object on stdin and print the text table.
proc_table() {
    {
        printf 'PID\tUSER\tCPU%%\tRAM_MIB\tNAME\n'
        desktop_jq -r '.processes[]
            | ((.cpu * 10) | round) as $t
            | "\(.pid)\t\(.user)\t\($t / 10 | floor).\($t % 10)\t\(.ram_mib)\t\(.name)"'
    } | desktop_table
}
