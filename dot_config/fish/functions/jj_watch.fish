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
    set -l ticks (math "min(250, max(1, round($interval * 10)))")
    or return

    set -l summary

    set -l tty_state (stty -g </dev/tty)
    or return
    set -l watch_tty -icanon -echo intr undef min 0 time $ticks
    stty $watch_tty </dev/tty

    clear
    while true
        set -l size (string split ' ' -- (stty size </dev/tty 2>/dev/null))
        set -l rows $size[1]
        test -n "$rows"; or set rows $LINES
        set -l cols $size[2]
        test -n "$cols"; or set cols $COLUMNS

        set -l lines (jj log --ignore-working-copy --color=always $summary -r$revisions $argv 2>&1)
        set -l max (math $rows - 1)
        test (count $lines) -gt $max; and set lines $lines[1..$max]

        printf '\e[?2026h\e[?7l\e[H'
        printf '\e[K%s\n' $lines
        printf '\e[J\e[%d;1H\e[2m[s]ummary  [p]review  [d]escribe\e[0m\e[?7h\e[?2026l' $rows

        set -l key (dd bs=1 count=1 </dev/tty 2>/dev/null)
        or break

        switch "$key"
            case \cc
                break
            case s
                if set -q summary[1]
                    set summary
                else
                    set summary --summary
                end
            case p
                COLUMNS=$cols jj show --ignore-working-copy --color=always @ 2>&1 |
                    LESS= less -R '-P[q] back to log' --lesskey-content='p quit;^C quit'
            case d
                stty $tty_state </dev/tty
                clear
                if not __jj_watch_describe
                    echo 'Press any key to return to log'
                    stty -icanon -echo intr undef min 1 time 0 </dev/tty
                    dd bs=1 count=1 </dev/tty &>/dev/null
                end
                stty $watch_tty </dev/tty
                clear
        end
    end

    stty $tty_state </dev/tty
end

function __jj_watch_describe
    set -l editor (jj config get ui.editor)
    or return

    set -l template (jj config get templates.draft_commit_description | string collect)
    or return

    set -l change (jj log --ignore-working-copy --no-graph --color=never -r @ -T change_id)
    or return

    set -l dir (mktemp -d)
    or return
    set -l file $dir/description.jjdescription

    jj log --ignore-working-copy --no-graph --color=never -r $change -T $template >$file
    and cp $file $file.orig
    and eval $editor (string escape -- $file) </dev/tty
    and if not cmp -s $file $file.orig
        set -l description (sed -e '/^JJ: ignore-rest/,$d' -e '/^JJ:/d' $file | string collect)
        set description (string trim --chars=\n -- "$description" | string collect)
        printf %s "$description" | jj describe --ignore-working-copy --quiet --stdin -r $change
        test $pipestatus[2] -eq 0
    end
    set -l result $status

    if test $result -eq 0
        rm -r $dir
    else
        echo "jj_watch: description not saved; draft kept in $file" >&2
    end
    return $result
end
