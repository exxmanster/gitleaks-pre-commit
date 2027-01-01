#!/bin/sh
# Installs the gitleaks pre-commit hook into the current git repository:
#
#   curl -fsSL https://raw.githubusercontent.com/exxmanster/gitleaks-pre-commit/main/install.sh | sh
#
# GITLEAKS_HOOK_SOURCE overrides where the hook is downloaded from
# (any URL curl understands, including file://).

set -eu

SOURCE=${GITLEAKS_HOOK_SOURCE:-https://raw.githubusercontent.com/exxmanster/gitleaks-pre-commit/main/pre-commit}

say() { printf 'gitleaks-pre-commit: %s\n' "$*"; }

if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  say "run this command inside a git repository"
  exit 1
fi
cd "$(git rev-parse --show-toplevel)"

hooks=$(git config --get core.hooksPath 2>/dev/null || true)
[ -n "$hooks" ] || hooks="$(git rev-parse --git-common-dir)/hooks"
mkdir -p "$hooks"
target="$hooks/pre-commit"
tmp="$target.tmp.$$"

if command -v curl >/dev/null 2>&1; then
  curl -fsSL --retry 2 "$SOURCE" -o "$tmp"
else
  wget -q "$SOURCE" -O "$tmp"
fi
if ! head -n 1 "$tmp" | grep -q '^#!'; then
  rm -f "$tmp"
  say "download failed: $SOURCE"
  exit 1
fi

if [ -f "$target" ] && ! grep -q 'gitleaks-pre-commit' "$target"; then
  mv "$target" "$target.bak"
  say "existing hook saved as $target.bak"
fi
mv "$tmp" "$target"
chmod +x "$target"
git config gitleaks.enable true
say "hook installed: $target"

if "$target" --install-gitleaks >/dev/null; then
  say "gitleaks is ready"
else
  say "gitleaks will be installed on the first commit"
fi
say "turn off: git config gitleaks.enable false, turn on: git config gitleaks.enable true"
