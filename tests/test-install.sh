#!/bin/bash
set -euo pipefail

repo=$(cd -P -- "${BASH_SOURCE[0]%/*}/.." && pwd)
fixture=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-test.XXXXXXXX")
fixture=$(cd -P "$fixture" && pwd)
trap 'rm -rf "$fixture"' EXIT
mkdir "$fixture/home with spaces" "$fixture/mock" "$fixture/prefs" "$fixture/repo with spaces"
# Copy only deployable inputs so shell activation cannot modify checkout files.
cp -R "$repo"/{bootstrap.sh,install.sh,reset.sh,scripts,zsh,p10k,config,git,editorconfig,Brewfile,bin} \
  "$fixture/repo with spaces"
bootstrap="$fixture/repo with spaces/bootstrap.sh"
export HOME="$fixture/home with spaces" FIXTURE="$fixture"
unset ZDOTDIR TERM_PROGRAM XDG_CONFIG_HOME XDG_CACHE_HOME HOMEBREW_PREFIX GOBIN GOPATH NVM_DIR
export PATH="$fixture/mock:/usr/bin:/bin:/usr/sbin:/sbin"
state="$HOME/.local/state/dotfiles"
output="$fixture/output"
cd "$fixture"

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
snapshot_id() { sed -n 's/^.*snapshot ID: //p' "$output"; }
reject() {
  if "$@" >"$output" 2>&1; then fail "unexpected success: $*"; fi
}
no_path() { [[ ! -e "$1" && ! -L "$1" ]] || fail "unexpected path: $1"; }

cat > "$fixture/mock/ln" <<'MOCK'
#!/bin/bash
if [[ -e "$FIXTURE/fail-link" && "${@: -1}" == "$HOME/.gitconfig" ]]; then
  exit 1
fi
exec /bin/ln "$@"
MOCK
cat > "$fixture/mock/mkdir" <<'MOCK'
#!/bin/bash
if [[ ${WAIT_BEFORE_LOCK:-} == 1 && "${@: -1}" == "$HOME/.local/state/dotfiles/lock" ]]; then
  : > "$FIXTURE/lock-paused"
  for ((attempt=0; attempt<250; attempt++)); do
    if [[ -f "$FIXTURE/lock-continue" ]]; then break; fi
    /bin/sleep 0.02
  done
  [[ -f "$FIXTURE/lock-continue" ]] || exit 1
fi
exec /bin/mkdir "$@"
MOCK
cat > "$fixture/mock/sw_vers" <<'MOCK'
#!/bin/bash
echo 15.7.3
MOCK
cat > "$fixture/mock/brew" <<'MOCK'
#!/bin/bash
if [[ "$1" == shellenv ]]; then
  printf 'export HOMEBREW_PREFIX=%q\n' "$FIXTURE"
  exit
fi
printf '%s\n' "$*" >> "$FIXTURE/brew.calls"
printf '%s:%s\n' "${DOTFILES_BUNDLE_GROUP:-unset}" "${*: -1}" >> "$FIXTURE/brew.groups"
if [[ "$1 $2" == 'bundle install' && "${*: -1}" == */Brewfile ]]; then
  cp "$FIXTURE/nvim-stub" "$FIXTURE/mock/nvim"
fi
MOCK
cat > "$fixture/mock/git" <<'MOCK'
#!/bin/bash
set -e
if [[ "$1" == config || "$1" == rev-parse ]]; then exec /usr/bin/git "$@"; fi
if [[ "$1" == -C ]]; then
  if [[ -n "${GIT_DIR+x}${GIT_WORK_TREE+x}${GIT_INDEX_FILE+x}${GIT_COMMON_DIR+x}" ]]; then
    printf 'checkout command inherited repository variables\n' >&2
    exit 1
  fi
  case "$3" in
    status)
      if [[ -e "$2/.git/fixture-dirty" ]]; then printf ' M init.lua\n'; fi
      exit 0
      ;;
    pull)
      [[ "$4 $5" == '--ff-only --no-rebase' ]] || exit 1
      printf '%s\n' "$2" >> "$FIXTURE/git.pulls"
      exit 0
      ;;
  esac
