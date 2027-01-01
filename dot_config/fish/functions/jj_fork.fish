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

    if test "$TERM_PROGRAM" = rex; and set -q REX_BLOCK
        set -l block (rex block inspect $REX_BLOCK --json | string collect); or return 1
        set -l session (printf '%s' $block | jq -er '.session_id'); or return 1
        set -l client (printf '%s' $block | jq -er '.block.owner'); or return 1
        set -l window (rex window new -s $session $name -c $workspace_path --json | jq -er '.window_id'); or return 1
        rex -C $client do session.select session_id=$session window_id=$window
    else
        cd $workspace_path
    end
end
