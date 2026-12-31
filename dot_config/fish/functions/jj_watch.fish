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
    set -l ticks (math "max(1, round($interval * 10))")
    or return

    set -l summary
    set -l show_preview false
    set -l preview
    set -l preview_key
    set -l read_key '
        saved=$(stty -g) || exit
        trap "stty $saved" EXIT
        trap "exit 130" INT TERM
        ticks=$1
        while [ "$ticks" -gt 0 ]; do
            wait=$((ticks > 100 ? 100 : ticks))
            stty -icanon -echo min 0 time "$wait" || exit
            key=$(dd bs=1 count=1 2>/dev/null) || exit
            [ -n "$key" ] && printf %s "$key" && exit
            ticks=$((ticks - wait))
        done
    '

    clear
    while true
        set -l size (string split ' ' -- (stty size </dev/tty 2>/dev/null))
        set -l rows $size[1]
        test -n "$rows"; or set rows $LINES
        set -l cols $size[2]
        test -n "$cols"; or set cols $COLUMNS

        set -l lines
        set -l footer
        if $show_preview
            set -l key $cols (jj log --ignore-working-copy --no-graph -r@ -T commit_id 2>&1)
            if test "$key" != "$preview_key"
                set preview (COLUMNS=$cols jj show --ignore-working-copy --color=always @ 2>&1)
                set preview_key $key
            end
            set lines $preview
            set footer '[p] back to log'
        else
            set lines (jj log --ignore-working-copy --color=always $summary -r$revisions $argv 2>&1)
            set footer '[s]ummary  [p]review'
        end
        set -l max (math $rows - 1)
        test (count $lines) -gt $max; and set lines $lines[1..$max]

        printf '\e[?2026h\e[?7l\e[H'
        printf '\e[K%s\n' $lines
        printf '\e[J\e[%d;1H\e[2m%s\e[0m\e[?7h\e[?2026l' $rows $footer

        set -l key (sh -c $read_key sh $ticks </dev/tty)
        or break

        switch "$key"
            case s
                if $show_preview
                    continue
                else if set -q summary[1]
                    set summary
                else
                    set summary --summary
                end
            case p
                if $show_preview
                    set show_preview false
                else
                    set show_preview true
                end
        end
    end
end
