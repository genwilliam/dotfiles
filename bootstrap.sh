#!/bin/bash
set -eo pipefail
umask 077

usage() {
  cat <<'HELP'
Usage: ./bootstrap.sh [install|update|check|backup|restore ID|uninstall|reset] [options]
  --modules LIST    Comma-separated shell,git,apps,brew,optional,plugins,macos
                    App modules: nvim,tmux,editorconfig,aria2,thefuck,adminrun
                    Default: shell,git,apps. Use all to select every module.
  --prompt NAME     auto (default), starship or p10k
  --replace         Install/update: move conflicts to a recoverable snapshot
  --preferences FILE  Install or check a validated subset of macOS preferences
  --target PATH     Restrict configuration targets to this home-relative path (repeatable)
  --dry-run         Preview operations without writing
  --apply           Reset only: move existing configs and reset listed preferences
  -h, --help        Show usage

update reconciles config, installs missing tools, and fast-forwards selected
app and plugin checkouts. Upgrade existing Homebrew packages separately.
backup covers selected config paths and macOS keys, when selected.
restore uses the snapshot ID printed by install, update, backup or reset.
Use ./install.sh in a terminal for the installer, or --non-interactive to bypass it.
reset previews shell, git, apps and macos by default. With --apply, it saves
existing settings in a snapshot and clears those locations for a fresh install.
HELP
}

log() { printf '[dotfiles] %s\n' "$*" >&2; }
fail() { log "error: $*"; exit 1; }

repo=$(cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
action=install
id=
case "${1:-}" in
  install|update|check|backup|uninstall|reset) action=$1; shift ;;
  restore)
    action=$1
    id=${2:-}
    [[ "$id" =~ ^snapshot\.[a-zA-Z0-9]+$ ]] || fail "restore requires a snapshot ID"
    shift 2
    ;;
esac

modules=shell,git,apps
case "$action" in
  restore) modules=all ;;
  reset) modules=shell,git,apps,macos ;;
esac
prompt=auto
dry=0
replace=0
apply_reset=0
requested_targets=()
preferences_file=
while (( $# )); do
  case "$1" in
    --modules|--prompt)
      (( $# >= 2 )) || fail "$1 requires a value"
      case "$1" in
        --modules) modules=$2 ;;
        --prompt) prompt=$2 ;;
      esac
      shift 2
      ;;
    --preferences)
      (( $# >= 2 )) && [[ -n "$2" ]] || fail "--preferences requires a file path"
      preferences_file=$2
      shift 2
      ;;
    --target)
      (( $# >= 2 )) && [[ -n "$2" ]] || fail "--target requires a home-relative path"
      requested_targets+=("$2")
      shift 2
      ;;
    --dry-run) dry=1; shift ;;
    --replace) replace=1; shift ;;
    --apply) apply_reset=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) fail "unknown argument: $1" ;;
  esac
done

updating=0
if [[ "$action" == update ]]; then
  updating=1
  action=install
fi
(( ! ${#requested_targets[@]} )) || [[ "$action" == install ]] || fail "--target requires install or update"
(( ! replace )) || [[ "$action" == install ]] || fail "--replace requires install or update"
(( ! apply_reset )) || [[ "$action" == reset ]] || fail "--apply requires reset"
if [[ "$action" == reset ]]; then
  (( apply_reset )) || dry=1
  [[ "$modules" != all ]] || modules=shell,git,apps,macos
fi
[[ "$modules" != all ]] || modules=shell,git,apps,brew,optional,plugins,macos
[[ -n "$modules" && "$modules" != ,* && "$modules" != *, && "$modules" != *,,* ]] ||
  fail "invalid module list"
IFS=, read -r -a selected <<< "$modules"
for module in "${selected[@]}"; do
  case "$module" in
    shell|git|apps|macos|nvim|tmux|editorconfig|aria2|thefuck|adminrun) ;;
    brew|optional|plugins)
      [[ "$action" != reset ]] || fail "reset supports shell, git, macos and app configuration modules"
      ;;
    *) fail "unknown module: $module" ;;
  esac
done
if [[ ",$modules," == *,apps,* ]]; then
  modules="$modules,nvim,tmux,editorconfig,aria2,thefuck,adminrun"
fi

