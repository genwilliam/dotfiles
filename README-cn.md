# macOS dotfiles

[English](README.md) · [简体中文](README-cn.md)

适用于 Apple Silicon 的个人开发环境，已在搭载 macOS 15.7.3 的 Mac 上测试。部署脚本使用系统 Bash，交互终端使用 Zsh。配置涵盖 Go、uv、NVM、mise、Starship、Powerlevel10k、NvChad 和 Oh my tmux。

## 交互安装

在终端进入解压目录或 Git 工作副本：

```sh
./install.sh
```

先选择简体中文或英文，再选择 Starship 或 Powerlevel10k。全新安装默认选 Starship。安装器随后依序询问 CLI、Cask、配置链接、Neovim 和 tmux 仓库。随后还会分别询问是否设置 VS Code 扩展、Shell 插件和 macOS 偏好。每个阶段会先显示完整清单，再询问是否全选。

| 按键                   | 操作                                         |
| ---------------------- | -------------------------------------------- |
| 询问全选时按 `y`       | 执行当前清单中的全部项目                     |
| 询问全选时按回车或 `n` | 打开多选菜单                                 |
| `j` / `k` 或 ↓ / ↑     | 移动到上一项或下一项                         |
| 空格                   | 勾选或取消高亮项目                           |
| 多选菜单中按回车       | 执行已勾选项目。如果没有勾选，则跳过本阶段。 |
| 询问全选时按 `s`       | 跳过本阶段                                   |
| `q`                    | 退出安装。之前已完成的阶段仍然有效。         |

例如，在 CLI 阶段按回车进入多选，用方向键找到 `fzf` 和 `neovim`，分别按空格勾选，再按回车安装。安装完成后，才会显示 Cask 清单。选择 `.zshrc` 时会同时部署 `.zprofile`、`.zshrc.d` 和所选提示符的配置。选择 Powerlevel10k 并部署 `.zshrc` 时，安装器也会部署 Oh My Zsh 和主题。克隆阶段可只选 `nvim` 或 `tmux`。

