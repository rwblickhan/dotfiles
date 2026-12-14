function rex_workspace_layout --description "Split the current Rex pane into the coding agent workspace layout"
    if command -q jj
        set -l top_left (rex split -b $REX_BLOCK --split=left --focus=false -c $PWD --json -- fish -C jj_watch | jq -er '.block_ids[0]'); or return
        rex split -b $top_left --split=below --focus=false -c $PWD --json >/dev/null; or return
    else
        rex split -b $REX_BLOCK --split=left --focus=false -c $PWD --json >/dev/null; or return
    end

    pi
end
