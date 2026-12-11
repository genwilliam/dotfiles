# Completion behavior and keybinding
# zstyle ':completion:*' menu no
zstyle ':completion:*' menu select

# Keep Tab on standard completion (do not use fzf-tab behavior)
# bindkey '^I' expand-or-complete

# rules: ignore case, ignore separators (.-_)
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}' 'r:|[._-]=* r:|=*'

# 中文路径友好
zstyle ':completion:*' file-sort modification
if [[ -n "${LS_COLORS:-}" ]]; then
	zstyle ':completion:*' list-colors ${(s.:.)LS_COLORS}
fi

# OMZ initializes completions when present. The standalone path audits fpath.
if (( ! ${+_comps} )); then
  autoload -Uz compinit
  compinit -i -d "$ZSH_COMPDUMP"
fi