fi
[[ "$1" == clone ]] || exit 1
printf '%s\n' "$*" >> "$FIXTURE/git.calls"
if [[ -e "$FIXTURE/fail-clone" ]]; then exit 1; fi
dest=${@: -1}
remote=${@: -2:1}
mkdir -p "$dest/.git"
printf '[remote "origin"]\n  url = %s\n' "$remote" > "$dest/.git/config"
case "$remote" in
  */NvChad/starter)
    if [[ -e "$FIXTURE/fail-nvim-clone" ]]; then exit 1; fi
    entry=init.lua
    ;;
  */gpakosz/.tmux.git)
    printf 'upstream defaults\n' > "$dest/.tmux.conf.local"
    entry=.tmux.conf
    ;;
  */ohmyzsh.git) entry=oh-my-zsh.sh ;;
  */powerlevel10k.git) entry=powerlevel10k.zsh-theme ;;
  */zsh-you-should-use.git) entry=you-should-use.plugin.zsh ;;
  *) plugin=${remote##*/}; entry="${plugin%.git}.plugin.zsh" ;;
esac
: > "$dest/$entry"
MOCK
cat > "$fixture/mock/defaults" <<'MOCK'
#!/bin/bash
set -e
file="$FIXTURE/prefs/$2/$3"
case "$1" in
  read-type|read)
    if [[ ! -f "$file" ]]; then
      printf 'The domain/default pair of (%s, %s) does not exist\n' "$2" "$3" >&2
      exit 1
    fi
    IFS= read -r type < "$file"
    if [[ "$1" == read-type ]]; then
      case "$type" in bool) type=boolean ;; int) type=integer ;; esac
      printf 'Type is %s\n' "$type"
    else
      tail -n +2 "$file"
      printf '\n'
    fi
    ;;
  write)
    [[ ! -e "$FIXTURE/fail-defaults" ]] || exit 1
    mkdir -p "${file%/*}"
    printf '%s\n%s' "${4#-}" "$5" > "$file"
    printf 'write %s\n' "$file" >> "$FIXTURE/defaults.calls"
    ;;
  delete)
    unlink "$file"
    printf 'delete %s\n' "$file" >> "$FIXTURE/defaults.calls"
    ;;
  *) exit 1 ;;
