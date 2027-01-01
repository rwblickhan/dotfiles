function pi_move_sessions --description "Move pi sessions from one working directory to another"
    if test (count $argv) -ne 2
        echo "Usage: pi_move_sessions <from-dir> <to-dir>" >&2
        return 1
    end

    set -l from $argv[1]
    set -l to $argv[2]
    test "$from" = "$to"; and return 0

    set -l agent_dir ~/.pi/agent
    set -q PI_CODING_AGENT_DIR; and set agent_dir $PI_CODING_AGENT_DIR
    set -l from_dir $agent_dir/sessions/--(string replace -r '^/' '' -- $from | string replace -ra '[/\\\\:]' -)--
    set -l to_dir $agent_dir/sessions/--(string replace -r '^/' '' -- $to | string replace -ra '[/\\\\:]' -)--

    set -l moved 0
    set -l failed 0
    for file in $from_dir/*.jsonl
        test (head -n 1 $file | jq -r '.cwd' 2>/dev/null | string collect) = "$from"; or continue

        set -l target $to_dir/(path basename $file)
        set -l tmp $target.tmp
        if test -e $target
            echo "Session already exists, skipping: $target" >&2
            set failed 1
            continue
        end

        if mkdir -p $to_dir
            and cp -p $file $tmp
            and head -n 1 $file | jq -c --arg cwd $to --arg from "$from_dir/" --arg to "$to_dir/" '
                .cwd = $cwd
                | if (.parentSession // "" | startswith($from)) then .parentSession = $to + .parentSession[($from | length):] else . end' >$tmp
            and tail -n +2 $file >>$tmp
            and touch -r $file $tmp
            and mv $tmp $target
            and rm $file
            set moved (math $moved + 1)
        else
            rm -f $tmp
            echo "Could not move session: $file" >&2
            set failed 1
        end
    end

    rmdir $from_dir 2>/dev/null
    test $moved -gt 0; and echo "Moved $moved pi session(s) to $to"
    return $failed
end
