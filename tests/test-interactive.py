#!/usr/bin/env python3
"""Exercise the archive installer in a real pseudo-terminal with fake installers."""

import errno
import os
from pathlib import Path
import pty
import select
import shutil
import subprocess
import tempfile
import time
import unittest


ROOT = Path(__file__).resolve().parent.parent


class Terminal:
    def __init__(self, command, env):
        self.master, slave = pty.openpty()
        try:
            self.process = subprocess.Popen(
                command, env=env, stdin=slave, stdout=slave, stderr=slave
            )
        finally:
            os.close(slave)
        self.output = b""
        self.offset = 0

    def read(self, timeout):
        ready, _, _ = select.select([self.master], [], [], timeout)
        if not ready:
            return False
        try:
            chunk = os.read(self.master, 65536)
        except OSError as err:
            if err.errno != errno.EIO:
                raise
            return False
        if not chunk:
            return False
        self.output += chunk
        return True

    def expect(self, text):
        target = text.encode()
        deadline = time.monotonic() + 12
        while True:
            found = self.output.find(target, self.offset)
            if found >= 0:
                self.offset = found + len(target)
                return
            remaining = deadline - time.monotonic()
            if remaining <= 0 or not self.read(remaining):
                raise AssertionError(f"Missing {text!r}\n{self.output.decode(errors='replace')}")

    def send(self, keys):
        os.write(self.master, keys)

    def finish(self, status=0):
        deadline = time.monotonic() + 12
        while self.process.poll() is None and time.monotonic() < deadline:
            self.read(0.1)
        while self.read(0):
            pass
        if self.process.poll() != status:
            raise AssertionError(
                f"Unexpected exit status {self.process.poll()}\n{self.output.decode(errors='replace')}"
            )

    def close(self):
        if self.process.poll() is None:
            self.process.kill()
            self.process.wait()
        os.close(self.master)


