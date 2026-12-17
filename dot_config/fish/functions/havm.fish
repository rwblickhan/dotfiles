function havm --description 'Manage the Home Assistant UTM virtual machine'
    set -l vm "Home Assistant"
    set -l url http://homeassistant.local

    switch "$argv[1]"
        case status ''
            echo "vm:  "(utmctl status $vm)
            set -l code (curl -s -m 3 -o /dev/null -w '%{http_code}' $url)
            if test "$code" = 000
                echo "web: "(set_color red)"unreachable"(set_color normal)
            else
                echo "web: "(set_color green)"$url ($code)"(set_color normal)
            end
        case create
            if utmctl status $vm >/dev/null 2>&1
                echo "havm: '$vm' already exists"
                return 0
            end
            set -l release (curl -fsSL 'https://api.github.com/repos/home-assistant/operating-system/releases?per_page=20' | jq -c '[.[] | select(.prerelease | not) | {tag: .tag_name, asset: (.assets[] | select(.name | test("^haos_generic-aarch64-.*\\.qcow2\\.xz$")))}][0]')
            or return 1
            set -l tag (echo $release | jq -r .tag)
            set -l url (echo $release | jq -r .asset.browser_download_url)
            set -l digest (echo $release | jq -r .asset.digest | string replace sha256: '')
            set -l tmp (mktemp -d)
            echo "havm: downloading Home Assistant OS $tag"
            curl -fL --progress-bar -o $tmp/haos.qcow2.xz $url; or return 1
            if test (shasum -a 256 $tmp/haos.qcow2.xz | string split -f1 ' ') != $digest
                echo "havm: checksum mismatch" >&2
                rm -rf $tmp
                return 1
            end
            xz -d $tmp/haos.qcow2.xz; or return 1
            set -l iface (route -n get default | string match -r 'interface: (\S+)')[2]
            osascript -e "tell application \"UTM\"
                set vm to make new virtual machine with properties {backend:qemu, configuration:{name:\"$vm\", architecture:\"aarch64\", memory:2048, cpu cores:2, hypervisor:true, uefi:true, drives:{{source:POSIX file \"$tmp/haos.qcow2\"}}, network interfaces:{{mode:bridged, host interface:\"$iface\"}}}}
                set cfg to configuration of vm
                set d to (item 1 of drives of cfg) & {guest size:32768}
                set drives of cfg to {d}
                update configuration of vm with cfg
            end tell" >/dev/null
            or begin
                rm -rf $tmp
                return 1
            end
            rm -rf $tmp
            utmctl start --hide $vm
            echo "havm: created '$vm'; open $url once it has booted"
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
            echo "usage: havm [status|create|start|stop [--force]|restart|ip|open|snapshots|snapshot [name]|restore <name>|delete-snapshot <name>]" >&2
            return 1
    end
end
