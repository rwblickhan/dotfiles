function jj_join --description "Remove this jj workspace and close its tab"
    set -l name $argv[1]

    set -l current_root (jj workspace root)
    set -l default_root (jj workspace root --name default)

    if test -z "$name"
        for ws in (jj workspace list -T 'name ++ "\n"')
            if test (jj workspace root --name $ws) = "$current_root"
                set name $ws
                break
            end
        end
        if test -z "$name"
            echo "Could not determine the current workspace; pass a name explicitly." >&2
            return 1
        end
    end

    if test "$name" = default
        echo "Refusing to join the default workspace." >&2
        return 1
    end

    if not jj workspace root --name $name >/dev/null 2>&1
        echo "No such workspace: $name" >&2
        return 1
    end

    set -l undescribed "undescribed_ancestors($name@) & ~empty()"
    if test (jj log --no-graph -r $undescribed -T '"x\n"' | count) -gt 0
        echo "Refusing to join '$name': its stack has undescribed changes:" >&2
        jj log -r $undescribed >&2
        return 1
    end

    set -l workspace_root (jj workspace root --name $name)

    cd $default_root
    jj workspace remove $name; or return 1
    pi_move_sessions $workspace_root $default_root

    set -l session
    set -l window
    if test "$TERM_PROGRAM" = rex; and set -q REX_BLOCK
        set -l block (rex block inspect $REX_BLOCK --json 2>/dev/null | string collect)
        set session (printf '%s' $block | jq -er '.session_id')
        set window (printf '%s' $block | jq -er '.block.window_id')
    end

    if test -n "$session" -a -n "$window"; and test (rex window ls -s $session -q | count) -gt 1
        rex window close -s $session $window
    else
        collapse_layout
        rex_rename_tab (path basename $default_root)
        echo "Joined workspace '$name'; back in $default_root"
    end
end
