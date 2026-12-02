#!/bin/bash
set -euo pipefail

# Install mise first so fish exists for the chezmoi scripts that need it
curl -fsSL https://mise.run | MISE_INSTALL_PATH="$HOME/.local/bin/mise" sh

# Install chezmoi and apply dotfiles
sh -c "$(curl -fsLS https://get.chezmoi.io)" -- -b "$HOME/.local/bin"
"$HOME/.local/bin/mise" exec "github:fish-shell/fish-shell@latest" -- \
  "$HOME/.local/bin/chezmoi" init --apply https://github.com/rwblickhan/chezmoi.git

# Bootstrap tools from ~/.config/mise
"$HOME/.local/bin/mise" bootstrap --yes

if ! grep -q 'exec fish' "$HOME/.bashrc"; then
  printf '\nif [[ -z "${BASH_EXECUTION_STRING-}" && -t 0 && -t 1 ]]; then exec fish; fi\n' >> "$HOME/.bashrc"
fi