esac
MOCK
printf '#!/bin/bash\nexit 0\n' > "$fixture/mock/tmux"
cp "$fixture/mock/tmux" "$fixture/nvim-stub"
chmod +x "$fixture"/mock/* "$fixture/nvim-stub"

"$bootstrap" install --modules all --dry-run >"$output" 2>&1
no_path "$HOME/.local"
no_path "$fixture/brew.calls"
no_path "$fixture/git.calls"
no_path "$fixture/defaults.calls"

# The real tools are outside the fixture PATH. An apps-only install stops
# before cloning or changing config. Brew can supply the missing tool first.
installer="$fixture/repo with spaces/install.sh"
reject "$installer" --modules apps
grep -q 'missing tools for selected app configurations: nvim' "$output"
no_path "$fixture/git.calls"
no_path "$HOME/.config"
mkdir "$fixture/links-home"
HOME="$fixture/links-home" "$installer" --modules editorconfig,aria2 >"$output" 2>&1
[[ -L "$fixture/links-home/.editorconfig" && -L "$fixture/links-home/.config/aria2" ]]
no_path "$fixture/links-home/.config/nvim"
no_path "$fixture/links-home/.config/tmux"
no_path "$fixture/git.calls"
no_path "$fixture/brew.calls"
mkdir "$fixture/tmux-home"
HOME="$fixture/tmux-home" "$installer" --modules tmux >"$output" 2>&1
[[ -f "$fixture/tmux-home/.config/tmux/tmux.conf.local" ]]
no_path "$fixture/tmux-home/.config/nvim"
no_path "$fixture/tmux-home/.editorconfig"
HOME="$fixture/tmux-home" "$installer" update --modules tmux --dry-run >"$output" 2>&1
grep -q 'update Git checkout' "$output"
no_path "$fixture/git.pulls"
mkdir "$fixture/other-repo"
/usr/bin/git -C "$fixture/other-repo" init -q
(
  export HOME="$fixture/tmux-home"
  export GIT_DIR="$fixture/other-repo/.git" GIT_WORK_TREE="$fixture/other-repo"
  export GIT_INDEX_FILE="$fixture/other-repo/.git/index" GIT_COMMON_DIR="$GIT_DIR"
  "$installer" update --modules tmux >"$output" 2>&1
  [[ "$GIT_DIR" == "$fixture/other-repo/.git" ]]
)
[[ $(cat "$fixture/git.pulls") == "$fixture/tmux-home/.config/tmux/.tmux" ]]
no_path "$fixture/brew.calls"

mkdir "$fixture/brew-home"
HOME="$fixture/brew-home" "$installer" --modules brew,apps >"$output" 2>&1
[[ -f "$fixture/brew-home/.config/nvim/init.lua" ]]
[[ -f "$fixture/brew-home/.config/tmux/tmux.conf.local" ]]

mkdir "$fixture/nvim-home"
mv "$fixture/mock/tmux" "$fixture/tmux-stub"
HOME="$fixture/nvim-home" "$installer" --modules nvim >"$output" 2>&1
[[ -f "$fixture/nvim-home/.config/nvim/init.lua" ]]
no_path "$fixture/nvim-home/.config/tmux"
touch "$fixture/nvim-home/.config/nvim/.git/fixture-dirty"
pull_calls=$(wc -l < "$fixture/git.pulls")
reject env HOME="$fixture/nvim-home" "$installer" update --modules nvim --dry-run
grep -q 'local changes' "$output"
[[ $(wc -l < "$fixture/git.pulls") == "$pull_calls" ]]
reject env HOME="$fixture/nvim-home" "$installer" update --modules nvim
grep -q 'local changes' "$output"
[[ $(wc -l < "$fixture/git.pulls") == "$pull_calls" ]]
unlink "$fixture/nvim-home/.config/nvim/.git/fixture-dirty"
HOME="$fixture/nvim-home" "$installer" update --modules nvim >"$output" 2>&1
[[ $(tail -1 "$fixture/git.pulls") == "$fixture/nvim-home/.config/nvim" ]]
HOME="$fixture/nvim-home" "$bootstrap" check --modules nvim
mv "$fixture/tmux-stub" "$fixture/mock/tmux"

# A delayed process must plan after another lock holder has installed the link.
lock_home="$fixture/concurrent-home"
mkdir "$lock_home"
HOME="$lock_home" WAIT_BEFORE_LOCK=1 "$installer" --modules editorconfig >"$fixture/first-install.log" 2>&1 &
first_install=$!
for ((attempt=0; attempt<150; attempt++)); do
  if [[ -f "$fixture/lock-paused" ]]; then break; fi
  /bin/sleep 0.02
done
[[ -f "$fixture/lock-paused" ]] || fail "first installer did not reach the lock"
HOME="$lock_home" "$installer" --modules editorconfig >"$fixture/second-install.log" 2>&1
touch "$fixture/lock-continue"
wait "$first_install"
[[ -L "$lock_home/.editorconfig" ]]
[[ $(find "$lock_home/.local/state/dotfiles" -name 'snapshot.*' | wc -l | tr -d ' ') == 1 ]]
if grep -q 'snapshot ID' "$fixture/first-install.log"; then fail "stale plan replaced an installed link"; fi

mkdir "$fixture/git-editor-test"
cat > "$fixture/editor-stub" <<'MOCK'
#!/bin/bash
printf 'Message from configured editor\n' > "$1"
MOCK
chmod +x "$fixture/editor-stub"
/usr/bin/git -C "$fixture/git-editor-test" init -q
# Git ignores VISUAL when TERM is unset or dumb, as in headless CI.
env -u GIT_EDITOR -u EDITOR TERM=xterm VISUAL="$fixture/editor-stub" GIT_CONFIG_GLOBAL="$repo/git/gitconfig" \
  /usr/bin/git -C "$fixture/git-editor-test" -c user.name=Fixture -c user.email=fixture@example.invalid \
  commit --allow-empty --quiet
[[ $(/usr/bin/git -C "$fixture/git-editor-test" log -1 --format=%s) == 'Message from configured editor' ]]

printf 'original git config\n' > "$HOME/.gitconfig"
mkdir "$fixture/external"
ln -s "$fixture/external" "$HOME/.config"
reject "$bootstrap" install
no_path "$fixture/external/tmux"
unlink "$HOME/.config"
reject "$bootstrap" install
[[ $(cat "$HOME/.gitconfig") == 'original git config' ]]
no_path "$HOME/.zshrc"
ln -s "$fixture/missing" "$HOME/.gitignore_global"
"$bootstrap" install --replace >"$output" 2>&1
initial=$(snapshot_id)
[[ -n "$initial" && -f "$HOME/.config/nvim/init.lua" ]]
[[ $(readlink "$HOME/.config/tmux/tmux.conf") == .tmux/.tmux.conf ]]
[[ -d "$HOME/.config/tmux/.tmux/.git" && ! -L "$HOME/.config/tmux/tmux.conf.local" ]]
cmp "$HOME/.config/tmux/.tmux/.tmux.conf.local" "$HOME/.config/tmux/tmux.conf.local"
printf 'user changes\n' >> "$HOME/.config/tmux/tmux.conf.local"
clone_calls=$(wc -l < "$fixture/git.calls")
"$bootstrap" check
"$bootstrap" update >"$output" 2>&1
[[ -z "$(snapshot_id)" ]]
[[ $(wc -l < "$fixture/git.calls") == "$clone_calls" ]]
grep -q 'user changes' "$HOME/.config/tmux/tmux.conf.local"
(( $(find "$state" -name 'snapshot.*' | wc -l) == 1 ))

"$bootstrap" backup --modules apps >"$output" 2>&1
app_backup=$(snapshot_id)
printf 'new local edit\n' >> "$HOME/.config/tmux/tmux.conf.local"
"$bootstrap" restore "$app_backup" --modules apps --dry-run
grep -q 'new local edit' "$HOME/.config/tmux/tmux.conf.local"
"$bootstrap" restore "$app_backup" --modules apps
grep -q 'user changes' "$HOME/.config/tmux/tmux.conf.local"
if grep -q 'new local edit' "$HOME/.config/tmux/tmux.conf.local"; then fail "backup restore kept newer edits active"; fi
grep -q 'new local edit' "$state/$app_backup/files/.config/tmux/displaced/tmux.conf.local"

mkdir "$fixture/git-ignore-test"
/usr/bin/git -C "$fixture/git-ignore-test" init -q
if /usr/bin/git -C "$fixture/git-ignore-test" -c "core.excludesFile=$repo/git/gitignore_global" \
    check-ignore uv.lock poetry.lock yarn.lock Cargo.lock; then
  fail "dependency lockfiles must be trackable"
else
  [[ $? == 1 ]] || fail "could not check dependency lockfiles"
fi

mkdir -p "$HOME/.nvm/versions/node/v20.1.0/bin" "$HOME/.nvm/versions/node/v22.0.0/bin" "$HOME/.nvm/alias"
mock_node() {
  local version=$1
  mkdir -p "$HOME/.nvm/versions/node/$version/bin"
  printf '#!/bin/sh\necho "%s"\n' "$version" > "$HOME/.nvm/versions/node/$version/bin/node"
  chmod +x "$HOME/.nvm/versions/node/$version/bin/node"
}
mock_node v20.1.0
mock_node v22.0.0
printf '20\n' > "$HOME/.nvm/alias/default"
printf 'export DOTFILES_LOCAL_LOADED=1\n' > "$HOME/.zshrc.local"
TERM=dumb /bin/zsh -ic '
  [[ $DOTFILES_LOCAL_LOADED == 1 && -n $HISTFILE ]] || exit 1
  [[ $path[1] == "$HOME/.nvm/versions/node/v20.1.0/bin" ]] || exit 1
  before=$PATH; source ~/.zshrc; [[ $before == "$PATH" ]]
'
mock_node v24.23.0
mock_node v26.14.0
mkdir -p "$HOME/.nvm/alias/lts"
printf 'v24.23.0\n' > "$HOME/.nvm/alias/lts/krypton"
printf 'lts/krypton\n' > "$HOME/.nvm/alias/lts/*"
for alias in lts/krypton 'lts/*' 24 v24 v24.23.0; do
  printf '%s\n' "$alias" > "$HOME/.nvm/alias/default"
  TERM=dumb /bin/zsh -lic '[[ $path[1] == "$HOME/.nvm/versions/node/v24.23.0/bin" ]]'
done
printf 'lts/krypton\n' > "$HOME/.nvm/alias/default"
printf 'v24.24.0\n' > "$HOME/.nvm/alias/lts/krypton"
TERM=dumb /bin/zsh -lic '[[ $(node -v) == v24.23.0 ]]'
printf 'lts/iron\n' > "$HOME/.nvm/alias/default"
printf 'v98.0.0\n' > "$HOME/.nvm/alias/lts/iron"
TERM=dumb /bin/zsh -lic '[[ $path[1] != "$HOME/.nvm/versions/node/v26.14.0/bin" ]]' 2>"$output"
grep -q "no installed Node version matches default 'lts/iron'" "$output"
printf 'lts/krypton\n' > "$HOME/.nvm/alias/default"
TERM=dumb ZSH_PROMPT_FLAVOR=p10k ZSH_THEME=powerlevel10k/powerlevel10k /bin/zsh -ic '
  [[ $ZSH_PROMPT_FLAVOR == starship && -z $ZSH_THEME ]]
'
TERM=dumb /bin/zsh -lc '[[ -z ${DOTFILES_LOCAL_LOADED:-} ]]'

"$bootstrap" install --modules shell --prompt p10k >"$output" 2>&1
prompt_snapshot=$(snapshot_id)
"$bootstrap" check --modules shell
[[ $(readlink "$HOME/.zshrc") == */p10k/zshrc ]]
reject "$bootstrap" restore "$initial"
"$bootstrap" restore "$prompt_snapshot"
[[ $(readlink "$HOME/.zshrc") == */zsh/zshrc ]]
"$bootstrap" restore "$initial" --dry-run
[[ -L "$HOME/.gitconfig" ]]
"$bootstrap" restore "$initial"
"$bootstrap" restore "$initial"
[[ $(cat "$HOME/.gitconfig") == 'original git config' ]]
[[ $(readlink "$HOME/.gitignore_global") == "$fixture/missing" ]]
no_path "$HOME/.zshrc"
[[ -f "$HOME/.zshrc.local" ]]

