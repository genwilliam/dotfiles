# macOS dotfiles

[English](README.md) · [简体中文](README-cn.md)

Personal development setup for Apple Silicon, tested on a Mac with macOS 15.7.3. It uses the system Bash for deployment and Zsh for interactive sessions. The configuration supports Go, uv, NVM, mise, Starship, Powerlevel10k, Neovim with NvChad, and Oh my tmux.

## Interactive setup

Open a terminal in the Git checkout or extracted archive:

```sh
./install.sh
```

Choose Simplified Chinese or English, then Starship or Powerlevel10k. Starship is the default on a fresh installation. The installer offers CLI formulae first, followed by casks, individual configuration links, and the Neovim and tmux checkouts. It then offers VS Code extensions, Shell plugins, and macOS preferences as separate optional stages. Each stage shows its inventory and asks whether you want the whole list.

| Key                                | Action                                                       |
| ---------------------------------- | ------------------------------------------------------------ |
| `y` at the initial prompt          | Apply the whole displayed list                               |
| Enter or `n` at the initial prompt | Open the multi-select menu                                   |
| `j` / `k` or ↓ / ↑                 | Move through the menu                                        |
| Space                              | Toggle the highlighted item                                  |
| Enter in the menu                  | Apply the checked items. An empty selection skips the stage. |
| `s` at the initial prompt          | Skip the stage                                               |
| `q`                                | End setup. Completed stages stay applied.                    |

For example, press Enter at the CLI prompt, highlight `fzf` and `neovim` with the arrow keys, and press Space on each. Press Enter to install those formulae before the cask prompt appears. Selecting `.zshrc` also selects `.zprofile`, `.zshrc.d`, and the chosen prompt configuration. If you choose Powerlevel10k and deploy `.zshrc`, the installer also deploys Oh My Zsh and the theme. In the checkout stage, you can select either `nvim` or `tmux` independently.

Use Homebrew for formulae, casks, and VS Code extensions. If Homebrew is missing, install it first or skip those stages. The package choices come from the combined `Brewfile` and an optional machine-local `local/Brewfile.local`, and the installer preserves each cask's declared options. Homebrew can also install dependencies required by the selected packages. [Homebrew installation](https://brew.sh/)

The macOS stage starts with `y` to apply all repository presets, `n` or Enter to choose individually, and `s` to skip the stage. For each preference, `1` clears the explicit override so macOS supplies the system default, `y` writes the repository preset, and `s` or Enter skips the setting. Other values are numbered from `2` onward. If the preset matches the known system default, both keys share one menu row. If a numeric option reaches `10`, type the full number and press Enter. Individual selections are applied after the stage.

Preview the wizard, preview replacement of conflicts, or explicitly use scripted mode:

```sh
./install.sh --dry-run
./install.sh --replace --dry-run
./install.sh --replace
./install.sh --non-interactive --dry-run
```

On a terminal, `./install.sh` starts the wizard regardless of where the project came from. Explicit actions and `--modules` retain scripted behavior. The wizard’s prompts and summaries follow the selected language. macOS authorization dialogs are localized by the system. If a phase fails, the wizard shows the log path and any snapshot created by that phase. Use the displayed recovery preview to inspect the restore before applying it. If the downloaded wrapper lacks its execute bit, run `bash install.sh` from the extracted directory.

The interactive dry-run displays the planned links, Git clones, snapshot moves, and macOS changes. Preference previews show the value to write or the override to clear. The wizard’s control prompts use the selected language, and the deployment details use the same output as the command-line installer.

To save your macOS selections when applying them, provide a new file path. Use the same file to check or reapply the selected settings. Skipped preferences are omitted. A selection marked system default checks that the explicit override is absent.

```sh
./install.sh --save-preferences local/macos-preferences.tsv
./bootstrap.sh check --modules macos --preferences local/macos-preferences.tsv
./install.sh --modules macos --preferences local/macos-preferences.tsv --dry-run
```

A plain `check --modules macos` compares against repository presets. The save option requires a live installation and keeps any existing file at the destination.

## Start here

Run these commands on a fresh Mac. If Command Line Tools are already installed, start at `git clone`. If you already have this checkout, use `cd "$HOME/dotfiles"` or change the path to your checkout. Keep it at a stable path because deployed links point to it.

```sh
xcode-select --install
```

After the installation completes:

