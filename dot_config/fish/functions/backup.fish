function backup --description "Sync notes and bookmarks, then back up to Backblaze with restic"
    argparse h/help p/prune c/check -- $argv
    or return 1

    if set -q _flag_help
        echo "Usage: backup [OPTIONS]"
        echo ""
        echo "Options:"
        echo "  -p, --prune   Apply the retention policy and prune the repository after backing up"
        echo "  -c, --check   Verify repository integrity after backing up"
        echo "  -h, --help    Show this help"
        return 0
    end

    set -l creds (op item get "Backblaze Backups" --vault Private --format json | jq -r '
        [.fields[] | {(.label): .value}] | add | .key_id // "", .application_key // "", .repository // "", .restic_password // ""
    ')
    if test -z "$creds[1]" -o -z "$creds[2]" -o -z "$creds[3]"
        __backup_log red "failed to load Backblaze credentials from 1Password"
        return 1
    end
    set -lx B2_ACCOUNT_ID $creds[1]
    set -lx B2_ACCOUNT_KEY $creds[2]
    set -lx RESTIC_REPOSITORY $creds[3]
    if test -n "$creds[4]"
        set -fx RESTIC_PASSWORD $creds[4]
    end

    set -l failed
    set -l warned

    __backup_step sync_highlights sync_highlights -t ~/Documents/Obsidian\ Vaults/notes/
    or set -a failed sync_highlights

    __backup_step sync_mochi sync_mochi
    or set -a failed sync_mochi

    __backup_step "sync_bookmarks import" sync_bookmarks --links ~/links.json --cache ~/cache.db import
    or set -a failed "sync_bookmarks import"

    __backup_step "sync_bookmarks raindrop" sync_bookmarks --links ~/links.json --cache ~/cache.db raindrop
    or set -a failed "sync_bookmarks raindrop"

    set -l paths ~/Calibre\ Library/ ~/Desktop/ ~/Developer/ ~/Documents/ ~/Downloads/ ~/Movies/Personal/ ~/Music/Personal/ ~/Pictures/Personal/ ~/Library/Group\ Containers/X5AZV975AG.com.soulmen.shared/Ulysses/

    set -l seagate "/Volumes/Seagate Portable Drive"
    if test -d $seagate
        set -a paths $seagate/
    else
        __backup_log yellow "$seagate skipped (not mounted)"
    end

    set -l excludes --exclude-caches \
        --exclude "$seagate/.DocumentRevisions-V100" \
        --exclude "$seagate/.Spotlight-V100" \
        --exclude "$seagate/.TemporaryItems" \
        --exclude "$seagate/.fseventsd"
    set -l exclude_file ~/.config/restic/excludes
    if test -f $exclude_file
        set -a excludes --exclude-file $exclude_file
    end

    __backup_step "restic backup" restic backup --verbose $excludes $paths
    set -l backup_status $status
    switch $backup_status
        case 0
        case 3
            set -a warned "restic backup (some files could not be read)"
        case '*'
            set -a failed "restic backup"
    end

    if set -q _flag_prune; and contains -- $backup_status 0 3
        __backup_step "restic forget --prune" restic forget --keep-daily 7 --keep-weekly 5 --keep-monthly 12 --keep-yearly 3 --prune
        or set -a failed "restic forget"
    end

    if set -q _flag_check
        __backup_step "restic check" restic check
        or set -a failed "restic check"
    end

    if set -q warned[1]
        __backup_log yellow "warnings: "(string join ", " -- $warned)
    end
    if set -q failed[1]
        __backup_log red "failed: "(string join ", " -- $failed)
        return 1
    end
    __backup_log green done
end

function __backup_step
    set -l name $argv[1]
    __backup_log blue $name
    if test "$TERM_PROGRAM" = rex
        rex_status -t backup working $name
    end
    $argv[2..]
end

function __backup_log
    echo (set_color $argv[1])(date "+%H:%M:%S") "==> $argv[2..]"(set_color normal)
end