"$bootstrap" backup --modules git >"$output" 2>&1
git_backup=$(snapshot_id)
reject "$bootstrap" restore "$git_backup"
mv "$HOME/.gitconfig" "$fixture/saved-git"
unlink "$HOME/.gitignore_global"
"$bootstrap" restore "$git_backup"
cmp "$fixture/saved-git" "$HOME/.gitconfig"
[[ -L "$HOME/.gitignore_global" ]]

touch "$fixture/fail-link"
reject "$bootstrap" install --modules git --replace
failed_link_snapshot=$(snapshot_id)
no_path "$HOME/.gitconfig"
unlink "$fixture/fail-link"
"$bootstrap" restore "$failed_link_snapshot"
cmp "$fixture/saved-git" "$HOME/.gitconfig"

# Automatic migration of links installed by an earlier version.
ln -s "$fixture/repo with spaces/nvim" "$HOME/.config/nvim"
touch "$fixture/fail-nvim-clone"
reject "$bootstrap" install --modules apps
[[ -L "$HOME/.config/nvim" ]]
[[ -z "$(find "$HOME" -name '.dotfiles-clone.*' -print)" ]]
unlink "$fixture/fail-nvim-clone"

ln -s "$fixture/repo with spaces/tmux/tmux.conf" "$HOME/.tmux.conf"
"$bootstrap" install --modules apps >"$output" 2>&1
legacy_snapshot=$(snapshot_id)
no_path "$HOME/.tmux.conf"
"$bootstrap" restore "$legacy_snapshot"
[[ -L "$HOME/.tmux.conf" && -L "$HOME/.config/nvim" ]]
unlink "$HOME/.tmux.conf"

