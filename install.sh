#!/bin/bash
set -euo pipefail

# Install chezmoi and apply dotfiles (including mise) without scripts, since they need fish
sh -c "$(curl -fsLS https://get.chezmoi.io)" -- -b "$HOME/.local/bin"
"$HOME/.local/bin/chezmoi" init --apply --exclude scripts https://github.com/rwblickhan/chezmoi.git

# Bootstrap tools from ~/.config/mise
"$HOME/.local/bin/mise" bootstrap --yes

# Run the chezmoi scripts now that fish is available
"$HOME/.local/bin/mise" exec "github:fish-shell/fish-shell@latest" -- \
  "$HOME/.local/bin/chezmoi" apply

if ! grep -q 'exec fish' "$HOME/.bashrc"; then
  printf '\nif [[ -z "${BASH_EXECUTION_STRING-}" && -t 0 && -t 1 ]]; then exec fish; fi\n' >> "$HOME/.bashrc"
fi
