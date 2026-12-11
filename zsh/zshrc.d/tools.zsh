# Tool initialization
# initialize only once to avoid repeated eval

# starship begin
# Only one prompt may be active. The p10k flavour sets ZSH_PROMPT_FLAVOR=p10k
# in p10k/zshrc, so starship stays out of the way there.
if [[ "${ZSH_PROMPT_FLAVOR:-starship}" == "starship" ]] && command -v starship >/dev/null 2>&1; then
  eval "$(starship init zsh)"
fi
# starship end

# thefuck begin (lazy, no .zshrc changes)
# I use uv install thefuck: `uv tool install --python 3.11 thefuck`
if command -v thefuck >/dev/null 2>&1; then
  fuck() {
      unfunction fuck
      eval "$(thefuck --alias fuck)"
      fuck "$@"
  }
fi
# thefuck end

# nvm begin
export NVM_DIR="${NVM_DIR:-$HOME/.nvm}"

# PATH and path are tied in zsh. -U keeps path entries unique while preserving
# the first occurrence, so the startup Node path remains first in PATH. This
# exposes a binary path only; it does not activate NVM or set NVM_BIN.
typeset -gT -U PATH path

if [[ -d "$NVM_DIR/versions/node" || -r "$NVM_DIR/alias/default" ]]; then
  typeset -a _nvm_node_dirs=()
  typeset _nvm_default="" _nvm_requested="" _nvm_dir="" _nvm_selected=""
  typeset -i _nvm_lts=0

  if [[ -r "$NVM_DIR/alias/default" ]]; then
    _nvm_requested="$(<"$NVM_DIR/alias/default")"
    _nvm_requested="${_nvm_requested//$'\r'/}"
    _nvm_default="$_nvm_requested"

    # NVM records its latest LTS name in a file literally named "*".
    if [[ "$_nvm_default" == 'lts/*' && -r "$NVM_DIR/alias/lts/*" ]]; then
      _nvm_default="$(<"$NVM_DIR/alias/lts/*")"
      _nvm_default="${_nvm_default//$'\r'/}"
    fi
    if [[ "$_nvm_default" =~ '^lts/[a-z]+$' && -r "$NVM_DIR/alias/$_nvm_default" ]]; then
      _nvm_lts=1
      _nvm_default="$(<"$NVM_DIR/alias/$_nvm_default")"
      _nvm_default="${_nvm_default//$'\r'/}"
    fi
  fi

  _nvm_default="${_nvm_default#v}"
  if [[ "$_nvm_default" == <->.<->.<-> ]]; then
    _nvm_node_dirs=("$NVM_DIR/versions/node/v$_nvm_default"(N/))
    # The LTS cache can point at a patch that has yet to be installed.
    if (( _nvm_lts )) && [[ ! -x "$NVM_DIR/versions/node/v$_nvm_default/bin/node" ]]; then
      _nvm_node_dirs=("$NVM_DIR/versions/node/v${_nvm_default%%.*}."*(Nn/))
    fi
  elif [[ "$_nvm_default" == <-> || "$_nvm_default" == <->.<-> ]]; then
    _nvm_node_dirs=("$NVM_DIR/versions/node/v${_nvm_default}."*(Nn/))
  elif [[ -z "$_nvm_requested" || "$_nvm_requested" == node || "$_nvm_requested" == stable ]]; then
    _nvm_node_dirs=("$NVM_DIR/versions/node/"v*(Nn/))
  fi

  for _nvm_dir in "${(@Oa)_nvm_node_dirs}"; do
    if [[ -x "$_nvm_dir/bin/node" ]]; then
      _nvm_selected="$_nvm_dir/bin"
      path=("$_nvm_selected" $path)
      break
    fi
  done

  if [[ -z "$_nvm_selected" && -n "$_nvm_requested" ]]; then
    print -ru2 -- "nvm: no installed Node version matches default '$_nvm_requested'; run nvm install or nvm use with the desired version"
  fi

  unset _nvm_default _nvm_requested _nvm_dir _nvm_selected _nvm_lts _nvm_node_dirs
fi

# Load the full NVM implementation only when version management is requested.
# The wrapper remains defined if the script is missing or fails to load.
nvm() {
  local nvm_script=""

  if [[ -s "$NVM_DIR/nvm.sh" ]]; then
    nvm_script="$NVM_DIR/nvm.sh"
  elif [[ -n ${HOMEBREW_PREFIX:-} && -s "$HOMEBREW_PREFIX/opt/nvm/nvm.sh" ]]; then
    nvm_script="$HOMEBREW_PREFIX/opt/nvm/nvm.sh"
  else
    print -u2 "nvm: nvm.sh not found; checked NVM_DIR=$NVM_DIR and Homebrew paths"
    return 127
  fi

  # Check that sourcing replaced the wrapper before calling it again.
  local wrapper=${functions[nvm]}
  if ! source "$nvm_script" || [[ ${functions[nvm]:-} == "$wrapper" || -z ${functions[nvm]:-} ]]; then
    functions[nvm]=$wrapper
    print -u2 "nvm: failed to load $nvm_script"
    return 127
  fi

  nvm "$@"
}

# Optional project version switching. The hook performs a local parent-directory
# search on chpwd; nvm.sh loads only when a .nvmrc is found and changes.
: "${NVM_AUTO_USE:=1}"
if [[ "$NVM_AUTO_USE" == 1 ]]; then
  autoload -Uz add-zsh-hook
  typeset -g _NVM_AUTO_USE_FILE=""
  typeset -g _NVM_AUTO_USE_VALUE=""
  typeset -g _NVM_AUTO_USE_FAILED_FILE=""
  typeset -g _NVM_AUTO_USE_FAILED_VALUE=""

  _nvm_auto_use() {
    local directory="$PWD"
    local nvmrc=""
    local nvmrc_value=""

    while [[ -n "$directory" ]]; do
      if [[ -f "$directory/.nvmrc" ]]; then
        nvmrc="$directory/.nvmrc"
        break
      fi
      [[ "$directory" == / ]] && break
      directory="${directory:h}"
    done

    # Leaving a project does not restore default: that could overwrite an
    # explicit version selected by the user. A later project can switch again.
    if [[ -z "$nvmrc" ]]; then
      _NVM_AUTO_USE_FILE=""
      _NVM_AUTO_USE_VALUE=""
      _NVM_AUTO_USE_FAILED_FILE=""
      _NVM_AUTO_USE_FAILED_VALUE=""
      return 0
    fi

    nvmrc_value="$(<"$nvmrc")"
    nvmrc_value="${nvmrc_value//$'\r'/}"
    nvmrc_value="${nvmrc_value//$'\n'/}"

    # Do not re-run nvm use for unchanged project metadata. This also leaves
    # an explicit manual nvm use untouched while staying in the same project.
    if [[ "$nvmrc" == "$_NVM_AUTO_USE_FILE" &&
          "$nvmrc_value" == "$_NVM_AUTO_USE_VALUE" ]]; then
      return 0
    fi

    # Avoid repeating the same failed lookup on every directory change. After
    # installing the requested version, run `nvm use` explicitly to retry.
    if [[ "$nvmrc" == "$_NVM_AUTO_USE_FAILED_FILE" &&
          "$nvmrc_value" == "$_NVM_AUTO_USE_FAILED_VALUE" ]]; then
      return 0
    fi

    if ! nvm use --silent >/dev/null; then
      print -u2 "nvm: failed to use version from $nvmrc"
      _NVM_AUTO_USE_FAILED_FILE="$nvmrc"
      _NVM_AUTO_USE_FAILED_VALUE="$nvmrc_value"
      return 0
    fi

    _NVM_AUTO_USE_FILE="$nvmrc"
    _NVM_AUTO_USE_VALUE="$nvmrc_value"
    _NVM_AUTO_USE_FAILED_FILE=""
    _NVM_AUTO_USE_FAILED_VALUE=""
  }

  add-zsh-hook chpwd _nvm_auto_use
  # Handle shells started inside a project as well as later directory changes.
  # This is the intentional startup exception when a parent .nvmrc is found.
  _nvm_auto_use
fi
# nvm end


# mise begin
if command -v mise >/dev/null 2>&1; then
  mise() {
    local activation wrapper=${functions[mise]}
    activation=$(command mise activate zsh) || return
    unfunction mise
    if ! eval "$activation"; then
      functions[mise]=$wrapper
      return 1
    fi
    mise "$@"
  }
fi
# mise end

# Keep navigation and fzf bindings available on a shell-only install.
if [[ ! -r "$ZSH/oh-my-zsh.sh" ]]; then
  if (( $+commands[zoxide] )); then eval "$(zoxide init zsh)"; fi
  if (( $+commands[fzf] )); then
    if _fzf_init=$(fzf --zsh 2>/dev/null); then eval "$_fzf_init"; fi
    unset _fzf_init
  fi
fi
