function jj_fork --description 'Create a new jj workspace and open it in a new tab'
    if test (count $argv) -lt 1
        echo "Usage: jj_fork <name>"
        return 1
    end

    set -l name $argv[1]
    set -l workspace_path (dirname (pwd))/$name

    jj workspace add "../$name" || return 1

    if command -q mise
        if mise -C $workspace_path trust --show | string match -q '*untrusted*'
            mise -C $workspace_path trust
        end
    end

    if test "$TERM_PROGRAM" = rex; and set -q REX_SESSION
        set -l window (rex window new -s $REX_SESSION $name -c $workspace_path --json | jq -er '.window_id'); or return 1
        rex window focus -s $REX_SESSION $window
    else
        cd $workspace_path
    end
end
