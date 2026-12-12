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

add_plugin() {
  clone_urls+=("https://github.com/$1.git")
  clone_paths+=("$2")
  clone_entries+=("$3")
}

plan_software() {
  brew_bin=
  brew_files=() brew_groups=() clone_urls=() clone_paths=() clone_entries=()
  [[ "$action" == install || "$action" == check ]] || return 0
  if [[ ",$modules," == *,brew,* ]]; then
    brew_files+=(Brewfile)
    if [[ ",$modules," == *,optional,* ]]; then brew_groups+=(all); else brew_groups+=(core); fi
  elif [[ ",$modules," == *,optional,* ]]; then
    brew_files+=(Brewfile)
    brew_groups+=(optional)
  fi
  if [[ ",$modules," == *,optional,* && -f "$repo/Brewfile.local" ]]; then
    brew_files+=(Brewfile.local)
    brew_groups+=(all)
  fi
  local file
  for file in "${brew_files[@]}"; do
    [[ -r "$repo/$file" ]] || fail "unreadable Brewfile: $file"
  done
  if (( ${#brew_files[@]} )) && ! find_brew; then
    log "Homebrew missing. Install it from https://brew.sh/ before applying this module."
    if (( ! dry )) || [[ "$action" == check ]]; then problems=1; fi
  fi
  if [[ ",$modules," == *,plugins,* ]]; then
    type -P git >/dev/null || fail "Git is required for the plugins module"
    add_plugin ohmyzsh/ohmyzsh .oh-my-zsh oh-my-zsh.sh
    add_plugin zsh-users/zsh-autosuggestions \
      .oh-my-zsh/custom/plugins/zsh-autosuggestions zsh-autosuggestions.plugin.zsh
    add_plugin zdharma-continuum/fast-syntax-highlighting \
      .oh-my-zsh/custom/plugins/fast-syntax-highlighting fast-syntax-highlighting.plugin.zsh
    add_plugin MichaelAquilina/zsh-you-should-use \
      .oh-my-zsh/custom/plugins/you-should-use you-should-use.plugin.zsh
    if [[ "$prompt" == p10k ]]; then
      add_plugin romkatv/powerlevel10k \
        .oh-my-zsh/custom/themes/powerlevel10k powerlevel10k.zsh-theme
    fi
    local rel index
    for index in "${!clone_paths[@]}"; do
      rel=${clone_paths[index]}
      parents_safe "$home/$rel"
      if present "$home/$rel" && [[ ! -d "$home/$rel" || -L "$home/$rel" ]]; then
        fail "invalid plugin location: $home/$rel"
      fi
      if [[ -d "$home/$rel" && ! -r "$home/$rel/${clone_entries[index]}" ]]; then
        fail "plugin incomplete: $rel (move the directory aside before reinstalling)"
      fi
      if [[ "$action" == check && ! -d "$home/$rel" ]]; then
        log "missing plugin: $rel"
        problems=1
      fi
    done
  fi
  return 0
}

check_app_tools() {
  local tool target tools=(git) missing=()
  for target in "${targets[@]}"; do
    case "$target" in
      .config/nvim) tools+=(nvim) ;;
      .config/tmux) tools+=(tmux) ;;
    esac
  done
  (( ${#tools[@]} > 1 )) || return 0
  for tool in "${tools[@]}"; do
    if ! type -P "$tool" >/dev/null; then missing+=("$tool"); fi
  done
  (( ${#missing[@]} )) || return 0
  log "missing tools for selected app configurations: ${missing[*]}"
  log "make the listed commands available on PATH, or include the brew module"
  (( dry )) || fail "install the required tools before configuring the selected apps"
}

update_checkout() (
  local directory=$1 changes git_local_vars name
  log "update Git checkout $directory (fast-forward only)"
  [[ -d "$directory" && ! -L "$directory" && -e "$directory/.git" ]] ||
    fail "cannot update a directory without a Git checkout: $directory"

  # A Git hook can export repository-local variables that override git -C.
  # Clear them for this checkout only, while retaining the user's Git config.
  git_local_vars=$(GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git rev-parse --local-env-vars) ||
    fail "cannot identify Git-local environment variables"
  while IFS= read -r name; do
    if [[ -n "$name" ]]; then unset "$name"; fi
  done <<< "$git_local_vars"

  changes=$(GIT_OPTIONAL_LOCKS=0 git -C "$directory" status --porcelain) ||
    fail "cannot read Git status: $directory"
  [[ -z "$changes" ]] || fail "local changes in $directory; commit or stash them before updating"
  (( ! dry )) || return 0
  git -C "$directory" pull --ff-only --no-rebase
)

apply_software() {
  [[ "$action" == install || "$action" == check ]] || return 0
  local file index dest
  for index in "${!brew_files[@]}"; do
    file="${brew_files[index]}"
    if [[ "$action" == check ]]; then
      log "brew bundle check ($file: ${brew_groups[index]})"
      (( ! dry )) || continue
      HOMEBREW_NO_AUTO_UPDATE=1 DOTFILES_BUNDLE_GROUP="${brew_groups[index]}" "$brew_bin" bundle check --file="$repo/$file"
    else
      log "brew bundle --no-upgrade ($file: ${brew_groups[index]})"
      (( ! dry )) || continue
      HOMEBREW_NO_AUTO_UPDATE=1 DOTFILES_BUNDLE_GROUP="${brew_groups[index]}" "$brew_bin" bundle install --no-upgrade --file="$repo/$file"
    fi
  done
  [[ "$action" == install ]] || return 0
  for index in "${!clone_paths[@]}"; do
    dest="$home/${clone_paths[index]}"
    if [[ -d "$dest" ]]; then
      if (( updating )); then update_checkout "$dest"; fi
      continue
    fi
    log "clone ${clone_urls[index]} -> $dest"
    (( ! dry )) || continue
    parents_safe "$dest"
    mkdir -p "${dest%/*}"
    clone_stage=$(mktemp -d "${dest%/*}/.dotfiles-clone.XXXXXXXX")
    git clone --depth=1 -- "${clone_urls[index]}" "$clone_stage"
    [[ -r "$clone_stage/${clone_entries[index]}" ]] || fail "clone omitted its startup file: $dest"
    present "$dest" && fail "plugin destination appeared during clone: $dest"
    mv -hn "$clone_stage" "$dest"
    [[ ! -d "$clone_stage" ]] || fail "plugin destination appeared during clone: $dest"
    clone_stage=
  done
}

app_config_remote() {
  case "$1" in
    .config/nvim) printf '%s\n' https://github.com/NvChad/starter ;;
    .config/tmux) printf '%s\n' https://github.com/gpakosz/.tmux.git ;;
  esac
}

app_config_git_dir() {
  case "$1" in
    .config/nvim) printf '%s\n' "$2/.git" ;;
    .config/tmux) printf '%s\n' "$2/.tmux/.git" ;;
  esac
}

app_config_ready() {
  local rel=$1 dest=$2 remote=$3 git_dir actual
  [[ -d "$dest" && ! -L "$dest" ]] || return 1
  case "$rel" in
    .config/nvim) [[ -f "$dest/init.lua" ]] || return 1 ;;
    .config/tmux)
      [[ -d "$dest/.tmux" && ! -L "$dest/.tmux" &&
         -L "$dest/tmux.conf" && -f "$dest/tmux.conf.local" &&
         "$dest/tmux.conf" -ef "$dest/.tmux/.tmux.conf" ]] || return 1
      ;;
  esac
  git_dir=$(app_config_git_dir "$rel" "$dest")
  [[ -d "$git_dir" && ! -L "$git_dir" && -f "$git_dir/config" ]] || return 1
  # A restore can replace the user's global Git config before reaching apps.
  actual=$(GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 \
    git config --file "$git_dir/config" --no-includes --get remote.origin.url) || return 1
  [[ "${actual%.git}" == "${remote%.git}" ]]
}

stage_app_config() {
  local rel=$1 dest=$2 remote=$3 git_dir
  mkdir -p "${dest%/*}"
  clone_stage=$(mktemp -d "${dest%/*}/.dotfiles-clone.XXXXXXXX")
  case "$rel" in
    .config/nvim)
      git clone -- "$remote" "$clone_stage"
      ;;
    .config/tmux)
      git clone --single-branch -- "$remote" "$clone_stage/.tmux"
      ln -s .tmux/.tmux.conf "$clone_stage/tmux.conf"
      cp "$clone_stage/.tmux/.tmux.conf.local" "$clone_stage/tmux.conf.local"
      ;;
  esac
  app_config_ready "$rel" "$clone_stage" "$remote" || fail "invalid checkout from $remote"
  git_dir=$(app_config_git_dir "$rel" "$clone_stage")
  printf '%s\n' "${snapshot##*/}" > "$git_dir/dotfiles-deployment"
}
