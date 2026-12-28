function overcast_credentials --description "Print the Overcast email and password from 1Password, one per line"
    set -l item "op://Private/v65p6hyw773uox4dd7cqkexr64"
    set -l email (op read "$item/username" 2>/dev/null)
    and set -l password (op read "$item/password" 2>/dev/null)
    if test -z "$email" -o -z "$password"
        echo "Failed to load Overcast credentials from 1Password" >&2
        return 1
    end
    printf '%s\n' $email $password
end
