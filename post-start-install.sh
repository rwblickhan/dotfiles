#!/bin/bash
set -euxo pipefail

if [[ -z "${EFS_MOUNT_POINT:-}" ]]; then
  echo "EFS_MOUNT_POINT is not set"
  exit 1
fi

if [[ "$EFS_MOUNT_POINT" == "/home/vscode" ]]; then
  echo "EFS_MOUNT_POINT must not be /home/vscode — this hook symlinks segments from \$HOME into EFS_MOUNT_POINT"
  exit 1
fi

# All of these segments will be symlinked from the home directory to your EFS drive.
# You can safely customize this list.
for segment in .claude .claude.json .config/gh .config/pup .cursor .cursor-server; do
  # If you don't want to delete what's currently in the home directory, remove this.
  if [ -e "$HOME/$segment" ]; then
    rm -rf "${HOME:?}/$segment"
  fi
  # Ensure the EFS-side target exists so directory symlinks don't dangle.
  case "$segment" in
    *.json) : ;;
    *) mkdir -p "$EFS_MOUNT_POINT/$segment" ;;
  esac
  mkdir -p "$(dirname "$HOME/$segment")"
  # Don't fail if the symlink already exists.
  ln -s "$EFS_MOUNT_POINT/$segment" "$HOME/$segment" || true
done

# Codex misbehaves when multiple environments share the full ~/.codex
# directory over EFS (it holds per-instance mutable state, and concurrent
# writers have caused observed breakage), so only the auth credentials are
# shared. Codex caches login credentials in ~/.codex/auth.json:
# https://developers.openai.com/codex/auth
# ~/.codex itself stays local.
# A previous version of this hook symlinked all of ~/.codex onto EFS. Remove
# exactly that stale link so ~/.codex becomes a real local directory again;
# leave any other user-created symlink alone.
if [ -L "$HOME/.codex" ] && [ "$(readlink "$HOME/.codex")" = "$EFS_MOUNT_POINT/.codex" ]; then
  rm -f "$HOME/.codex"
fi
mkdir -p "$HOME/.codex" "$EFS_MOUNT_POINT/.codex"
if [ -f "$HOME/.codex/auth.json" ] && [ ! -L "$HOME/.codex/auth.json" ]; then
  # Codex writes auth.json in place (truncate+write), which preserves the
  # symlink. If something still replaced it with a regular local file, that
  # file's credentials are the freshest — move them onto EFS.
  mv "$HOME/.codex/auth.json" "$EFS_MOUNT_POINT/.codex/auth.json"
fi
rm -f "$HOME/.codex/auth.json"
ln -s "$EFS_MOUNT_POINT/.codex/auth.json" "$HOME/.codex/auth.json"

"$HOME/.local/bin/rex-setup.sh"
