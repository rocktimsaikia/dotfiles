#!/usr/bin/env bash
# Symlink all dotfiles into place. Idempotent and non-destructive:
# existing symlinks are replaced, real files/dirs are left alone with a warning.
set -euo pipefail

DOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

link() {
  local src="$1" dst="$2"
  if [ -L "$dst" ]; then
    ln -sfn "$src" "$dst"; echo "linked  $dst"
  elif [ -e "$dst" ]; then
    echo "SKIP    $dst (exists, not a symlink — back up and remove first)"
  else
    mkdir -p "$(dirname "$dst")"; ln -s "$src" "$dst"; echo "linked  $dst"
  fi
}

# Submodules (antidote plugin manager, tmux TPM)
git -C "$DOT" submodule update --init --recursive >/dev/null 2>&1 || true

# Home-level dotfiles
link "$DOT/.aliases" "$HOME/.aliases"
link "$DOT/.vimrc"   "$HOME/.vimrc"
link "$DOT/zshenv"   "$HOME/.zshenv"
link "$DOT/bin"      "$HOME/bin"

# XDG config directories (autostart handled below, per-file)
for d in "$DOT"/.config/*/; do
  [ "$(basename "$d")" = "autostart" ] && continue
  link "${d%/}" "$HOME/.config/$(basename "$d")"
done

# Autostart entries, linked file by file rather than as a directory: apps like
# Slack and Chrome write their own .desktop files into ~/.config/autostart when
# you toggle "launch on login", and a whole-dir symlink would drop those into
# this repo. Only the entries tracked here get linked; the rest stay local.
for f in "$DOT"/.config/autostart/*.desktop; do
  [ -e "$f" ] || continue   # unmatched glob
  link "$f" "$HOME/.config/autostart/$(basename "$f")"
done

# Vicinae shortcuts. Vicinae updates usage stats in this file on every open, so a
# git clean filter (see .gitattributes) resets them to keep them out of diffs.
git -C "$DOT" config filter.vicinae-shortcuts.clean "jq 'map(.openCount = 0 | del(.lastUsedAt))'"
link "$DOT/.local/share/vicinae/shortcuts" "$HOME/.local/share/vicinae/shortcuts"
# Script commands, run from Vicinae's root search
link "$DOT/bin/review-pr" "$HOME/.local/share/vicinae/scripts/review-pr"

# AI agent config (Claude Code, ~/AGENTS.md) lives in dotfiles-private,
# linked by its setup-configs.sh.

# Fonts (platform-specific)
case "$(uname)" in
  Darwin)
    mkdir -p "$HOME/Library/Fonts"
    cp "$DOT"/.local/share/fonts/* "$HOME/Library/Fonts/" 2>/dev/null || true
    echo "copied  fonts -> ~/Library/Fonts"
    ;;
  Linux)
    link "$DOT/.local/share/fonts" "$HOME/.local/share/fonts"
    command -v fc-cache >/dev/null 2>&1 && fc-cache -f >/dev/null 2>&1 || true
    ;;
esac

# Crontab (not a plain file — spool is root-owned, so load via crontab(1) instead of symlinking)
crontab "$DOT/cron/crontab" && echo "loaded  crontab -> $DOT/cron/crontab"

echo "Done. Run 'exec zsh' to reload the shell."
