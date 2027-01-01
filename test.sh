#!/bin/sh
# End-to-end test. Installs the hook into a throwaway repository through the
# same "curl | sh" command users run and checks that:
#   1. gitleaks is downloaded automatically when it is not in PATH;
#   2. a commit with a Telegram bot token is rejected;
#   3. a clean commit passes;
#   4. git config gitleaks.enable false turns the check off, true turns it on.
#
# SOURCE_BASE points to the files to install (default: this checkout).

set -eu

here=$(cd "$(dirname "$0")" && pwd)
if command -v cygpath >/dev/null 2>&1; then
  here_url="file:///$(cygpath -m "$here")"
else
  here_url="file://$here"
fi
base=${SOURCE_BASE:-$here_url}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export XDG_CACHE_HOME="$work/cache"

# Hide an already installed gitleaks, so the hook has to install its own.
if gl=$(command -v gitleaks 2>/dev/null); then
  gl_dir=$(dirname "$gl")
  PATH=$(printf '%s\n' "$PATH" | tr ':' '\n' | grep -vx "$gl_dir" | paste -sd ':' -)
  export PATH
fi

pass=0
fail=0
ok() { pass=$((pass + 1)); printf 'PASS  %s\n' "$*"; }
ko() { fail=$((fail + 1)); printf 'FAIL  %s\n' "$*"; }

git init -q "$work/repo"
cd "$work/repo"
git config user.name test
git config user.email test@example.com
git config commit.gpgsign false

echo "== install: curl -fsSL $base/install.sh | sh"
curl -fsSL "$base/install.sh" | GITLEAKS_HOOK_SOURCE="$base/pre-commit" sh

if [ -x "$(find "$XDG_CACHE_HOME/gitleaks-pre-commit" -name 'gitleaks*' -type f | head -n 1)" ]; then
  ok "gitleaks was installed automatically for $(uname -s)/$(uname -m)"
else
  ko "gitleaks was not installed"
fi

# A fake token in the Telegram bot token format (digits:A + 34 chars).
# It is assembled at run time, so the repository never contains one.
# tr reads a bounded chunk: where SIGPIPE is ignored (GitHub's macOS runners),
# "tr </dev/urandom | head" never ends.
tail=$(head -c 2000 /dev/urandom | LC_ALL=C tr -dc 'A-Za-z0-9' | cut -c 1-34)
if [ ${#tail} -ne 34 ]; then
  echo "could not make a test token" >&2
  exit 1
fi
token="$(date +%s)0:A$tail"

# expect_rejected <variable> <rule id>: commit <variable>=<token>, expect a rejection by <rule id>
expect_rejected() {
  printf '%s=%s\n' "$1" "$token" >bot.env
  git add bot.env
  if git commit -q -m "add $1" >"$work/out.txt" 2>&1; then
    ko "commit with $1=<Telegram bot token> was accepted"
  elif grep -q "RuleID: *$2\$" "$work/out.txt"; then
    ok "commit with $1=<Telegram bot token> was rejected (rule $2)"
  else
    ko "commit with $1 was rejected, but not by rule $2"
    cat "$work/out.txt"
  fi
  if grep -q "$token" "$work/out.txt"; then
    leaked=1
    ko "the token is printed in the hook output"
  fi
  git reset -q
}

leaked=0
expect_rejected TELEGRAM_BOT_TOKEN telegram-bot-api-token
expect_rejected TELE_TOKEN telegram-bot-token
[ "$leaked" -eq 1 ] || ok "the token never shows up in the hook output (--redact)"

echo 'package main' >main.go
git add main.go
if git commit -q -m "clean commit" 2>/dev/null; then
  ok "clean commit passed"
else
  ko "clean commit was rejected"
fi

git config gitleaks.enable false
git add bot.env
if git commit -q -m "token with the check off" 2>/dev/null; then
  ok "gitleaks.enable=false skips the check"
else
  ko "gitleaks.enable=false did not skip the check"
fi

git config gitleaks.enable true
printf 'TELEGRAM_BOT_TOKEN=%s\n' "$(date +%s)1:A$tail" >bot.env
git add bot.env
if git commit -q -m "token with the check on" 2>/dev/null; then
  ko "gitleaks.enable=true did not turn the check back on"
else
  ok "gitleaks.enable=true turns the check back on"
fi

echo "== $pass passed, $fail failed"
[ "$fail" -eq 0 ]
