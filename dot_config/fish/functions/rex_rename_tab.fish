function rex_rename_tab --description "Rename the Rex tab containing the current pane"
    test "$TERM_PROGRAM" = rex; and set -q REX_BLOCK; or return 0
    set -l window (rex block inspect $REX_BLOCK --json 2>/dev/null | jq -er '.block.window_id'); or return 0
    rex window rename $window $argv[1] >/dev/null 2>&1
    return 0
end
