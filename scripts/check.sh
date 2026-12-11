#!/bin/bash
set -eo pipefail
cd -P -- "${BASH_SOURCE[0]%/*}/.."

for file in bootstrap.sh install.sh reset.sh macos scripts/*.sh config/aria2/*.sh tests/*.sh; do
  /bin/bash -n "$file"
done
for file in zsh/z{shenv,profile,login,logout,shrc} zsh/zshrc.d/*.zsh p10k/{zshrc,p10k.zsh} bin/local/adminrun; do
  /bin/zsh -n "$file"
done
for file in Brewfile Brewfile.optional; do
  /usr/bin/ruby -c "$file"
done
/usr/bin/git config --file git/gitconfig --list >/dev/null

awk -F'|' '
  /^#/ || /^[[:space:]]*$/ { next }
  NF != 5 || $1 == "" || $2 !~ /^[A-Za-z0-9.]+$/ ||
    $3 !~ /^[A-Za-z0-9_.-]+$/ || ($2 SUBSEP $3) in seen ||
    ($4 != "bool" && $4 != "int" && $4 != "string") ||
    ($4 == "bool" && $5 !~ /^(true|false)$/) ||
    ($4 == "int" && $5 !~ /^-?[0-9]+$/) {
      print "invalid or duplicate macOS setting at line " NR > "/dev/stderr"
      failed = 1
  }
  { seen[$2, $3] = 1 }
  END { exit failed }
' scripts/macos-settings.tsv

if command -v shellcheck >/dev/null 2>&1; then
  shellcheck -a -x --severity=warning bootstrap.sh install.sh reset.sh macos scripts/check.sh config/aria2/*.sh tests/*.sh
else
  printf '[dotfiles] ShellCheck unavailable. Syntax and manifest checks completed.\n' >&2
fi

./tests/test-install.sh
