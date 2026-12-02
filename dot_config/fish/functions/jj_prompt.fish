function jj_prompt
    if jj root --quiet 2>/dev/null 1>/dev/null
        set jj_data (jj log --ignore-working-copy -r @ --no-graph -T 'empty ++ "\n" ++ description.first_line() ++ "\n" ++ local_bookmarks' 2>/dev/null)
        set jj_lines (string split "\n" $jj_data)
        set jj_empty $jj_lines[1]
        set jj_desc $jj_lines[2]
        set jj_bm $jj_lines[3]
        set jj_closest_bm (jj log --ignore-working-copy -r 'closest_bookmark(@)' --no-graph -T 'bookmarks ++ "\n"' 2>/dev/null | string match -rv '^\s*$')
        set jj_closest_bm (string split ' ' "$jj_closest_bm[1]")[1]
        set jj_ws_lines (jj workspace list --ignore-working-copy -T 'if(target.current_working_copy(), name) ++ "\n"' 2>/dev/null)
        set jj_ws
        if test (count $jj_ws_lines) -gt 1
            set jj_ws (string match -rv '^\s*$' $jj_ws_lines)[1]
        end

        # revision
        # jj green
        set_color --bold bcc95f
        if test "$jj_empty" = true
            echo -n " (empty)"
        end
        if test -z "$jj_desc"
            echo -n " (no description set)"
        else
            if test (string length $jj_desc) -gt 20
                echo -n " "(string sub -l 20 $jj_desc)"…"
            else
                echo -n " $jj_desc"
            end
        end
        set_color normal

        # bookmark
        # jj purple
        set_color --bold bc99d4
        if test -n "$jj_bm"
            echo -n " on "
            if test (string length $jj_bm) -gt 20
                echo -n (string sub -l 20 $jj_bm)"…"
            else
                echo -n $jj_bm
            end
            set_color normal
        end

        if test -n "$jj_closest_bm"
            echo -n " (🌿 "
            if test (string length $jj_closest_bm) -gt 20
                echo -n (string sub -l 20 $jj_closest_bm)"…"
            else
                echo -n $jj_closest_bm
            end
            echo -n ")"
            set_color normal
        end

        # workspace
        if test -n "$jj_ws"
            set_color --bold brgreen
            echo -n " $jj_ws@"
            set_color normal
        end
    else
        echo -n (fish_git_prompt)
    end
end