if [[ -n "$preferences_file" && ( ",$modules," != *,macos,* || ( "$action" != install && "$action" != check ) ) ]]; then
  fail "--preferences requires install, update, or check with the macos module"
fi

[[ "$(uname -s)" == Darwin ]] || fail "macOS is required"
[[ ${HOME:-} == /* && -d "$HOME" ]] || fail "HOME must be an existing absolute directory"
home=$(cd -P -- "$HOME" && pwd)
[[ "$home" != / ]] || fail "HOME cannot be /"
export HOME="$home"
if [[ "$action" != check ]] && (( ! dry && EUID == 0 )); then
  fail "run as your own user"
fi
if [[ -n "${ZDOTDIR:-}" && "$ZDOTDIR" != "$HOME" && ",$modules," == *,shell,* ]]; then
  fail "ZDOTDIR overrides HOME; unset it before managing the shell module"
fi

# shellcheck source=scripts/installer-common.sh
source "$repo/scripts/installer-common.sh"
# shellcheck source=scripts/links.sh
source "$repo/scripts/links.sh"
# shellcheck source=scripts/software.sh
source "$repo/scripts/software.sh"
# shellcheck source=scripts/preferences.sh
source "$repo/scripts/preferences.sh"

case "$prompt" in
  auto|starship|p10k) ;;
  *) fail "invalid prompt: $prompt" ;;
esac

state="$home/.local/state/dotfiles"
snapshot=
locked=0
clone_stage=
problems=0
sources=() targets=() target_modules=() changes=() app_updates=()

ensure_snapshot() {
  [[ -z "$snapshot" ]] || return 0
  snapshot=$(mktemp -d "$state/snapshot.XXXXXXXX")
  log "snapshot ID: ${snapshot##*/}"
}

unlock() {
  if [[ -n "$clone_stage" && -d "$clone_stage" ]]; then
    rm -rf -- "$clone_stage"
  fi
  if (( locked )); then
    rmdir "$state/lock"
  fi
}

lock_state() {
  (( ! dry )) && [[ "$action" != check ]] || return 0
  parents_safe "$state/lock"
  mkdir -p "$state"
  mkdir "$state/lock" || fail "another operation holds $state/lock"
  locked=1
  trap unlock EXIT
  trap 'exit 129' HUP
  trap 'exit 130' INT
  trap 'exit 143' TERM
}

if [[ "$action" == check ]]; then
  log "macOS $(sw_vers -productVersion), $(uname -m), shell ${SHELL:-unknown}"
  if [[ ",$modules," == *,shell,* ]]; then
    for file in "$repo"/zsh/z{shenv,profile,login,logout,shrc} "$repo"/zsh/zshrc.d/*.zsh "$repo"/p10k/{zshrc,p10k.zsh}; do
      /bin/zsh -n "$file"
    done
  fi
fi

# Plan against the state seen by the lock holder.
lock_state
if [[ "$prompt" == auto ]]; then
  prompt=starship
  if link_matches "$home/.zshrc" p10k/zshrc; then prompt=p10k; fi
fi
prompt_source=zsh/zshrc
[[ "$prompt" != p10k ]] || prompt_source=p10k/zshrc

map_links
filter_link_targets
if [[ "$action" == restore ]]; then
  snapshot="$state/$id"
  parents_safe "$snapshot"
  [[ -d "$snapshot" && ! -L "$snapshot" ]] || fail "snapshot not found: $id"
  plan_preferences
  restore_links
  apply_preferences
  (( ! unrestored_preferences )) || fail "snapshot retained with unrestored preferences"
  exit 0
fi

case "$action" in
  install|backup|uninstall|check|reset)
    plan_software
    if [[ -n "$brew_bin" ]]; then export PATH="${brew_bin%/*}:$PATH"; fi
    if [[ "$action" == check || ( "$action" == install && ",$modules," != *,brew,* ) ]]; then
      check_app_tools
    fi
    plan_links
    plan_preferences
    (( ! problems )) || fail "preflight found conflicts or missing requirements"
    apply_software
    if [[ "$action" == install && ",$modules," == *,brew,* ]]; then
      check_app_tools
    fi
    apply_links
    for app_path in "${app_updates[@]}"; do
      update_checkout "$app_path"
    done
    apply_preferences
    ;;
esac
