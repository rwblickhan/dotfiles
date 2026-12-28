complete -c jj_watch -f
complete -c jj_watch -s n -l interval -x -a '0.5 1 2 5 10' -d 'Seconds between refreshes'
complete -c jj_watch -s r -l revisions -x -a '(complete -C "jj log -r "(commandline -ct | string replace -r "^(-r|--revisions=)" "" | string collect))' -d 'Revisions to show'
