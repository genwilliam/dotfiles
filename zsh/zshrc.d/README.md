# Interactive Zsh modules

[English](README.md) · [简体中文](README-cn.md)

The login profile resolves Homebrew and user tool paths. Interactive non-login
shells source the same profile. The interactive entry point loads environment
defaults and local overrides, then Oh My Zsh if installed. Aliases, completion
styles and tool integration load afterward.

Use `ZSH_STARTUP_PROFILE=1 zsh -ic exit` to print module timings. NVM, mise
and thefuck load on demand. NVM also loads when a project’s `.nvmrc` requests
a version. Set `NVM_AUTO_USE=0` in `~/.zshrc.local` to opt out.