printf 'existing legacy tmux\n' > "$HOME/.tmux.conf"
reject "$bootstrap" install --modules apps
"$bootstrap" install --modules apps --replace >"$output" 2>&1
[[ -f "$HOME/.config/nvim/init.lua" ]]
no_path "$HOME/.tmux.conf"
"$bootstrap" uninstall --modules apps --dry-run
[[ -f "$HOME/.config/nvim/init.lua" ]]
"$bootstrap" uninstall --modules apps >"$output" 2>&1
app_uninstall_snapshot=$(snapshot_id)
"$bootstrap" uninstall --modules apps
no_path "$HOME/.config/nvim"
no_path "$HOME/.config/tmux"
"$bootstrap" restore "$app_uninstall_snapshot"
[[ -f "$HOME/.config/nvim/init.lua" && -f "$HOME/.config/tmux/tmux.conf.local" ]]

mkdir "$state/lock"
reject "$bootstrap" install --modules apps
rmdir "$state/lock"

touch "$fixture/fail-clone"
reject "$bootstrap" install --modules plugins
[[ -z "$(find "$HOME" -name '.dotfiles-clone.*' -print)" ]]
unlink "$fixture/fail-clone"
"$bootstrap" install --modules brew,optional,plugins --prompt p10k
"$bootstrap" check --modules brew,optional,plugins --prompt p10k
grep -q '^all:--file=.*\/Brewfile$' "$fixture/brew.groups"
"$bootstrap" check --modules optional
grep -q '^optional:--file=.*\/Brewfile$' "$fixture/brew.groups"
"$bootstrap" check --modules brew
grep -q '^core:--file=.*\/Brewfile$' "$fixture/brew.groups"
git_calls=$(wc -l < "$fixture/git.calls")
"$bootstrap" update --modules plugins --prompt p10k
[[ $(wc -l < "$fixture/git.calls") == "$git_calls" ]]
grep -q -- 'bundle install --no-upgrade' "$fixture/brew.calls"

