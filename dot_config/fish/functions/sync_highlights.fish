# Export format:
# 
# ---
# tags: []
# source_url: {{url}}
# ---
# {{#highlights}}
# {{content_md | blockquote}}
# {{#note}}
# 
# {{note}}
# {{/note}}
# {{^is_last}}
# 
# ---
# 
# {{/is_last}}
# {{/highlights}}
# ## References
# - [{{title}}]({{url}})

function sync_highlights --description "Sync highlighted GoodLinks articles into an Obsidian vault"
    argparse h/help 't/target=' d/dry-run v/verbose -- $argv
    or return 1

    if set -q _flag_help
        echo "Usage: sync_highlights -t TARGET [OPTIONS]"
        echo ""
        echo "Fetches highlighted GoodLinks articles and exports the highlights of any"
        echo "not already present in TARGET (matched by the source_url front matter"
        echo "field) as markdown into TARGET."
        echo ""
        echo "Options:"
        echo "  -t, --target TARGET   Target directory to copy new files into (required)"
        echo "  -d, --dry-run         Show what would be copied without copying"
        echo "  -v, --verbose         Print verbose output including import progress"
        echo "  -h, --help            Show this help"
        return 0
    end

    if not set -q _flag_target
        echo "Error: --target is required" >&2
        return 1
    end
    set -l target $_flag_target

    set -l creds (op item get GoodLinks --vault Private --format json 2>/dev/null | jq -r '
        [.fields[] | {(.label): .value}] | add | .base_url // "", .token // ""
    ')
    set -l base_url $creds[1]
    set -l token $creds[2]
    if test -z "$base_url" -o -z "$token"
        echo "Error: failed to load GoodLinks credentials from 1Password" >&2
        return 1
    end

    set -l existing_urls (fd -L -t f -e md . $target -X awk '
        FNR==1 { if ($0 != "---") nextfile; next }
        $0=="---" { nextfile }
        /^source_url:[ \t]*/ { sub(/^source_url:[ \t]*/, ""); print; nextfile }
    ' 2>/dev/null | string trim -c ' "\'')

    set -l ids
    set -l titles
    set -l urls
    set -l limit 100
    set -l offset 0
    set -l tmpfile (mktemp)

    while true
        xh --ignore-stdin --json GET "$base_url/api/v1/lists/highlighted" \
            "Authorization:Bearer $token" \
            "limit==$limit" "offset==$offset" includeRead==true >$tmpfile 2>/dev/null
        if test $status -ne 0
            echo "Error: failed to fetch highlighted links from GoodLinks" >&2
            rm -f $tmpfile
            return 1
        end

        set -l page (jq -r '.data[] | .id, (.title // .id), (.url // "")' $tmpfile)
        set -l count (math (count $page) / 3)
        if test $count -eq 0
            break
        end
        for j in (seq 1 3 (count $page))
            set -a ids $page[$j]
            set -a titles $page[(math $j + 1)]
            set -a urls $page[(math $j + 2)]
        end

        set -l has_more (jq -r '.hasMore // false' $tmpfile)
        if test "$has_more" != true
            break
        end
        set offset (math $offset + $count)
    end
    rm -f $tmpfile

    if set -q _flag_verbose
        echo "Found "(count $ids)" highlighted links, "(count $existing_urls)" already in $target"
    end

    set -l planned_paths
    for i in (seq 1 (count $ids))
        set -l id $ids[$i]
        set -l title $titles[$i]
        set -l url $urls[$i]

        if test -n "$url"; and contains -- $url $existing_urls
            continue
        end

        set -l safe_title (string replace -r -a '[/\\\\:*?"<>|]' '-' -- $title | string trim)
        set -l target_path "$target/$safe_title.md"
        set -l n 2
        while test -e $target_path; or contains -- $target_path $planned_paths
            set target_path "$target/$safe_title $n.md"
            set n (math $n + 1)
        end
        set -a planned_paths $target_path

        if set -q _flag_dry_run
            echo "Would fetch highlights for '$title' into $target_path"
            continue
        end

        set -l export_file (mktemp)
        set -l err_file (mktemp)
        xh --ignore-stdin --output $export_file GET \
            "$base_url/api/v1/links/$id/highlights/export" \
            "Authorization:Bearer $token" 2>$err_file
        if test $status -ne 0
            if not grep -q 404 $err_file
                echo "Warning: failed to fetch highlights for '$title' ("(string trim (cat $err_file))")" >&2
            end
            rm -f $export_file $err_file
            continue
        end
        rm -f $err_file

        mkdir -p $target
        mv $export_file $target_path
        echo "Copied $target_path"
    end
end