CLI、Cask 和 VS Code 扩展由 Homebrew 安装。如果还没有 Homebrew，请先安装，或跳过这些阶段。软件选项来自合并后的 `Brewfile` 和可选的机器本地清单 `local/Brewfile.local`，勾选 Cask 时会保留原清单里的安装参数。Homebrew 也会安装所选软件需要的依赖。[Homebrew 安装说明](https://brew.sh/)

进入 macOS 偏好阶段后，按 `y` 应用全部项目预设，按 `n` 或回车逐项选择，按 `s` 跳过整个阶段。逐项选择时，按 `1` 清除显式覆盖并恢复 macOS 默认值，按 `y` 写入项目预设，按 `s` 或回车跳过该项。其他备选值从 `2` 起动态编号。已知系统默认与项目预设相同时，两个按键合并显示在同一行。出现编号 `10` 时，输入完整编号后按回车。逐项选择会在该阶段结束后统一应用。

也可以预览交互安装、审阅冲突替换，或显式使用非交互模式：

```sh
./install.sh --dry-run
./install.sh --replace --dry-run
./install.sh --replace
./install.sh --non-interactive --dry-run
```

在终端运行 `./install.sh` 默认进入向导，压缩包和 Git 工作副本都适用。显式操作或 `--modules` 仍可用于脚本自动化。向导的提示和摘要使用所选语言；系统授权对话框由 macOS 本地化，底层工具的原始错误会写入日志。如果解压后脚本缺少执行权限，可在解压目录运行 `bash install.sh`。

交互式预览会显示计划创建的链接、克隆的 Git 仓库、移入快照的文件，以及将写入的 macOS 偏好值或要清除的覆盖项。交互提示使用所选语言，部署明细与命令行安装器一致。

应用 macOS 偏好时，可以指定一个新文件保存选择。之后可用同一份文件检查或预览重装。跳过的偏好不会写入文件。对于选择了系统默认的项目，检查会确认显式覆盖已清除。

```sh
./install.sh --save-preferences local/macos-preferences.tsv
./bootstrap.sh check --modules macos --preferences local/macos-preferences.tsv
./install.sh --modules macos --preferences local/macos-preferences.tsv --dry-run
```

直接运行 `check --modules macos` 会与仓库预设比较。保存选项需要实际应用配置，并保留目标路径中的已有文件。

若某个安装阶段失败，向导会显示日志路径。该阶段已创建快照时，也会显示快照编号和恢复预览命令。

## 从这里开始

全新的 Mac 可以先装命令行工具。已经装好 Command Line Tools 时，从 `git clone` 开始。已有仓库时，直接执行 `cd "$HOME/dotfiles"`，或者替换成你的仓库路径。建议以后固定使用该路径，因为部署的链接指向这里。

```sh
xcode-select --install
```

安装完成后，执行：

```sh
git clone https://github.com/genwilliam/dotfiles.git "$HOME/dotfiles"
cd "$HOME/dotfiles"
./install.sh --help
```

按你的情况选一组命令，先预览再执行：

| 场景                                                   | 预览                                                           | 执行                                                 |
| ------------------------------------------------------ | -------------------------------------------------------------- | ---------------------------------------------------- |
| Git、Neovim 和 tmux 已安装，需要配置 Shell、Git 和应用 | `./install.sh --non-interactive --dry-run`                     | `./install.sh --non-interactive`                     |
| 工具齐全，需要配置所有应用                             | `./install.sh --modules apps --dry-run`                        | `./install.sh --modules apps`                        |
| 工具齐全，只配置 Neovim 和 tmux                        | `./install.sh --modules nvim,tmux --dry-run`                   | `./install.sh --modules nvim,tmux`                   |
| Homebrew 已就绪，需要安装基础工具并搭建日常开发环境    | `./install.sh --modules shell,git,apps,brew,plugins --dry-run` | `./install.sh --modules shell,git,apps,brew,plugins` |
| 需要部署全部模块，包括可选软件和 macOS 偏好            | `./install.sh --modules all --dry-run`                         | `./install.sh --modules all`                         |

选择了 Homebrew 模块时，请先确认 `brew` 可用。按官方步骤安装，执行安装器打印的 Shell 初始化命令，再运行 `brew --version` 确认。[Homebrew 安装说明](https://brew.sh/)

部署完成后，用相同的模块列表检查。例如：

```sh
./bootstrap.sh check --modules shell,git,apps
```

## 工具已安装时配置 Neovim 和 tmux

```sh
git --version
nvim --version
tmux -V
./install.sh --modules nvim,tmux --dry-run
./install.sh --modules nvim,tmux
./bootstrap.sh check --modules nvim,tmux
```

安装器只检查所选应用所需的工具。只选 `tmux` 时需要 Git 和 tmux，只选 `nvim` 时需要 Git 和 Neovim。Homebrew 已就绪时，`./install.sh --modules brew,nvim,tmux` 会先安装整个基础 Brewfile，再部署这两项配置。如果只缺某个程序，可单独安装，例如 `brew install neovim`。

### 单独安装或更新某个应用

```sh
./install.sh --modules nvim --dry-run
./install.sh --modules nvim
./install.sh --modules tmux
./bootstrap.sh check --modules nvim,tmux
./bootstrap.sh update --modules tmux --dry-run
./bootstrap.sh update --modules tmux
./bootstrap.sh update --modules nvim
```

`install` 会保留已有的有效工作副本。`update` 会克隆缺失的仓库，或以仅快进方式更新已有仓库。预览会检查本地改动，但不会拉取远程更新。如果提示有本地改动，可用 `git -C "$HOME/.config/nvim" status --short` 或 `git -C "$HOME/.config/tmux/.tmux" status --short` 查看，提交或暂存改动后再试。tmux 的自定义文件位于上游仓库目录之外。

| 配置                        | 安装位置                                              |
| --------------------------- | ----------------------------------------------------- |
| NvChad starter Git 工作副本 | `~/.config/nvim`                                      |
| Oh my tmux Git 工作副本     | `~/.config/tmux/.tmux`                                |
| tmux 入口                   | `~/.config/tmux/tmux.conf`，链接到 `.tmux/.tmux.conf` |
| tmux 自定义配置             | `~/.config/tmux/tmux.conf.local`，从上游模板复制      |

首次运行 `nvim` 会初始化 NvChad 插件。之后可在 `lua/options.lua` 调整 Neovim 选项，在 `lua/mappings.lua` 修改快捷键，也可以直接编辑 tmux 的本机配置：

```sh
nvim
nvim "$HOME/.config/nvim/lua/options.lua"
nvim "$HOME/.config/nvim/lua/mappings.lua"
nvim "$HOME/.config/tmux/tmux.conf.local"
```

使用 `tmux new-session -A -s main` 启动或附加到会话。如果 tmux 服务已经在运行，可以重新加载配置：

```sh
tmux source-file "$HOME/.config/tmux/tmux.conf"
```

如果只想手动配置这两个应用，可以在目标路径空闲时运行下面这组命令。旧的 `~/.tmux.conf` 会优先于 XDG 配置。如果存在这个旧文件，或任一目标路径已存在，即使是悬空链接，这组命令也会停止。需要迁移已有配置时，按后面的冲突处理步骤操作。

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

如果想直接用 Git 更新上游配置，可以运行：

```sh
git -C "$HOME/.config/nvim" status --short
git -C "$HOME/.config/nvim" pull --ff-only
git -C "$HOME/.config/tmux/.tmux" status --short
git -C "$HOME/.config/tmux/.tmux" pull --ff-only
```

[NvChad starter](https://github.com/NvChad/starter) · [Oh my tmux 安装说明](https://github.com/gpakosz/.tmux#installation)

## 按需选择和调整模块

`--modules` 接受逗号分隔的模块名。安装、更新、检查、备份和卸载的默认模块是 `shell,git,apps`。

| 模块                                           | 内容                                                            |
| ---------------------------------------------- | --------------------------------------------------------------- |
| `shell`                                        | Zsh 启动文件、交互配置和两套提示符配置                          |
| `git`                                          | 全局 Git 配置、全局忽略规则和可选的本机身份                     |
| `apps`                                         | 下列六个应用模块的组合                                          |
| `nvim`、`tmux`                                 | 可独立部署的上游配置仓库                                        |
| `editorconfig`、`aria2`、`thefuck`、`adminrun` | 可独立部署的配置文件、目录或命令链接                            |
| `brew`                                         | `Brewfile` 声明的基础工具                                       |
| `optional`                                     | 桌面应用、额外 CLI、VS Code 扩展，以及存在时的 `local/Brewfile.local` |
| `plugins`                                      | Oh My Zsh 及其插件，选择 Powerlevel10k 时也安装主题             |
| `macos`                                        | `scripts/macos-settings.tsv` 中列出的当前用户 macOS 15 偏好     |

```sh
./install.sh --modules shell,plugins --prompt p10k --dry-run
./install.sh --modules shell,plugins --prompt p10k
./bootstrap.sh check --modules shell,plugins --prompt p10k
./install.sh --modules shell --prompt starship
./install.sh --modules optional --dry-run
./install.sh --modules optional
```

只部署指定配置，或更新插件的示例：

```sh
./install.sh --modules editorconfig,aria2
./bootstrap.sh update --modules thefuck
./bootstrap.sh check --modules adminrun
./bootstrap.sh update --modules plugins
```

默认提示符选项是 `--prompt auto`。已有受管 Powerlevel10k 启动链接时会继续使用，否则选用 Starship。切换后重新打开一个终端。

### 设置本机身份、工具路径和软件清单

仓库的 `local/` 目录包含随仓库分发的 `.example` 模板。将编辑后的配置保存为去掉 `.example` 后缀的同名文件，例如 `local/gitconfig.local`。Git 会忽略生成的私人文件。下面的命令先复制模板再编辑，方便保留原始模板。请只在去掉后缀的文件中填写个人信息。

Git 和 Shell 模块会在源文件存在时，把 `local/gitconfig.local` 和 `local/zshrc.local` 分别链接到 `~/.gitconfig.local` 和 `~/.zshrc.local`。两个 Shell 提示符共用同一份覆盖文件。Homebrew 可选阶段直接读取 `local/Brewfile.local`。如需换机，单独备份 `local/` 中的文件内容。部署快照保留这些符号链接。

如果已有普通文件 `~/.gitconfig.local`，先复制到 `local/`，再预览并允许安装器备份原文件、创建链接。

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

Git 沿用自己的编辑器选择规则，包括 `$VISUAL` 和 `$EDITOR`。如果想给 Git 单独指定编辑器，可以写入本机配置。例如，任选下面一条命令：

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

交互式终端默认使用英文命令行消息。要改用简体中文，在 `local/zshrc.local` 中取消 `export LC_MESSAGES=zh_CN.UTF-8` 的注释，再打开新终端。

如果 Shell 模块已经安装，之后才新增此文件，可以单独运行 `./install.sh --modules shell --target .zshrc.local` 创建链接。

例如，在 `~/.zshrc.local` 添加以下两行，关闭基于 `.nvmrc` 的自动切换，并在目录存在时将个人工具加入 PATH：

```zsh
export NVM_AUTO_USE=0
[[ ! -d "$HOME/Developer/bin" ]] || path=("$HOME/Developer/bin" $path)
```

要配置个人 Homebrew 清单：

```sh
cp -i local/Brewfile.local.example local/Brewfile.local
nvim local/Brewfile.local
./install.sh --modules optional --dry-run
./install.sh --modules optional
```

如果也想把 tmux 的个人设置保存在这里，安装 tmux 模块后运行以下命令。原文件会作为备份留在链接旁边。

```sh
tmux_config="$HOME/.config/tmux/tmux.conf.local"
cp -i local/tmux.conf.local.example local/tmux.conf.local
${EDITOR:-vi} local/tmux.conf.local
[ -f local/tmux.conf.local ] && [ -f "$tmux_config" ] && [ ! -L "$tmux_config" ] &&
  [ ! -e "$tmux_config.backup" ] && [ ! -L "$tmux_config.backup" ] &&
  mv -i "$tmux_config" "$tmux_config.backup" &&
  ln -s "$PWD/local/tmux.conf.local" "$tmux_config"
```

通过安装器或本仓库配置过的 Zsh 运行 `brew install --cask` 时，GUI 应用默认安装到 `~/Applications`。仓库自带的可选 cask 还要求校验和。使用厂商安装程序的 cask 可能采用厂商指定的位置。这些设置由 `Brewfile` 的可选分组声明，从不同 Shell 运行时同样生效。个人 cask 可参考 `local/Brewfile.local` 中的 `cask_args` 示例调整。如果某个可选软件没有校验和，请审阅可选清单。

只升级一个可执行程序时，可以直接用 Homebrew。升级 tmux 程序与更新 tmux 配置是两个独立操作：

```sh
./install.sh --modules brew --dry-run
./install.sh --modules brew
brew upgrade tmux
```

例如，在 `local/Brewfile.local` 添加 `brew "mise"` 安装 mise。在有 `.nvmrc` 的项目目录运行 `nvm use`，在有 `pyproject.toml` 的 Python 项目目录运行 `uv sync`。需要 thefuck 时，可运行 `uv tool install --python 3.11 thefuck` 安装兼容版本。在 aria2 配置中，将 `on-download-complete` 设为 `$HOME/.config/aria2/on-complete.sh` 展开后的绝对路径，即可启用回调。

## 更新或迁移现有配置

先更新仓库，再部署你使用的模块：

```sh
git status --short
git pull --ff-only
./bootstrap.sh update --modules shell,git,apps --dry-run
./bootstrap.sh update --modules shell,git,apps
./bootstrap.sh check --modules shell,git,apps
```

`update` 会校正所选模块的链接、补齐缺失的依赖，并以仅快进方式更新所选应用和插件仓库。已安装的 Homebrew 软件可按上面的命令逐个升级。链接型模块会使用当前 dotfiles 仓库内的文件，因此更新这个仓库后，链接指向的配置也会随之生效。

普通安装遇到已有文件、目录、外部链接或悬空链接时会报告冲突。例如，要迁移现有 Neovim 或 tmux 配置：

```sh
./install.sh --modules nvim,tmux --replace --dry-run
./install.sh --modules nvim,tmux --replace
./bootstrap.sh check --modules nvim,tmux
```

先审阅预览再执行。安装器会将冲突对象移入私有快照并打印 ID，其中也包括优先加载的旧 `~/.tmux.conf`。指向仓库旧配置目录的链接即使已失效，也会自动迁移。若要在恢复旧链接后继续使用它，需从对应的 Git 版本取回旧配置文件。

## 备份、重置、恢复和卸载

使用 `backup` 保存现有设置，同时保留原路径。相同模块的备份和重置使用同一份路径清单，包括支持的本机覆盖文件及旧 Git、tmux 配置。

```sh
./bootstrap.sh backup --modules shell,git,apps,macos --dry-run
./bootstrap.sh backup --modules shell,git,apps,macos
ls "$HOME/.local/state/dotfiles"
```

如果想先移走旧配置再部署，使用 `reset.sh`。例如，只重置应用配置：

```sh
./reset.sh --modules apps
./reset.sh --modules apps --apply
./install.sh --modules apps
```

要重置所有受支持的配置，用 `./reset.sh` 预览，再用 `./reset.sh --apply` 重置 `shell,git,apps,macos`。已安装的 Homebrew 软件会保留。重置范围包括部署路径、支持的 Home 目录覆盖文件、旧 Git 或 tmux 配置，以及选择 `macos` 时清单中的系统偏好键。具体范围以预览为准。

恢复时，请把下面示例中的 ID 替换为实际操作打印的快照 ID：

```sh
snapshot_id=snapshot.ABCDEFGH
./bootstrap.sh restore "$snapshot_id" --dry-run
./bootstrap.sh restore "$snapshot_id"
```

只恢复 tmux 时，执行 `./bootstrap.sh restore "$snapshot_id" --modules tmux`。如果恢复的备份会替换现有的同类应用工作副本，原位置的工作副本会被保存在该快照的 `files/.config/tmux/displaced` 或 `files/.config/nvim/displaced` 下。如果先重置再重装，先恢复安装快照，再恢复重置快照。显式备份会复制实际文件和目录，符号链接则按链接保存。要保留链接指向的内容，请另行保留仓库或对应的 Git 版本。快照可能包含私人数据。

仅卸载应用模块：

```sh
./bootstrap.sh uninstall --modules apps --dry-run
./bootstrap.sh uninstall --modules apps
```

卸载只处理仍指向当前仓库的链接，并将安装器创建的应用工作副本移入快照。恢复原文件或 macOS 偏好请使用 `restore`。

## macOS 偏好

```sh
./macos --dry-run
./macos
./bootstrap.sh check --modules macos
```

`macos` 是 `./bootstrap.sh install --modules macos` 的快捷入口。修改前会保存偏好的旧值及类型。执行后可以注销并重新登录查看效果。要撤回设置，恢复对应快照即可。如果快照包含已从偏好清单移除的键，恢复命令会报告该键、恢复仍支持的设置，并返回非零状态。跳过的记录会留在快照里。[偏好键及英文效果注释](scripts/macos-settings.tsv)

## 仓库目录

| 路径                                              | 用途                                          |
| ------------------------------------------------- | --------------------------------------------- |
| `install.sh`、`bootstrap.sh`、`reset.sh`、`macos` | 部署与恢复命令                                |
| `scripts/`                                        | 链接映射、应用 Git 克隆、macOS 偏好管理和检查 |
| `Brewfile`、可选的 `local/Brewfile.local`               | 合并的软件清单和本机扩展项                    |
| `zsh/`、`p10k/`、`git/`                           | Shell、提示符和 Git 配置                      |
| `config/`、`bin/local/`                           | Starship、aria2、thefuck 和 `adminrun` 命令   |
| `local/` | 随仓库分发的模板和由 Git 忽略的私人配置 |
| `tests/` | 隔离部署测试 |

## 排查与验证

- **命令缺失**：运行 `command -v git nvim tmux` 检查 PATH。如果刚安装 Homebrew，先执行其安装器显示的 Shell 初始化命令，再打开新终端。
- **使用自定义配置目录**：本仓库在 `$HOME` 部署 Zsh 文件，在 `$HOME/.config` 部署应用。迁移前可运行 `printf 'ZDOTDIR=%s\nXDG_CONFIG_HOME=%s\n' "${ZDOTDIR:-$HOME}" "${XDG_CONFIG_HOME:-$HOME/.config}"` 查看当前路径。安装器会拒绝父目录是符号链接的目标。
- **部署中断**：运行 `ps -ax -o pid=,command= | grep '[b]ootstrap.sh'` 检查进程。确认没有部署进程后，可运行 `rmdir "$HOME/.local/state/dotfiles/lock"` 清除残留的空锁目录。
- **私密文件**：使用本机覆盖文件，把凭据存放在钥匙串或其他受保护的位置。如果曾共享早期版本的完整 `defaults` 导出，请检查旧 Git 历史。

```sh
./bootstrap.sh --help
./reset.sh --help
./scripts/check.sh
ZSH_STARTUP_PROFILE=1 zsh -ic exit
```

`scripts/check.sh` 会检查语法，并用临时 Home、模拟软件安装和模拟偏好读写验证部署。系统已有 ShellCheck 时也会执行静态分析。本仓库使用 [MIT 许可](LICENSE)，模块划分参考 [mathiasbynens/dotfiles](https://github.com/mathiasbynens/dotfiles)。