printf 'Finder|com.apple.finder|UnknownSetting|bool|true\n' > "$fixture/unknown-preference"
reject "$bootstrap" install --modules macos --preferences "$fixture/unknown-preference"
grep -q 'invalid macOS preference selection' "$output"
no_path "$fixture/defaults.calls"
defaults write com.apple.finder ShowPathbar -bool false
defaults write com.apple.finder FXDefaultSearchScope -string $'prior\n'
"$bootstrap" install --modules macos >"$output" 2>&1
pref_snapshot=$(snapshot_id)
"$bootstrap" check --modules macos
writes=$(wc -l < "$fixture/defaults.calls")
"$bootstrap" update --modules macos
[[ $(wc -l < "$fixture/defaults.calls") == "$writes" ]]
defaults write com.apple.dock largesize -int 70
reject "$bootstrap" restore "$pref_snapshot"
defaults write com.apple.dock largesize -int 67
"$bootstrap" restore "$pref_snapshot" --dry-run
[[ $(defaults read com.apple.finder ShowPathbar) == true ]]
"$bootstrap" restore "$pref_snapshot"
"$bootstrap" restore "$pref_snapshot"
[[ $(defaults read com.apple.finder ShowPathbar) == false ]]
printf 'string\nprior\n' > "$fixture/expected"
cmp "$fixture/expected" "$fixture/prefs/com.apple.finder/FXDefaultSearchScope"
no_path "$fixture/prefs/com.apple.dock/largesize"

