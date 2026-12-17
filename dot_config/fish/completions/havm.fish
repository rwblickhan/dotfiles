set -l cmds status create start stop restart ip open snapshots snapshot restore delete-snapshot

complete -c havm -f
complete -c havm -n "not __fish_seen_subcommand_from $cmds" -a status -d 'Show VM and web UI status'
complete -c havm -n "not __fish_seen_subcommand_from $cmds" -a create -d 'Download Home Assistant OS and create the VM'
complete -c havm -n "not __fish_seen_subcommand_from $cmds" -a start -d 'Start the VM in the background'
complete -c havm -n "not __fish_seen_subcommand_from $cmds" -a stop -d 'Shut down the VM gracefully'
complete -c havm -n "not __fish_seen_subcommand_from $cmds" -a restart -d 'Shut down and start the VM'
complete -c havm -n "not __fish_seen_subcommand_from $cmds" -a ip -d 'Show the VM IPv4 address'
complete -c havm -n "not __fish_seen_subcommand_from $cmds" -a open -d 'Open the web UI'
complete -c havm -n "not __fish_seen_subcommand_from $cmds" -a snapshots -d 'List snapshots'
complete -c havm -n "not __fish_seen_subcommand_from $cmds" -a snapshot -d 'Create a snapshot'
complete -c havm -n "not __fish_seen_subcommand_from $cmds" -a restore -d 'Restore a snapshot'
complete -c havm -n "not __fish_seen_subcommand_from $cmds" -a delete-snapshot -d 'Delete a snapshot'
complete -c havm -n "__fish_seen_subcommand_from stop" -l force -d 'Power off immediately'
