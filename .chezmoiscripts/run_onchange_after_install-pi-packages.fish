#!/usr/bin/env fish

if not command -q pi
    exit 0
end

set packages https://github.com/earendil-works/pi-claude-code

set installed (pi list 2>/dev/null | string collect)
for package in $packages
    if not string match -q "*$package*" -- $installed
        pi install $package
    end
end
