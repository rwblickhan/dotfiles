#!/usr/bin/env fish

set claudeDir /workspaces/obsidian/.claude
if not test -d $claudeDir
    exit 0
end

set settings $claudeDir/settings.local.json
set overrides '{
  "model": "claude-fable-5-2[1m]",
  "statusLine": {
    "type": "command",
    "command": "bash ~/.claude/statusline-command.sh"
  }
}'

set existing '{}'
if test -f $settings
    set existing (cat $settings | string collect)
end

set merged (jq -n --argjson existing "$existing" --argjson overrides "$overrides" '$existing * $overrides' | string collect)
or exit 1
printf '%s\n' $merged >$settings
