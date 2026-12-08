function backup
    set -gx B2_ACCOUNT_ID (op read "op://Private/Backblaze Backups/key_id")
    set -gx B2_ACCOUNT_KEY (op read "op://Private/Backblaze Backups/application_key")

    echo (set_color blue)(date "+%H:%M:%S") "==> sync_highlights"(set_color normal)
    sync_highlights -t ~/Documents/Obsidian\ Vaults/notes/

    if test -d ~/Downloads/markdown-export
        echo (set_color blue)(date "+%H:%M:%S") "==> sync_mochi"(set_color normal)
        sync_mochi
    else
        echo (set_color yellow)(date "+%H:%M:%S") "==> sync_mochi skipped (no ~/Downloads/markdown-export)"(set_color normal)
    end

    echo (set_color blue)(date "+%H:%M:%S") "==> sync_bookmarks import"(set_color normal)
    sync_bookmarks --links ~/links.json --cache ~/cache.db import

    echo (set_color blue)(date "+%H:%M:%S") "==> sync_bookmarks raindrop"(set_color normal)
    sync_bookmarks --links ~/links.json --cache ~/cache.db raindrop

    echo (set_color blue)(date "+%H:%M:%S") "==> backup"(set_color normal)
    restic -r (b2b_repository) backup --verbose ~/Calibre\ Library/ ~/Desktop/ ~/Developer/ ~/Documents/ ~/Downloads/ ~/Movies/Personal/ ~/Music/Personal/ ~/Pictures/Personal/ ~/Documents/Obsidian\ Vaults ~/Library/Group\ Containers/X5AZV975AG.com.soulmen.shared/Ulysses/

    echo (set_color green)(date "+%H:%M:%S") "==> done"(set_color normal)

end