# Match the selected values and absent overrides, leaving other keys out of the check.
printf '%s\n' 'Finder|com.apple.finder|ShowPathbar|bool|false' > "$fixture/preference-selection"
printf '%s' 'Dock|com.apple.dock|largesize|absent|' >> "$fixture/preference-selection"
writes=$(wc -l < "$fixture/defaults.calls")
"$bootstrap" check --modules macos --preferences "$fixture/preference-selection"
[[ $(wc -l < "$fixture/defaults.calls") == "$writes" ]]
defaults write com.apple.dock largesize -int 67
reject "$bootstrap" check --modules macos --preferences "$fixture/preference-selection"
grep -q 'preference differs: com.apple.dock largesize' "$output"
reject "$bootstrap" check --modules macos --preferences "$fixture/unknown-preference"
grep -q 'invalid macOS preference selection' "$output"
defaults delete com.apple.dock largesize

"$bootstrap" backup --modules macos >"$output" 2>&1
explicit_pref_snapshot=$(snapshot_id)
defaults write com.apple.dock largesize -int 70
"$bootstrap" restore "$explicit_pref_snapshot"
no_path "$fixture/prefs/com.apple.dock/largesize"

"$bootstrap" backup --modules macos >"$output" 2>&1
partial_pref_snapshot=$(snapshot_id)
defaults write com.apple.finder ShowPathbar -bool true
removed_key="$state/$partial_pref_snapshot/preferences/com.apple.finder/RemovedFixtureKey"
mkdir -p "$removed_key"
printf 'bool\n' > "$removed_key/type"
printf 'true' > "$removed_key/value"
touch "$removed_key/ready"
reject "$bootstrap" restore "$partial_pref_snapshot" --modules macos
grep -q 'cannot restore preference missing from current manifest: com.apple.finder/RemovedFixtureKey' "$output"
[[ $(defaults read com.apple.finder ShowPathbar) == false ]]
no_path "$removed_key/restored"

touch "$fixture/fail-defaults"
reject "$bootstrap" install --modules macos
failed_snapshot=$(snapshot_id)
unlink "$fixture/fail-defaults"
"$bootstrap" restore "$failed_snapshot"
[[ $(defaults read com.apple.finder ShowPathbar) == false ]]

# Exercise the same full entry point used on a new machine.
printf '[user]\n  name = Fixture\n  email = fixture@example.invalid\n' > "$HOME/.gitconfig.local"
"$bootstrap" install --modules all --replace >"$output" 2>&1
"$bootstrap" check --modules all
[[ $(/usr/bin/git config --global --includes user.email) == fixture@example.invalid ]]
"$bootstrap" update --modules all >"$output" 2>&1
[[ -z "$(snapshot_id)" ]]

reset="$fixture/repo with spaces/reset.sh"
unlink "$HOME/.zshrc"
printf 'previous shell config\n' > "$HOME/.zshrc"
mkdir -p "$HOME/.config/git" "$HOME/.ssh"
printf '[user]\n  name = Previous\n' > "$HOME/.config/git/config"
printf '*.tmp\n' > "$HOME/.config/git/ignore"
printf 'local tmux options\n' > "$HOME/.tmux.conf.local"
printf 'keep this file\n' > "$HOME/.ssh/known_hosts"
defaults write com.apple.finder UnrelatedFixtureKey -bool true
brew_calls=$(wc -l < "$fixture/brew.calls")
writes=$(wc -l < "$fixture/defaults.calls")

# Every file reset can move is included in a regular backup of those modules.
"$bootstrap" backup --modules shell,git,apps --dry-run >"$fixture/backup-preview" 2>&1
"$reset" --modules shell,git,apps >"$fixture/reset-preview" 2>&1
sed -n 's/^\[dotfiles\] backup //p' "$fixture/backup-preview" > "$fixture/backup-paths"
sed -n 's/^\[dotfiles\] reset //p' "$fixture/reset-preview" > "$fixture/reset-paths"
cmp "$fixture/backup-paths" "$fixture/reset-paths"
"$bootstrap" backup --modules shell,git,tmux >"$output" 2>&1
local_backup=$(snapshot_id)
for path in .zshrc.local .config/git/config .config/git/ignore .tmux.conf.local; do
  cmp "$HOME/$path" "$state/$local_backup/files/$path/original"
done

