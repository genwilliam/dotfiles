# Shared mapping for deployment and recovery.
map_links() {
  add shell zsh/zshenv .zshenv
  add shell zsh/zprofile .zprofile
  add shell zsh/zlogin .zlogin
  add shell zsh/zlogout .zlogout
  add shell zsh/zshrc.d .zshrc.d
  add shell "${prompt_source}" .zshrc
  add shell config/starship.toml .config/starship.toml
  add shell p10k/p10k.zsh .p10k.zsh
  add git git/gitconfig .gitconfig
  add git git/gitignore_global .gitignore_global
  if [[ ! -f "$repo/local/gitconfig.local" && -f "$repo/git/gitconfig.local" ]]; then
    add git git/gitconfig.local .gitconfig.local
  else
    add git local/gitconfig.local .gitconfig.local
  fi
  add shell local/zshrc.local .zshrc.local
  add editorconfig editorconfig .editorconfig
  add tmux tmux .config/tmux
  add thefuck config/thefuck .config/thefuck
  add aria2 config/aria2 .config/aria2
  add nvim nvim .config/nvim
  add adminrun bin/local/adminrun .local/bin/adminrun
  if [[ "$action" == backup || "$action" == reset || "$action" == restore ]]; then
    add git '' .config/git/config
    add git '' .config/git/ignore
    add tmux tmux/tmux.conf .tmux.conf
    add tmux '' .tmux.conf.local
  fi
  return 0
}

add() {
  [[ ",$modules," == *",$1,"* ]] || return 0
  target_modules+=("$1")
  sources+=("$2")
  targets+=("$3")
}

find_brew() {
  local candidate
  brew_bin=$(type -P brew || :)
  [[ -z "$brew_bin" ]] || return 0
  if [[ -n "${HOMEBREW_PREFIX:-}" && -x "$HOMEBREW_PREFIX/bin/brew" ]]; then
    brew_bin="$HOMEBREW_PREFIX/bin/brew"
    return 0
  fi
  # PATH takes precedence for nonstandard installations.
  case "$(uname -m)" in
    arm64) candidate=/opt/homebrew/bin/brew ;;
    x86_64) candidate=/usr/local/bin/brew ;;
    *) return 1 ;;
  esac
  [[ -x "$candidate" ]] || return 1
  brew_bin="$candidate"
}
