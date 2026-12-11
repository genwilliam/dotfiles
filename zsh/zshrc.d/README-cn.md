# Zsh 交互配置

[English](README.md) · [简体中文](README-cn.md)

登录配置负责发现 Homebrew 和用户工具路径。交互式非登录 Shell 也使用此配置。
交互入口依次加载环境变量、本机覆盖、已安装的 Oh My Zsh、别名、补全和工具集成。

运行 `ZSH_STARTUP_PROFILE=1 zsh -ic exit` 查看模块耗时。
NVM、mise 和 thefuck 延迟加载。切换到含 `.nvmrc` 的项目也会加载 NVM，
可在 `~/.zshrc.local` 设置 `NVM_AUTO_USE=0` 关闭自动切换。
