function havm --description 'Manage the Home Assistant UTM virtual machine'
    set -l vm "Home Assistant"
    set -l url http://homeassistant.local:8123

    switch "$argv[1]"
        case status ''
            echo "vm:  "(utmctl status $vm)
            set -l code (curl -s -m 3 -o /dev/null -w '%{http_code}' $url)
            if test "$code" = 000
                echo "web: "(set_color red)"unreachable"(set_color normal)
            else
                echo "web: "(set_color green)"$url ($code)"(set_color normal)
            end
        case start
            utmctl start --hide $vm
        case stop
            if contains -- --force $argv
                utmctl stop --force $vm
                return
            end
            utmctl stop --request $vm
            for i in (seq 60)
                test (utmctl status $vm) = stopped; and return 0
                sleep 2
            end
            echo "havm: guest did not shut down in 2 minutes; use 'havm stop --force'" >&2
            return 1
        case restart
            havm stop; and havm start
        case ip
            utmctl ip-address $vm | string match -r '^\d+\.\d+\.\d+\.\d+$'
        case open
            open $url
        case snapshots
            utmctl snapshot list $vm
        case snapshot
            set -l name $argv[2]
            test -n "$name"; or set name (date +%Y-%m-%d-%H%M)
            utmctl snapshot create $vm --name $name
        case restore
            if test -z "$argv[2]"
                echo "usage: havm restore <snapshot>" >&2
                return 1
            end
            utmctl snapshot restore $vm --snapshot $argv[2]
        case delete-snapshot
            if test -z "$argv[2]"
                echo "usage: havm delete-snapshot <snapshot>" >&2
                return 1
            end
            utmctl snapshot delete $vm --snapshot $argv[2]
        case '*'
            echo "usage: havm [status|start|stop [--force]|restart|ip|open|snapshots|snapshot [name]|restore <name>|delete-snapshot <name>]" >&2
            return 1
    end
end