class InteractiveInstall(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.fixture = Path(temp.name).resolve()
        self.repo = self.fixture / "downloaded archive"
        self.repo.mkdir()
        self.env = os.environ.copy()
        self.home = self.fixture / "home"
        self.home.mkdir()
        mock = self.fixture / "mock"
        mock.mkdir()
        self.calls = self.fixture / "calls"
        self.env.update(
            HOME=str(self.home),
            PATH=f"{mock}:/usr/bin:/bin:/usr/sbin:/sbin",
            TERM="xterm",
            DOTFILES_TEST_CALLS=str(self.calls),
        )
        self.env.pop("ZDOTDIR", None)
        for name in (
            "install.sh", "bootstrap.sh", "scripts", "Brewfile",
            "zsh", "p10k", "git", "config", "bin", "editorconfig"
        ):
            src = ROOT / name
            if src.is_dir():
                shutil.copytree(src, self.repo / name)
            else:
                shutil.copy2(src, self.repo / name)
        for name, body in {
            "brew": """set -e
[[ "$1 $2 $3" == 'bundle install --no-upgrade' ]]
[[ ! -e "$HOME/.zshrc" ]]
printf 'brew stage\n' >> "$DOTFILES_TEST_CALLS"
cat "${4#--file=}" >> "$DOTFILES_TEST_CALLS"
""",
            "git": """set -e
if [[ "$1" == config ]]; then exec /usr/bin/git "$@"; fi
[[ "$1" == clone && -L "$HOME/.zshrc" ]]
printf 'git stage\n' >> "$DOTFILES_TEST_CALLS"
dest=${@: -1}
remote=${@: -2:1}
mkdir -p "$dest/.git"
case "$remote" in
    */gpakosz/.tmux.git) : > "$dest/.tmux.conf"; : > "$dest/.tmux.conf.local" ;;
    */ohmyzsh.git) : > "$dest/oh-my-zsh.sh" ;;
    */powerlevel10k.git) : > "$dest/powerlevel10k.zsh-theme" ;;
    */zsh-you-should-use.git) : > "$dest/you-should-use.plugin.zsh" ;;
    */zsh-autosuggestions.git) : > "$dest/zsh-autosuggestions.plugin.zsh" ;;
    */fast-syntax-highlighting.git) : > "$dest/fast-syntax-highlighting.plugin.zsh" ;;
    *) exit 1 ;;
esac
printf '[remote "origin"]\nurl = %s\n' "$remote" > "$dest/.git/config"
""",
            "defaults": """
case "$1" in
  read-type|read)
    if [[ "$3" == ShowPathbar ]]; then
      if [[ "$1" == read-type ]]; then printf 'Type is boolean\n'; else printf '1\n'; fi
    elif [[ "$3" == orientation ]]; then
      if [[ "$1" == read-type ]]; then printf 'Type is string\n'; else printf 'left\n'; fi
    else
      printf 'The domain/default pair does not exist\n' >&2
      exit 1
    fi
    ;;
  write|delete) printf 'defaults %s\n' "$*" >> "$DOTFILES_TEST_CALLS" ;;
  *) exit 1 ;;
esac
""",
            "starship": "exit 0\n",
            "tmux": "exit 0\n",
            "sw_vers": "printf '15.7.3\\n'\n",
        }.items():
            executable = mock / name
            executable.write_text("#!/bin/bash\n" + body)
            executable.chmod(0o755)

    def start(self, *args):
        terminal = Terminal([str(self.repo / "install.sh"), *args], self.env)
        self.addCleanup(terminal.close)
        return terminal

    def open_english(self, terminal):
        terminal.expect("Setup language")
        terminal.expect("Select [2]:")
        terminal.send(b"\r")
        terminal.expect("Choose a Shell prompt")
        terminal.expect("Select prompt [1]:")
        terminal.send(b"\r")

    def skip_english_preferences(self, terminal):
        terminal.expect("macOS preferences")
        terminal.expect("s to skip")
        terminal.send(b"s\r")

    def test_archive_keyboard_selection_and_stage_order(self):
        terminal = self.start()
        self.open_english(terminal)
        terminal.expect("CLI tools")
        terminal.expect("  zoxide")
        terminal.expect("Select all?")
        terminal.send(b"n\x1b[B j k ")
        terminal.expect("[x] fzf")
        terminal.send(b"\r")

        terminal.expect("Applications")
        terminal.expect("Select all?")
        terminal.send(b"n ")
        terminal.expect("[x] activitywatch")
        terminal.send(b"\r")

        terminal.expect("Configuration links")
        terminal.expect("Select all?")
        terminal.send(b"n" + b"j" * 5 + b" ")
        terminal.expect("[x] .zshrc")
        terminal.send(b"\r")

        terminal.expect("Git checkouts")
        terminal.expect("Select all?")
        terminal.send(b"n\x1b[B\x1b[A\x1b[B ")
        terminal.expect("[x] tmux")
        terminal.send(b"\r")

        for title in ("Visual Studio Code extensions", "Shell plugins"):
            terminal.expect(title)
            terminal.expect("Select all?")
            terminal.send(b"s")
        self.skip_english_preferences(terminal)
        terminal.expect("Setup complete.")
        terminal.finish()

        calls = self.calls.read_text().splitlines()
        self.assertEqual(calls[:3], ["brew stage", 'brew "fzf", {}', "brew stage"])
        self.assertIn('cask "activitywatch"', calls[3])
        self.assertIn(':"require-sha"=>true', calls[3])
        self.assertEqual(calls[4:], ["git stage"])
        for name in (".zshrc", ".zprofile", ".zshrc.d"):
            self.assertTrue((self.home / name).is_symlink(), name)
        self.assertFalse((self.home / ".zshenv").exists())
        self.assertTrue((self.home / ".config/tmux/tmux.conf").is_symlink())
        self.assertFalse((self.home / ".config/nvim").exists())

    def test_interactive_dry_run_select_all(self):
        # A Git checkout uses the wizard by default, including dry-run.
        (self.repo / ".git").mkdir()
        existing = self.home / ".gitconfig"
        existing.write_text("original config\n")
        terminal = self.start("--dry-run", "--replace")
        self.open_english(terminal)
        for title in ("CLI tools", "Applications", "Configuration links", "Git checkouts"):
            terminal.expect(title)
            terminal.expect("Select all?")
            terminal.send(b"y")
        terminal.expect(f"clone https://github.com/NvChad/starter -> {self.home}/.config/nvim")
        for title in ("Visual Studio Code extensions", "Shell plugins"):
            terminal.expect(title)
            terminal.expect("Select all?")
            terminal.send(b"s")
        terminal.expect("y to apply all")
        terminal.send(b"n\r")
        terminal.expect("Select a number")
        terminal.send(b"1")
        terminal.expect("Select a number")
        terminal.send(b"y")
        count = sum(
            bool(line.strip()) and not line.startswith("#")
            for line in (self.repo / "scripts/macos-settings.tsv").read_text().splitlines()
        )
        terminal.send(b"s" * (count - 2))
        terminal.expect("clear preference override [Finder] com.apple.finder ShowPathbar (system default)")
        terminal.expect("set preference [Finder] com.apple.finder FXPreferredViewStyle (string) = icnv")
        terminal.expect("Setup complete.")
        terminal.finish()
        self.assertIn(f"link {self.home}/.gitconfig -> {self.repo}/git/gitconfig".encode(), terminal.output)
        self.assertIn(f"move existing path to snapshot: {existing}".encode(), terminal.output)
        self.assertFalse(self.calls.exists())
        self.assertEqual(list(self.home.iterdir()), [existing])
        self.assertEqual(existing.read_text(), "original config\n")
        self.assertFalse(existing.is_symlink())

    def test_failed_link_reports_snapshot_for_recovery(self):
        existing = self.home / ".gitconfig"
        existing.write_text("original config\n")
        fake_ln = self.fixture / "mock/ln"
        fake_ln.write_text(
            '#!/bin/bash\n'
            'if [[ "${@: -1}" == "$HOME/.gitconfig" ]]; then exit 1; fi\n'
            'exec /bin/ln "$@"\n'
        )
        fake_ln.chmod(0o755)

        self.env["TMPDIR"] = str(self.fixture)
        terminal = self.start("--replace")
        self.open_english(terminal)
        for title in ("CLI tools", "Applications"):
            terminal.expect(title)
            terminal.expect("Select all?")
            terminal.send(b"s")
        terminal.expect("Configuration links")
        terminal.expect("Select all?")
        terminal.send(b"y")
        terminal.expect("Snapshot ID: snapshot.")
        terminal.expect("Preview recovery: ./bootstrap.sh restore snapshot.")
        terminal.expect("Operation failed. Log:")
        terminal.finish(status=1)
        self.assertFalse(existing.exists())

        snapshots = list((self.home / ".local/state/dotfiles").glob("snapshot.*"))
        self.assertEqual(len(snapshots), 1)
        self.assertIn(f"restore {snapshots[0].name} --dry-run".encode(), terminal.output)
        subprocess.run([str(self.repo / "bootstrap.sh"), "restore", snapshots[0].name],
                       env=self.env, check=True, capture_output=True)
        self.assertEqual(existing.read_text(), "original config\n")

    def test_git_only_selection_with_custom_zdotdir(self):
        self.env["ZDOTDIR"] = str(self.home / "custom-zsh")
        terminal = self.start()
        self.open_english(terminal)
        for title in ("CLI tools", "Applications"):
            terminal.expect(title)
            terminal.expect("Select all?")
            terminal.send(b"s")
        terminal.expect("Configuration links")
        terminal.expect("Select all?")
        terminal.send(b"n" + b"j" * 8 + b" ")
        terminal.expect("[x] .gitconfig")
        terminal.send(b"\r")
        for title in (
            "Git checkouts", "Visual Studio Code extensions", "Shell plugins"
        ):
            terminal.expect(title)
            terminal.expect("Select all?")
            terminal.send(b"s")
        self.skip_english_preferences(terminal)
        terminal.expect("Setup complete.")
        terminal.finish()
        self.assertTrue((self.home / ".gitconfig").is_symlink())
        self.assertFalse((self.home / ".zshrc").exists())
        self.assertFalse(self.calls.exists())

    def test_chinese_p10k_and_individual_macos_options(self):
        (self.repo / ".git").mkdir()
        saved = self.fixture / "selected preferences.tsv"
        terminal = self.start("--save-preferences", str(saved))
        terminal.expect("Setup language")
        terminal.expect("Select [2]:")
        terminal.send(b"1\r")
        terminal.expect("选择 Shell 提示符")
        terminal.expect("选择提示符 [1]:")
        terminal.send(b"2\r")
        for title in ("CLI 工具", "应用程序"):
            terminal.expect(title)
            terminal.expect("全选？")
            terminal.send(b"s")
        terminal.expect("配置链接")
        terminal.expect("全选？")
        terminal.send(b"n" + b"j" * 5 + b" ")
        terminal.expect("[x] .zshrc")
        terminal.send(b"\r")
        for title in ("Git 仓库", "Visual Studio Code 扩展"):
            terminal.expect(title)
            terminal.expect("全选？")
            terminal.send(b"s")
        terminal.expect("完成：Powerlevel10k 主题及其 Shell 插件")
        terminal.expect("macOS 偏好")
        terminal.expect("y 应用全部")
        terminal.send(b"\r")
        terminal.expect("1) 隐藏路径栏 (系统默认)")
        terminal.expect("y) 在窗口底部显示路径栏 (项目默认)")
        terminal.expect("选择编号")
        terminal.send(b"1")
        terminal.expect("已选择：隐藏路径栏 (系统默认)")
        terminal.expect("1 / y) 图标视图 (系统默认 / 项目默认)")
        terminal.expect("2) 列表视图")
        terminal.expect("3) 分栏视图")
        terminal.expect("选择编号")
        terminal.send(b"3")
        terminal.expect("访达搜索范围")
        terminal.expect("选择编号")
        terminal.send(b"\r")
        terminal.expect("按名称排序的顺序")
        count = sum(
            bool(line.strip()) and not line.startswith("#")
            for line in (self.repo / "scripts/macos-settings.tsv").read_text().splitlines()
        )
        terminal.send(b"s" * 7)
        terminal.expect("1 / y) 屏幕底部 (系统默认 / 项目默认)")
        terminal.expect("3) 屏幕右侧")
        terminal.expect("选择编号")
        terminal.send(b"y")
        terminal.expect("已选择：屏幕底部 (项目默认)")
        terminal.send(b"s" * (count - 11))
        terminal.expect("安装向导已完成。")
        terminal.finish()
        self.assertEqual(saved.read_text().splitlines(), [
            "Finder|com.apple.finder|ShowPathbar|absent|",
            "Finder|com.apple.finder|FXPreferredViewStyle|string|clmv",
            "Dock|com.apple.dock|orientation|string|bottom",
        ])
        self.assertEqual(saved.stat().st_mode & 0o777, 0o600)
        self.assertNotIn(b"Select all?", terminal.output)
        self.assertNotIn(b"Setup complete.", terminal.output)
        self.assertEqual((self.home / ".zshrc").resolve(), self.repo / "p10k/zshrc")
        self.assertTrue((self.home / ".p10k.zsh").is_symlink())
        self.assertTrue((self.home / ".oh-my-zsh/custom/themes/powerlevel10k/powerlevel10k.zsh-theme").exists())
        preference_calls = [
            call for call in self.calls.read_text().splitlines() if call.startswith("defaults ")
        ]
        self.assertEqual(preference_calls, [
            "defaults delete com.apple.finder ShowPathbar",
            "defaults write com.apple.finder FXPreferredViewStyle -string clmv",
            "defaults write com.apple.dock orientation -string bottom",
        ])

    def open_macos_preferences(self, terminal):
        self.open_english(terminal)
        for title in ("CLI tools", "Applications", "Configuration links",
                      "Git checkouts", "Visual Studio Code extensions", "Shell plugins"):
            terminal.expect(title)
            terminal.expect("Select all?")
            terminal.send(b"s")
        terminal.expect("macOS preferences")
        terminal.expect("y to apply all")

    def test_apply_all_macos_presets(self):
        terminal = self.start()
        self.open_macos_preferences(terminal)
        terminal.send(b"y\r")
        terminal.expect("Setup complete.")
        terminal.finish()
        calls = self.calls.read_text().splitlines()
        self.assertIn("defaults write com.apple.finder FXPreferredViewStyle -string icnv", calls)
        self.assertIn("defaults write com.apple.dock orientation -string bottom", calls)
        self.assertIn("defaults write com.apple.menuextra.clock ShowDayOfWeek -bool true", calls)

    def test_existing_preference_file_is_kept(self):
        saved = self.fixture / "selected preferences.tsv"
        saved.write_text("original selection\n")
        terminal = self.start("--save-preferences", str(saved))
        terminal.expect("Select [2]:")
        terminal.send(b"\r")
        terminal.expect("Preferences file already exists:")
        terminal.finish(status=1)
        self.assertEqual(saved.read_text(), "original selection\n")
        self.assertFalse(self.calls.exists())

    def test_multi_digit_preference_and_invalid_choice(self):
        manifest = self.repo / "scripts/macos-settings.tsv"
        lines = manifest.read_text().splitlines()
        index = next(i for i, line in enumerate(lines) if "|ShowPathbar|" in line)
        fields = lines[index].split("|")
        fields[2:5] = ["TestMenuSize", "int", "0"]
        fields[9] = "~".join(f"{n};Value {n};值 {n}" for n in range(1, 10))
        fields[10:13] = ["", "", ""]
        lines[index] = "|".join(fields)
        manifest.write_text("\n".join(lines) + "\n")

        terminal = self.start()
        self.open_macos_preferences(terminal)
        terminal.send(b"n\r")
        terminal.expect("10) Value 9")
        terminal.expect("Type the number and press Enter")
        terminal.send(b"q")
        terminal.expect("Enter a key from the list.")
        terminal.expect("Type the number and press Enter")
        terminal.send(b"99\r")
        terminal.expect("Enter a key from the list.")
        terminal.expect("Type the number and press Enter")
        terminal.send(b"10\r")
        terminal.expect("Selected: Value 9")
        remaining = sum(bool(line.strip()) and not line.startswith("#") for line in lines) - 1
        terminal.send(b"s" * remaining)
        terminal.expect("Setup complete.")
        terminal.finish()
        self.assertIn("defaults write com.apple.finder TestMenuSize -int 9",
                      self.calls.read_text().splitlines())

    def test_no_argument_execution_requires_a_terminal(self):
        result = subprocess.run(
            [str(self.repo / "install.sh")], env=self.env,
            stdin=subprocess.DEVNULL, capture_output=True, text=True
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("requires a terminal", result.stderr)
        self.assertFalse(self.calls.exists())

    def test_archive_with_no_terminal_uses_noninteractive_mode(self):
        result = subprocess.run(
            [str(self.repo / "install.sh"), "--modules", "editorconfig", "--dry-run"],
            env=self.env, stdin=subprocess.DEVNULL, capture_output=True, text=True
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn(".editorconfig", result.stderr)
        self.assertNotIn("Select all?", result.stdout)


if __name__ == "__main__":
    unittest.main()
