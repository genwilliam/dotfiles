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
  add git git/gitconfig.local .gitconfig.local
  add editorconfig editorconfig .editorconfig
  add tmux tmux .config/tmux
  add thefuck config/thefuck .config/thefuck
  add aria2 config/aria2 .config/aria2
  add nvim nvim .config/nvim
  add adminrun bin/local/adminrun .local/bin/adminrun
  if [[ "$action" == backup || "$action" == reset || "$action" == restore ]]; then
    add shell '' .zshrc.local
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

filter_link_targets() {
  (( ${#requested_targets[@]} )) || return 0
  local requested index found
  local -a filtered_modules=() filtered_sources=() filtered_targets=()
  for requested in "${requested_targets[@]}"; do
    found=0
    for index in "${!targets[@]}"; do
      if [[ "${targets[index]}" == "$requested" ]]; then
        found=1
        break
      fi
    done
    (( found )) || fail "target is outside the selected modules: $requested"
  done
  for index in "${!targets[@]}"; do
    for requested in "${requested_targets[@]}"; do
      [[ "${targets[index]}" == "$requested" ]] || continue
      filtered_modules+=("${target_modules[index]}")
      filtered_targets+=("${targets[index]}")
      filtered_sources+=("${sources[index]}")
      break
    done
  done
  target_modules=("${filtered_modules[@]}")
  sources=("${filtered_sources[@]}")
  targets=("${filtered_targets[@]}")
}

present() { [[ -e "$1" || -L "$1" ]]; }

# Check ancestors before reading or changing a managed path. A symlink at
# the target itself is handled by the operation's conflict policy.
parents_safe() {
  local directory="${1%/*}"
  while [[ "$directory" != "$home" ]]; do
    [[ "$directory" == "$home/"* ]] || fail "outside HOME: $1"
    if present "$directory" && [[ -L "$directory" || ! -d "$directory" ]]; then
      fail "unsafe parent: $directory"
    fi
    directory="${directory%/*}"
  done
}

link_matches() {
  local actual
  [[ -n "$2" && -L "$1" ]] || return 1
  actual=$(readlink "$1") || return 1
  [[ "${actual%/}" == "$repo/$2" ]]
}

managed_link() {
  link_matches "$1" "$2" && return 0
  [[ "$1" == "$home/.zshrc" ]] || return 1
  link_matches "$1" zsh/zshrc || link_matches "$1" p10k/zshrc
}

plan_links() {
  local index rel dest source remote git_dir
  for index in "${!targets[@]}"; do
    rel=${targets[index]}
    dest="$home/$rel"
    source="${sources[index]}"
    remote=$(app_config_remote "$rel")
    parents_safe "$dest"
    case "$action" in
      install|check)
        if [[ "$source" == git/gitconfig.local ]] && ! present "$repo/$source"; then
          continue
        fi
        if [[ -n "$remote" ]]; then
          if app_config_ready "$rel" "$dest" "$remote"; then
            if (( updating )); then
              git_dir=$(app_config_git_dir "$rel" "$dest")
              app_updates+=("${git_dir%/.git}")
            fi
            continue
          fi
        else
          [[ -e "$repo/$source" ]] || fail "missing source: $source"
          if link_matches "$dest" "$source"; then continue; fi
        fi
        if [[ "$action" == check ]]; then
          log "missing or different configuration: $dest"
          problems=1
          continue
        fi
        if present "$dest" && ! managed_link "$dest" "$source" && (( ! replace )); then
          log "conflict: $dest (review before using --replace)"
          problems=1
        fi
        # Moving the checkout into its own backup would invalidate every link.
        [[ "$repo/" != "$dest/"* ]] || fail "target contains this checkout: $dest"
        changes+=("$index")
        ;;
      reset)
        if present "$dest"; then
          [[ "$repo/" != "$dest/"* ]] || fail "target contains this checkout: $dest"
          changes+=("$index")
        fi
        ;;
      backup)
        present "$dest" && changes+=("$index")
        ;;
      uninstall)
        if managed_link "$dest" "$source" ||
            { [[ -n "$remote" ]] && owned_app_config "$rel" "$dest" "$remote"; }; then
          changes+=("$index")
        fi
        ;;
    esac
  done

  if [[ " ${targets[*]} " == *" .config/tmux "* ]] &&
      [[ "$action" == install || "$action" == check ]]; then
    if present "$home/.tmux.conf"; then
      log "legacy ~/.tmux.conf takes precedence over XDG tmux configuration"
      if [[ "$action" == install ]] &&
          { link_matches "$home/.tmux.conf" tmux/tmux.conf || (( replace )); }; then
        changes+=("${#targets[@]}")
        targets+=(.tmux.conf)
        sources+=(tmux/tmux.conf)
      else
        log "conflict: $home/.tmux.conf (review before using --replace)"
        problems=1
      fi
    fi
  fi
  return 0
}

