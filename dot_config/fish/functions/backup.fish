function backup
    set -gx B2_ACCOUNT_ID (op read "op://Private/Backblaze Backups/key_id")
    set -gx B2_ACCOUNT_KEY (op read "op://Private/Backblaze Backups/application_key")

    echo (set_color blue)(date "+%H:%M:%S") "==> sync_highlights"(set_color normal)
    __backup_status "sync_highlights"
    sync_highlights -t ~/Documents/Obsidian\ Vaults/notes/

    if test -d ~/Downloads/markdown-export
        echo (set_color blue)(date "+%H:%M:%S") "==> sync_mochi"(set_color normal)
    __backup_status "sync_mochi"
        sync_mochi
    else
        echo (set_color yellow)(date "+%H:%M:%S") "==> sync_mochi skipped (no ~/Downloads/markdown-export)"(set_color normal)
    end

    echo (set_color blue)(date "+%H:%M:%S") "==> sync_bookmarks import"(set_color normal)
    __backup_status "sync_bookmarks import"
    sync_bookmarks --links ~/links.json --cache ~/cache.db import

    echo (set_color blue)(date "+%H:%M:%S") "==> sync_bookmarks raindrop"(set_color normal)
    __backup_status "sync_bookmarks raindrop"
    sync_bookmarks --links ~/links.json --cache ~/cache.db raindrop

    set -l paths ~/Calibre\ Library/ ~/Desktop/ ~/Developer/ ~/Documents/ ~/Downloads/ ~/Movies/Personal/ ~/Music/Personal/ ~/Pictures/Personal/ ~/Documents/Obsidian\ Vaults ~/Library/Group\ Containers/X5AZV975AG.com.soulmen.shared/Ulysses/

    set -l seagate "/Volumes/Seagate Portable Drive"
    if test -d $seagate
        set -a paths $seagate/
    else
        echo (set_color yellow)(date "+%H:%M:%S") "==> $seagate skipped (not mounted)"(set_color normal)
    end

    echo (set_color blue)(date "+%H:%M:%S") "==> backup"(set_color normal)
    __backup_status "restic backup"
    restic -r (b2b_repository) backup --verbose \
        --exclude "$seagate/.DocumentRevisions-V100" \
        --exclude "$seagate/.Spotlight-V100" \
        --exclude "$seagate/.TemporaryItems" \
        --exclude "$seagate/.fseventsd" \
        $paths

    echo (set_color green)(date "+%H:%M:%S") "==> done"(set_color normal)

end

function __backup_status
    test "$TERM_PROGRAM" = rex; or return
    rex_status -t backup working $argv
end
