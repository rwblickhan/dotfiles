function report_program_resume --description "Report how to resume a program to the terminal via OSC 7577"
    argparse --stop-nonopt c/clear p/pid= -- $argv
    or return 1

    if not set -q _flag_clear; and test (count $argv) -eq 0
        echo "Usage: report_program_resume [-p pid] (--clear | <command> [args...])" >&2
        return 1
    end

    test -n "$OSC7577_TOKEN"; or return 0

    set -l pid $fish_pid
    set -q _flag_pid; and set pid $_flag_pid

    set -l fields pid=$pid time=(date +%s)
    if set -q _flag_clear
        set -a fields clear=1
    else
        set -l encoded
        for arg in $argv
            set -a encoded (printf '%s' $arg | base64 | string join '')
        end
        set -a fields argv=(string join , -- $encoded) cwd=(printf '%s' $PWD | base64 | string join '')
    end

    set -l body (string join : -- $fields)
    set -l mac (printf '%s:%s' $body $OSC7577_TOKEN | shasum -a 256 | string split -f1 ' ')
    printf '\e]7577;%s:mac=%s\e\\' $body $mac 2>/dev/null >/dev/tty
    or true
end
