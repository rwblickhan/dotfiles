function jj_watch --description "Auto-refreshing jj log that never snapshots the working copy"
    argparse --ignore-unknown 'n/interval=' 'r/revisions=+' -- $argv
    or return

    if test (count $argv) -eq 0; and test -n "$OSC7577_TOKEN"
        set -l resume fish -c 'jj_watch $argv[2..]' jj_watch
        set -q _flag_interval; and set -a resume --interval $_flag_interval
        for revision in $_flag_revisions
            set -a resume --revisions $revision
        end
        if status is-interactive
            command $resume
            return
        end
        report_program_resume $resume
    end
    set -lu OSC7577_TOKEN

    set -l revisions 'present(@) | (stacks() & ancestors(unpublished(), 2)) | trunk() | bookmarks()'
    set -q _flag_revisions; and set revisions $_flag_revisions

    set -l interval 0.5
    set -q _flag_interval; and set interval $_flag_interval

    clear
    while true
        set -l lines (jj log --ignore-working-copy --color=always -r$revisions $argv 2>&1)
        set -l rows (string split ' ' -- (stty size </dev/tty 2>/dev/null))[1]
        test -n "$rows"; or set rows $LINES
        set -l max (math $rows - 1)
        test (count $lines) -gt $max; and set lines $lines[1..$max]

        printf '\e[?7l\e[H'
        printf '%s\e[K\n' $lines
        printf '\e[J\e[?7h'

        sleep $interval
        or break
    end
end