apply_links() {
  local index rel dest source remote record
  for index in "${changes[@]}"; do
    rel="${targets[index]}"
    dest="$home/$rel"
    source="${sources[index]}"
    remote=$(app_config_remote "$rel")
    parents_safe "$dest"
    if [[ "$action" == install && -n "$remote" ]]; then
      log "clone $remote -> $dest"
    else
      log "$action $dest"
    fi
    (( ! dry )) || continue
    if [[ "$action" == uninstall ]]; then
      if managed_link "$dest" "$source"; then
        unlink "$dest"
        continue
      fi
      owned_app_config "$rel" "$dest" "$remote" || continue
    fi

    ensure_snapshot
    record="$snapshot/files/$rel"
    mkdir -p "$record"
    # Metadata is written before any move. A record with neither an original
    # nor an absent marker is safe to skip after an interrupted operation.
    printf '%s\n' "$source" > "$record/source"
    if [[ "$action" == install ]]; then
      : > "$record/install"
      if [[ -n "$remote" ]]; then
        stage_app_config "$rel" "$dest" "$remote"
        : > "$record/checkout"
      fi
    fi
    if [[ "$action" == backup ]]; then
      cp -pPR "$dest" "$record/staged"
      mv "$record/staged" "$record/original"
      continue
    fi

    if [[ "$action" == reset ]] && ! present "$dest"; then continue; fi
    if present "$dest"; then
      if [[ "$action" == install ]] && ! managed_link "$dest" "$source" && (( ! replace )); then
        fail "target changed during install: $dest"
      fi
      same_device "${dest%/*}" "$record"
      mv -hn "$dest" "$record/original"
      present "$record/original" || fail "could not back up: $dest"
    else
      : > "$record/absent"
    fi

    [[ "$action" == install && "$rel" != .tmux.conf ]] || continue
    mkdir -p "${dest%/*}"
    present "$dest" && fail "target appeared during install: $dest"
    if [[ -n "$remote" ]]; then
      mv -hn "$clone_stage" "$dest"
      [[ ! -d "$clone_stage" ]] || fail "could not publish checkout: $dest"
      clone_stage=
      continue
    fi
    ln -sh "$repo/$source" "$dest"
    link_matches "$dest" "$source" || fail "link could not be verified: $dest"
  done
  return 0
}

same_device() {
  local source_device dest_device
  source_device=$(stat -f %d "$1") || fail "cannot inspect filesystem: $1"
  dest_device=$(stat -f %d "$2") || fail "cannot inspect filesystem: $2"
  [[ "$source_device" == "$dest_device" ]] ||
    fail "snapshot moves require the same filesystem: $1"
}

owned_app_config() {
  local rel=$1 dest=$2 remote=$3 marker id
  [[ -n "$remote" ]] && app_config_ready "$rel" "$dest" "$remote" || return 1
  marker="$(app_config_git_dir "$rel" "$dest")/dotfiles-deployment"
  [[ -f "$marker" ]] || return 1
  IFS= read -r id < "$marker" || return 1
  if [[ $# == 4 ]]; then
    [[ "$id" == "$4" ]]
  else
    [[ "$id" =~ ^snapshot\.[a-zA-Z0-9]+$ ]]
  fi
}

restorable_config() {
  local record=$3 rel remote
  rel=${1#"$home/"}
  remote=$(app_config_remote "$rel")
  if [[ -f "$record/checkout" ]]; then
    owned_app_config "$rel" "$1" "$remote" "${snapshot##*/}"
  elif [[ -f "$record/install" ]]; then
    [[ "$1" != "$home/.tmux.conf" ]] && link_matches "$1" "$2"
  elif [[ -n "$remote" ]] && app_config_ready "$rel" "$record/original" "$remote"; then
    # A file backup can replace another valid checkout of the same app.
    app_config_ready "$rel" "$1" "$remote"
  else
    managed_link "$1" "$2"
  fi
}

restore_links() {
  local record rel dest source index
  local -a records=()
  for index in "${!targets[@]}"; do
    rel="${targets[index]}"
    record="$snapshot/files/$rel"
    [[ -f "$record/source" ]] || continue
    present "$record/original" || [[ -f "$record/absent" ]] || continue
    [[ ! -f "$record/restored" ]] || continue
    dest="$home/$rel"
    parents_safe "$dest"
    IFS= read -r source < "$record/source"
    if present "$dest" && ! restorable_config "$dest" "$source" "$record"; then
      fail "restore conflict: $dest"
    fi
    records+=("$rel")
  done
  for rel in "${records[@]}"; do
    dest="$home/$rel"
    record="$snapshot/files/$rel"
    IFS= read -r source < "$record/source"
    log "restore $dest"
    (( ! dry )) || continue
    parents_safe "$dest"
    if present "$record/original"; then
      mkdir -p "${dest%/*}"
      same_device "$record" "${dest%/*}"
    fi
    if restorable_config "$dest" "$source" "$record"; then
      if [[ -d "$dest" && ! -L "$dest" ]]; then
        same_device "${dest%/*}" "$record"
        present "$record/displaced" && fail "restore already saved a checkout: $dest"
        mv -hn "$dest" "$record/displaced"
      else
        unlink "$dest"
      fi
    fi
    present "$dest" && fail "restore conflict: $dest"
    if present "$record/original"; then
      mv -hn "$record/original" "$dest"
      present "$record/original" && fail "could not restore $dest"
    fi
    : > "$record/restored"
  done
  return 0
}
