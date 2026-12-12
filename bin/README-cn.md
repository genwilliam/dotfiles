# 个人命令

[English](README.md) · [简体中文](README-cn.md)

`apps` 模块将 `local/adminrun` 链接到 `~/.local/bin`。在仓库根目录运行
`./bootstrap.sh check --modules apps` 检查链接。新增命令时请编辑
`scripts/installer-common.sh` 的显式映射。

`adminrun <命令> [参数...]` 通过 macOS 管理员授权对话框执行命令。
如程序不在管理员 Shell 的 PATH 中，请传入可执行文件的绝对路径。
