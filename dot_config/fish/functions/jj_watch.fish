function jj_watch --description "Auto-refreshing jj log that never snapshots the working copy"
    argparse --ignore-unknown 'n/interval=' -- $argv
    or return

    set -l interval 0.5
    set -q _flag_interval; and set interval $_flag_interval

    clear
    while true
        set -l lines (jj log --ignore-working-copy --color=always $argv 2>&1)
        set -l max (math $LINES - 1)
        test (count $lines) -gt $max; and set lines $lines[1..$max]

        printf '\e[H'
        printf '%s\e[K\n' $lines
        printf '\e[J'

        sleep $interval
        or break
    end
end
