# Personal commands

[English](README.md) · [简体中文](README-cn.md)

The `apps` module links `local/adminrun` into `~/.local/bin`. Use
`./bootstrap.sh check --modules apps` from the repository root to verify
the link. Add future commands to the explicit mapping in `scripts/installer-common.sh`.

`adminrun <command> [args...]` forwards the arguments through the macOS
administrator prompt. Use an absolute executable path for a program outside
the administrator shell's PATH.
