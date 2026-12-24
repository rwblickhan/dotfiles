complete -c sync_bookmarks -l cache -d 'Path to cache.db' -r -F
complete -c sync_bookmarks -l dry-run -d 'Show what would change without fetching or making any Raindrop.io changes'
complete -c sync_bookmarks -l force -d 'Allow deleting more than 10% of existing raindrops'
complete -c sync_bookmarks -s v -l verbose -d 'Print each link as it is fetched'
complete -c sync_bookmarks -s h -l help -d 'Print help (see more with \'--help\')'
complete -c sync_bookmarks -s V -l version -d 'Print version'