"$reset" >"$output" 2>&1
[[ -z "$(snapshot_id)" && -f "$HOME/.zshrc" ]]
[[ $(wc -l < "$fixture/defaults.calls") == "$writes" ]]
reject "$reset" --apply --modules brew

"$reset" --apply >"$output" 2>&1
reset_snapshot=$(snapshot_id)
[[ -n "$reset_snapshot" ]]
for path in .zshrc .zshrc.local .gitconfig.local .config/git/config .tmux.conf.local .config/nvim; do
  no_path "$HOME/$path"
done
no_path "$fixture/prefs/com.apple.finder/ShowPathbar"
[[ -f "$fixture/prefs/com.apple.finder/UnrelatedFixtureKey" ]]
[[ -d "$HOME/.oh-my-zsh" && -f "$HOME/.ssh/known_hosts" ]]
[[ $(wc -l < "$fixture/brew.calls") == "$brew_calls" ]]

"$reset" --apply >"$output" 2>&1
[[ -z "$(snapshot_id)" ]]
"$bootstrap" install --modules shell,git,apps,macos >"$output" 2>&1
reinstall_snapshot=$(snapshot_id)
"$bootstrap" restore "$reinstall_snapshot"
"$bootstrap" restore "$reset_snapshot"
[[ $(cat "$HOME/.zshrc") == 'previous shell config' ]]
[[ -f "$HOME/.config/nvim/init.lua" && -f "$HOME/.zshrc.local" && -f "$HOME/.gitconfig.local" ]]
[[ -f "$HOME/.config/git/config" && -f "$HOME/.tmux.conf.local" ]]
[[ $(defaults read com.apple.finder ShowPathbar) == true ]]
[[ $(wc -l < "$fixture/brew.calls") == "$brew_calls" ]]

# Existing home overrides become links only after an explicit replacement.
private="$fixture/repo with spaces/local"
reject "$installer" --modules shell --target .zshrc.local
grep -q 'missing local configuration:' "$output"
mkdir "$private"
cp "$HOME/.gitconfig.local" "$private/gitconfig.local"
cp "$HOME/.zshrc.local" "$private/zshrc.local"
reject "$installer" --modules git,shell --target .gitconfig.local --target .zshrc.local
"$installer" --modules git,shell --target .gitconfig.local --target .zshrc.local --replace --dry-run
[[ ! -L "$HOME/.gitconfig.local" && ! -L "$HOME/.zshrc.local" ]]
"$installer" --modules git,shell --target .gitconfig.local --target .zshrc.local --replace >"$output" 2>&1
private_snapshot=$(snapshot_id)
[[ $(readlink "$HOME/.gitconfig.local") == "$private/gitconfig.local" ]]
[[ $(readlink "$HOME/.zshrc.local") == "$private/zshrc.local" ]]
[[ $(/usr/bin/git config --global --includes user.email) == fixture@example.invalid ]]
"$installer" --modules git,shell --target .gitconfig.local --target .zshrc.local >"$output" 2>&1
[[ -z "$(snapshot_id)" ]]
"$bootstrap" restore "$private_snapshot"
[[ ! -L "$HOME/.gitconfig.local" && ! -L "$HOME/.zshrc.local" ]]
cmp "$HOME/.gitconfig.local" "$private/gitconfig.local"
cmp "$HOME/.zshrc.local" "$private/zshrc.local"

printf 'brew "fixture-local-tool"\n' > "$private/Brewfile.local"
printf 'brew "fixture-legacy-tool"\n' > "${private%/local}/Brewfile.local"
"$bootstrap" check --modules optional
grep -q '^all:--file=.*\/local\/Brewfile.local$' "$fixture/brew.groups"
/usr/bin/ruby "${private%/local}/scripts/bundle-selection.rb" list brew "${private%/local}" >"$output"
grep -qx 'fixture-local-tool' "$output"
if grep -qx 'fixture-legacy-tool' "$output"; then fail "legacy Brewfile overrode local inventory"; fi

printf 'PASS: temporary-home deployment, reset, recovery, Shell and mocked software/preferences\n'
