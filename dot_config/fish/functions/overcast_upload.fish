function overcast_upload --description "Upload audio files to Overcast (requires Premium)"
    argparse h/help n/dry-run -- $argv
    or return 1

    if set -q _flag_help; or test (count $argv) -eq 0
        echo "Usage: overcast_upload [-n|--dry-run] <file>..."
        echo "  -n, --dry-run    Log in and check the upload form without uploading"
        set -q _flag_help
        return
    end

    for file in $argv
        if not test -f "$file"
            echo "File not found: $file" >&2
            return 1
        end
    end

    set -l item "op://Private/v65p6hyw773uox4dd7cqkexr64"
    set -l email (op read "$item/username" 2>/dev/null)
    set -l password (op read "$item/password" 2>/dev/null)
    if test -z "$email" -o -z "$password"
        echo "Failed to load Overcast credentials from 1Password" >&2
        return 1
    end

    set -l cookies (mktemp)
    set -l page (printf '%s' $password | curl -fsSL --compressed \
        --data-urlencode then=uploads \
        --data-urlencode email=$email \
        --data-urlencode password@- \
        -c $cookies \
        https://overcast.fm/login)
    or begin
        rm -f $cookies
        echo "Failed to log in to Overcast" >&2
        return 1
    end

    set -l policy (string match -rg 'name="policy" value="([^"]+)' -- $page)
    set -l signature (string match -rg 'name="signature" value="([^"]+)' -- $page)
    set -l access_key (string match -rg 'name="AWSAccessKeyId" value="([^"]+)' -- $page)
    set -l key_prefix (string match -rg 'data-key-prefix="([^"]+)' -- $page)
    if test -z "$policy" -o -z "$signature" -o -z "$access_key" -o -z "$key_prefix"
        rm -f $cookies
        echo "Overcast upload form not found: login failed, no Premium, or the page changed" >&2
        return 1
    end

    if set -q _flag_dry_run
        rm -f $cookies
        printf 'Would upload: %s\n' $argv
        return 0
    end

    set -l result 0
    for file in $argv
        set -l name (path basename -- $file | string replace -ra '[,"\x00-\x1f\x7f-\x9f]' '' | string replace -r '^[. ]+' '')
        set -l key $key_prefix$name
        set -l mime audio/mpeg
        if contains -- (path extension -- $file | string lower) .m4a .m4b .mp4
            set mime audio/mp4
        end
        set -l quoted (string replace -a '\\' '\\\\' -- $file $name | string replace -a '"' '\\"')

        echo "Uploading $file"
        curl -fL --progress-bar -o /dev/null \
            --form-string bucket=uploads-overcast \
            --form-string key=$key \
            --form-string AWSAccessKeyId=$access_key \
            --form-string acl=authenticated-read \
            --form-string policy=$policy \
            --form-string signature=$signature \
            --form-string success_action_status=201 \
            --form-string Content-Type=$mime \
            -F "file=@\"$quoted[1]\";filename=\"$quoted[2]\"" \
            https://uploads-overcast.s3.amazonaws.com/
        and curl -fsSL -o /dev/null \
            --form-string key=$key \
            -b $cookies \
            https://overcast.fm/podcasts/upload_succeeded
        and echo "Uploaded $file"
        or begin
            echo "Failed to upload $file" >&2
            set result 1
        end
    end

    rm -f $cookies
    return $result
end
