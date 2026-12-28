complete -c sync_highlights -f
complete -c sync_highlights -s t -l target -d 'Target directory to copy new files into' -x -a '(__fish_complete_directories)'
complete -c sync_highlights -s d -l dry-run -d 'Show what would be copied without copying'
complete -c sync_highlights -s v -l verbose -d 'Print verbose output including import progress'
complete -c sync_highlights -s h -l help -d 'Show help'