```sh
git clone https://github.com/genwilliam/dotfiles.git "$HOME/dotfiles"
cd "$HOME/dotfiles"
./install.sh --help
```

Choose the scenario that fits your machine:

| Scenario                                                                                | Preview                                                        | Apply                                                |
| --------------------------------------------------------------------------------------- | -------------------------------------------------------------- | ---------------------------------------------------- |
| Git, Neovim, and tmux are installed. Set up Shell, Git, and app configs.                | `./install.sh --non-interactive --dry-run`                     | `./install.sh --non-interactive`                     |
| Tools are installed. Set up all app configs.                                            | `./install.sh --modules apps --dry-run`                        | `./install.sh --modules apps`                        |
| Tools are installed. Set up only Neovim and tmux.                                       | `./install.sh --modules nvim,tmux --dry-run`                   | `./install.sh --modules nvim,tmux`                   |
| Homebrew is ready. Install the core tools and set up the usual development environment. | `./install.sh --modules shell,git,apps,brew,plugins --dry-run` | `./install.sh --modules shell,git,apps,brew,plugins` |
| Set up every module, including optional packages and macOS preferences.                 | `./install.sh --modules all --dry-run`                         | `./install.sh --modules all`                         |

If you selected the Homebrew module, make sure `brew` is available first. Follow the official installation instructions and the shell setup printed by the installer, then run `brew --version`. [Homebrew installation](https://brew.sh/)

Check your deployment with the same module list. For example:

```sh
./bootstrap.sh check --modules shell,git,apps
```

## Neovim and tmux when the tools are already installed

```sh
git --version
nvim --version
tmux -V
./install.sh --modules nvim,tmux --dry-run
./install.sh --modules nvim,tmux
./bootstrap.sh check --modules nvim,tmux
```

The installer checks Git and the executable for each selected app. Selecting `tmux` alone requires Git and tmux. Selecting `nvim` alone requires Git and Neovim. With Homebrew already set up, you can use `./install.sh --modules brew,nvim,tmux` to install the entire core Brewfile before deploying the two configs. To install just one missing tool, use a targeted command such as `brew install neovim`.

### Install or update one app

```sh
./install.sh --modules nvim --dry-run
./install.sh --modules nvim
./install.sh --modules tmux
./bootstrap.sh check --modules nvim,tmux
./bootstrap.sh update --modules tmux --dry-run
./bootstrap.sh update --modules tmux
./bootstrap.sh update --modules nvim
```

`install` keeps an existing valid checkout. `update` clones a missing checkout or pulls an existing one with fast-forward only. A dry run checks for local changes without pulling. If Git reports local edits, review them with `git -C "$HOME/.config/nvim" status --short` or `git -C "$HOME/.config/tmux/.tmux" status --short` and commit or stash the edits before retrying. The editable tmux file is outside its upstream checkout.

| Configuration               | Installed location                                                  |
| --------------------------- | ------------------------------------------------------------------- |
| NvChad starter Git checkout | `~/.config/nvim`                                                    |
| Oh my tmux Git checkout     | `~/.config/tmux/.tmux`                                              |
| tmux entry point            | `~/.config/tmux/tmux.conf`, a link to `.tmux/.tmux.conf`            |
| Editable tmux settings      | `~/.config/tmux/tmux.conf.local`, copied from the upstream template |

Run `nvim` once to initialize NvChad plugins. You can edit NvChad options in `lua/options.lua`, key mappings in `lua/mappings.lua`, and the tmux customization file with these commands:

```sh
nvim
nvim "$HOME/.config/nvim/lua/options.lua"
nvim "$HOME/.config/nvim/lua/mappings.lua"
nvim "$HOME/.config/tmux/tmux.conf.local"
```

Run `tmux new-session -A -s main` to start or attach to a session. If a server is already running, reload its config with:

```sh
tmux source-file "$HOME/.config/tmux/tmux.conf"
```

To set up only these two applications manually, use the block below with unused configuration paths. An existing `~/.tmux.conf` takes precedence over the XDG configuration. The block stops if it finds one or if either destination already exists, including a dangling link. Use the conflict procedure below to migrate any existing setup.

```sh
(
  set -e
  for config_path in "$HOME/.config/nvim" "$HOME/.config/tmux" "$HOME/.tmux.conf"; do
    if [ -e "$config_path" ] || [ -L "$config_path" ]; then
      printf 'Existing configuration: %s\n' "$config_path" >&2
      exit 1
    fi
  done
  mkdir -p "$HOME/.config"
  git clone https://github.com/NvChad/starter "$HOME/.config/nvim"
  mkdir "$HOME/.config/tmux"
  git clone --single-branch https://github.com/gpakosz/.tmux.git "$HOME/.config/tmux/.tmux"
  ln -s .tmux/.tmux.conf "$HOME/.config/tmux/tmux.conf"
  cp "$HOME/.config/tmux/.tmux/.tmux.conf.local" "$HOME/.config/tmux/tmux.conf.local"
)
```

If you prefer to update the upstream checkouts with Git directly, run:

```sh
git -C "$HOME/.config/nvim" status --short
git -C "$HOME/.config/nvim" pull --ff-only
git -C "$HOME/.config/tmux/.tmux" status --short
git -C "$HOME/.config/tmux/.tmux" pull --ff-only
```

[NvChad starter](https://github.com/NvChad/starter) · [Oh my tmux installation](https://github.com/gpakosz/.tmux#installation)

## Select and customize modules

Pass a comma-separated list to `--modules`. The default install, update, check, backup, and uninstall selection is `shell,git,apps`.

| Module                                         | Contents                                                                           |
| ---------------------------------------------- | ---------------------------------------------------------------------------------- |
| `shell`                                        | Zsh startup files, shell modules, and both prompt configs                          |
| `git`                                          | Global Git config, global ignore rules, and optional local identity                |
| `apps`                                         | All six app modules below                                                          |
| `nvim`, `tmux`                                 | Independent upstream config checkouts                                              |
| `editorconfig`, `aria2`, `thefuck`, `adminrun` | Individual file or directory links                                                 |
| `brew`                                         | Core tools declared in `Brewfile`                                                  |
| `optional`                                     | Desktop apps, extra CLI tools, VS Code extensions, and `local/Brewfile.local` if present |
| `plugins`                                      | Oh My Zsh and its configured plugins, plus the Powerlevel10k theme when selected   |
| `macos`                                        | Current-user macOS 15 preferences listed in `scripts/macos-settings.tsv`           |

```sh
./install.sh --modules shell,plugins --prompt p10k --dry-run
./install.sh --modules shell,plugins --prompt p10k
./bootstrap.sh check --modules shell,plugins --prompt p10k
./install.sh --modules shell --prompt starship
./install.sh --modules optional --dry-run
./install.sh --modules optional
```

Examples of selecting individual configurations or updating plugins:

```sh
./install.sh --modules editorconfig,aria2
./bootstrap.sh update --modules thefuck
./bootstrap.sh check --modules adminrun
./bootstrap.sh update --modules plugins
```

`--prompt auto` is the default. It reuses an existing managed Powerlevel10k startup link when present, and otherwise selects Starship. Open a new terminal after changing the prompt.

### Local identity, tool paths, and software

The checkout's `local/` directory contains tracked `.example` templates. Save your edited configuration under the same name with the `.example` suffix removed, such as `local/gitconfig.local`. Git ignores the resulting private file. The commands below copy each template first so the tracked examples stay available. Keep personal values in the suffix-free files.

The Git and shell modules link `local/gitconfig.local` to `~/.gitconfig.local` and `local/zshrc.local` to `~/.zshrc.local` when the source files exist. Both prompts use the same Zsh override. The optional Homebrew stage reads `local/Brewfile.local` directly. Back up the files under `local/` privately if you want to move their contents to another machine. Deployment snapshots preserve the links.

If you already have a regular `~/.gitconfig.local`, copy it into `local/`, review the dry-run, then allow the installer to back up and replace the home file with a link.

```sh
cp -i "$HOME/.gitconfig.local" local/gitconfig.local
./install.sh --modules git --target .gitconfig.local --replace --dry-run
./install.sh --modules git --target .gitconfig.local --replace
```

```sh
cp -i local/gitconfig.local.example local/gitconfig.local
chmod 600 local/gitconfig.local
git config --file local/gitconfig.local user.name "Your Name"
git config --file local/gitconfig.local user.email "you@example.com"
./install.sh --modules git
git config --global --includes --get user.email
```

Git uses its usual editor selection, including `$VISUAL` and `$EDITOR`. To use a specific editor for Git, set it in your local config. For example, run one of these commands:

```sh
# Neovim
git config --file local/gitconfig.local core.editor nvim

# VS Code, with the code command installed
git config --file local/gitconfig.local core.editor "code --wait"
```

```sh
cp -i local/zshrc.local.example local/zshrc.local
nvim local/zshrc.local
./install.sh --modules shell
exec /bin/zsh -l
```

Interactive shells use English for command-line messages. To use Simplified Chinese instead, uncomment `export LC_MESSAGES=zh_CN.UTF-8` in `local/zshrc.local` and open a new terminal.

If the shell module is already installed and you add this file later, link it on its own with `./install.sh --modules shell --target .zshrc.local`.

For example, put these lines in `~/.zshrc.local` to turn off automatic `.nvmrc` switching and add a user tool directory when present:

```zsh
export NVM_AUTO_USE=0
[[ ! -d "$HOME/Developer/bin" ]] || path=("$HOME/Developer/bin" $path)
```

For personal Homebrew entries:

```sh
cp -i local/Brewfile.local.example local/Brewfile.local
nvim local/Brewfile.local
./install.sh --modules optional --dry-run
./install.sh --modules optional
```

To keep your tmux overrides here too, run these commands after installing the tmux module. The original file is kept alongside the link as a backup.

```sh
tmux_config="$HOME/.config/tmux/tmux.conf.local"
cp -i local/tmux.conf.local.example local/tmux.conf.local
${EDITOR:-vi} local/tmux.conf.local
[ -f local/tmux.conf.local ] && [ -f "$tmux_config" ] && [ ! -L "$tmux_config" ] &&
  [ ! -e "$tmux_config.backup" ] && [ ! -L "$tmux_config.backup" ] &&
  mv -i "$tmux_config" "$tmux_config.backup" &&
  ln -s "$PWD/local/tmux.conf.local" "$tmux_config"
```

GUI app casks default to `~/Applications` both in the installer and when running `brew install --cask` from the configured Zsh. The repository’s optional casks also require a checksum. Casks that run vendor installers can use vendor-defined destinations. These settings are declared in the optional group in `Brewfile` and work from any shell. For personal casks, customize the `cask_args` example in `local/Brewfile.local`. Review the optional list if it includes packages without a checksum.

Use Homebrew directly when you only want to upgrade one binary. Updating the tmux binary and updating its config are separate operations:

```sh
./install.sh --modules brew --dry-run
./install.sh --modules brew
brew upgrade tmux
```

For example, add `brew "mise"` to `local/Brewfile.local` to include mise. In an existing project, run `nvm use` from a directory with a `.nvmrc`, or `uv sync` from a Python project with a `pyproject.toml`. To install the optional thefuck tool with its compatible Python version, run `uv tool install --python 3.11 thefuck`. If you use aria2, set `on-download-complete` in your aria2 config to the absolute path of `$HOME/.config/aria2/on-complete.sh`.

## Update or migrate existing configuration

Update the checkout and reconcile the modules you use:

```sh
git status --short
git pull --ff-only
./bootstrap.sh update --modules shell,git,apps --dry-run
./bootstrap.sh update --modules shell,git,apps
./bootstrap.sh check --modules shell,git,apps
```

`update` reconciles the selected links, installs missing dependencies, and fast-forwards the selected app and plugin checkouts. For existing Homebrew packages, use the package-specific upgrade command above. For modules managed as links, the files in this dotfiles checkout take effect after you update the checkout.

A plain install stops on conflicting files, directories, external links, or dangling links. For example, to migrate an existing Neovim or tmux config:

```sh
./install.sh --modules nvim,tmux --replace --dry-run
./install.sh --modules nvim,tmux --replace
./bootstrap.sh check --modules nvim,tmux
```

Review the preview before applying. The installer saves conflicts, including a competing `~/.tmux.conf`, in a private snapshot and prints its ID. It also migrates known older links to the retired repository copies, even when they already dangle. If you need to use those links after restoring them, recover the old configuration from the corresponding Git revision.

## Backup, reset, restore, and uninstall

Use `backup` to save existing settings without removing them. It covers the same paths as `reset` for the selected modules, including supported local overrides and legacy Git and tmux files.

```sh
./bootstrap.sh backup --modules shell,git,apps,macos --dry-run
./bootstrap.sh backup --modules shell,git,apps,macos
ls "$HOME/.local/state/dotfiles"
```

To move old configuration aside before installing, use `reset.sh`. For example, reset app configs only:

```sh
./reset.sh --modules apps
./reset.sh --modules apps --apply
./install.sh --modules apps
```

For a full configuration reset, use `./reset.sh` for the preview and `./reset.sh --apply` to reset `shell,git,apps,macos`. Reset preserves installed Homebrew software. It includes the deployment paths, supported Home overrides and legacy Git or tmux files, and the listed macOS keys when `macos` is selected. Check the preview for the exact scope.

Use the snapshot ID printed by the operation. Replace the example below with your own ID:

```sh
snapshot_id=snapshot.ABCDEFGH
./bootstrap.sh restore "$snapshot_id" --dry-run
./bootstrap.sh restore "$snapshot_id"
```

To restore only tmux, run `./bootstrap.sh restore "$snapshot_id" --modules tmux`. When a backup replaces an existing checkout of the same app, the displaced checkout is saved under `files/.config/tmux/displaced` or `files/.config/nvim/displaced` in that snapshot. If you reset and then reinstall, restore the install snapshot first and the reset snapshot second. An explicit backup copies real files and directories and saves symlinks as symlinks. Save the checkout or its Git revision separately if you need the contents those links point to. Snapshots can contain private data.

To uninstall just the apps module:

```sh
./bootstrap.sh uninstall --modules apps --dry-run
./bootstrap.sh uninstall --modules apps
```

Uninstall removes links pointing to this checkout and snapshots app checkouts created by the installer. Use `restore` to recover previous files or macOS preferences.

## macOS preferences

```sh
./macos --dry-run
./macos
./bootstrap.sh check --modules macos
```

The `macos` wrapper runs `./bootstrap.sh install --modules macos`. Each preference change snapshots its previous value and type. Sign out and back in to check the effects. Restore the snapshot to recover earlier values. If a snapshot contains a key that has since been removed from the preference manifest, recovery reports that key, restores the supported keys, and exits with a nonzero status. The skipped record stays in the snapshot. [Preference keys and English comments](scripts/macos-settings.tsv)

## Repository layout

| Path                                              | Purpose                                                                              |
| ------------------------------------------------- | ------------------------------------------------------------------------------------ |
| `install.sh`, `bootstrap.sh`, `reset.sh`, `macos` | Deployment and recovery commands                                                     |
| `scripts/`                                        | Link mappings, Git-based app deployment, macOS preference handling, and verification |
| `Brewfile`, optional `local/Brewfile.local`             | Combined software inventory and machine-local additions                              |
| `zsh/`, `p10k/`, `git/`                           | Shell, prompt, and Git configuration                                                 |
| `config/`, `bin/local/`                           | Starship, aria2, thefuck, and the `adminrun` command                                 |
| `local/` | Tracked templates and Git-ignored private configuration |
| `tests/` | Isolated deployment tests |

## Troubleshooting and verification

- **Tools are missing:** run `command -v git nvim tmux` to inspect PATH. If you installed Homebrew in this shell, apply the shell setup printed by its installer and open a new terminal.
- **Custom config directories:** this repo uses `$HOME` for Zsh and `$HOME/.config` for app configs. Review `printf 'ZDOTDIR=%s\nXDG_CONFIG_HOME=%s\n' "${ZDOTDIR:-$HOME}" "${XDG_CONFIG_HOME:-$HOME/.config}"` before migrating. The installer refuses symlinked parent directories.
- **A deployment was forcibly interrupted:** inspect `ps -ax -o pid=,command= | grep '[b]ootstrap.sh'`. After confirming no deployment is running, remove an empty stale lock with `rmdir "$HOME/.local/state/dotfiles/lock"`.
- **Private files:** use local overrides and store credentials in Keychain or another protected location. Review old Git history if you shared an earlier full `defaults` export.

```sh
./bootstrap.sh --help
./reset.sh --help
./scripts/check.sh
ZSH_STARTUP_PROFILE=1 zsh -ic exit
```

`scripts/check.sh` checks syntax and runs deployment tests with a temporary Home and simulated software and preferences. It also runs ShellCheck when available. The repository uses the [MIT license](LICENSE) and takes its modular organization from [mathiasbynens/dotfiles](https://github.com/mathiasbynens/dotfiles).
