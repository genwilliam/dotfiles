#!/bin/bash
set -eo pipefail
umask 077

language=en
localized() {
  if [[ "$language" == zh ]]; then printf '%s' "$1"; else printf '%s' "$2"; fi
}
notice() {
  printf '[dotfiles] %s\n' "$(localized "$1" "$2")" >&2
}
fail() { notice "$1" "$2"; exit 1; }

repo=$(cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
bootstrap="$repo/bootstrap.sh"
install_options=()
dry=0
save_preferences=
prompt=
while (( $# )); do
  case "$1" in
    --dry-run) dry=1; install_options+=("$1"); shift ;;
    --replace) install_options+=("$1"); shift ;;
    --save-preferences)
      [[ -n "${2:-}" ]] || fail '--save-preferences 需要文件路径' '--save-preferences requires a file path'
      save_preferences=$2
      shift 2
      ;;
    --prompt)
      case "${2:-}" in
        auto|starship|p10k) prompt=$2; shift 2 ;;
        *) fail '--prompt 需要 auto、starship 或 p10k' '--prompt requires auto, starship or p10k' ;;
      esac
      ;;
    -h|--help)
      printf '%s\n' 'Usage: ./install.sh [--dry-run] [--replace] [--prompt auto|starship|p10k] [--save-preferences FILE]'
      exit 0
      ;;
    *) fail "未知的交互参数：$1" "Unknown interactive option: $1" ;;
  esac
done

[[ -t 0 && -t 1 ]] || fail '交互安装需要终端' 'Interactive installation requires a terminal'
printf 'Setup language\n  1) 简体中文\n  2) English\n'
while :; do
  printf 'Select [2]: '
  IFS= read -r answer || exit 130
  case "$answer" in
    1) language=zh; break ;;
    ''|2) break ;;
    q|Q) exit 0 ;;
    *) printf 'Enter 1 or 2\n' ;;
  esac
done

if [[ -n "$save_preferences" ]]; then
  (( ! dry )) || fail '预览模式无法保存偏好文件。' 'Dry-run cannot save a preferences file.'
  [[ ! -e "$save_preferences" && ! -L "$save_preferences" ]] ||
    fail "偏好文件已存在：$save_preferences" "Preferences file already exists: $save_preferences"
  save_parent=$(dirname -- "$save_preferences")
  [[ -d "$save_parent" && -w "$save_parent" ]] ||
    fail "偏好文件的目录不可写：$save_parent" "Preferences directory is not writable: $save_parent"
fi

[[ "$(uname -s)" == Darwin ]] || fail '此安装器需要 macOS' 'macOS is required'
(( EUID != 0 )) || fail '请使用普通用户运行安装器' 'Run the installer as your own user'

# shellcheck source=scripts/installer-common.sh
source "$repo/scripts/installer-common.sh"

scratch=
keep_scratch=0
menu_open=0
cleanup_interactive() {
  if (( menu_open )); then printf '\033[?1049l'; fi
  if [[ -n "$scratch" ]] && (( ! keep_scratch )); then rm -rf -- "$scratch"; fi
}
trap cleanup_interactive EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

ensure_scratch() {
  if [[ -z "$scratch" ]]; then
    scratch=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-interactive.XXXXXXXX")
  fi
}

step_failed() {
  keep_scratch=1
  fail "操作失败，原始日志：$1" "Operation failed. Log: $1"
}

run_step() {
  local zh=$1 en=$2 output snapshot_id failed=0
  shift 2
  ensure_scratch
  output="$scratch/step.log"
  if (( dry )); then
    notice "正在预览$zh" "Previewing $en"
  else
    notice "正在执行$zh" "Applying $en"
  fi
  if ! "$@" >"$output" 2>&1; then failed=1; fi
  if (( dry )); then cat "$output"; fi
  while IFS= read -r snapshot_id; do
    notice "快照编号：$snapshot_id" "Snapshot ID: $snapshot_id"
    if (( failed )); then
      notice "预览恢复：./bootstrap.sh restore $snapshot_id --dry-run" \
             "Preview recovery: ./bootstrap.sh restore $snapshot_id --dry-run"
    fi
  done < <(sed -n 's/^\[dotfiles\] snapshot ID: \(snapshot\.[[:alnum:]][[:alnum:]]*\)$/\1/p' "$output")
  if (( failed )); then step_failed "$output"; fi
  notice "完成：$zh" "Done: $en"
}

choose_prompt() {
  local answer default=1
  if [[ -z "$prompt" || "$prompt" == auto ]]; then
    if link_matches "$HOME/.zshrc" p10k/zshrc; then default=2; fi
  fi
  if [[ -z "$prompt" ]]; then
    printf '\n%s\n' "$(localized '选择 Shell 提示符' 'Choose a Shell prompt')"
    printf '  1) Starship — %s\n' "$(localized '独立提示符，通过 CLI 工具运行' 'Standalone prompt powered by its CLI')"
    printf '  2) Powerlevel10k — %s\n' "$(localized 'Zsh 主题，安装 Shell 链接时会补齐 Oh My Zsh 和主题' 'Zsh theme; choosing the Shell links also installs Oh My Zsh and the theme')"
    while :; do
      printf '%s [%s]: ' "$(localized '选择提示符' 'Select prompt')" "$default"
      IFS= read -r answer || exit 130
      case "${answer:-$default}" in
        1) prompt=starship; break ;;
        2) prompt=p10k; break ;;
        q|Q) exit 0 ;;
        *) printf '%s\n' "$(localized '请输入 1 或 2，按 q 退出。' 'Enter 1 or 2, or press q to quit.')" ;;
      esac
    done
  elif [[ "$prompt" == auto ]]; then
    if (( default == 2 )); then prompt=p10k; else prompt=starship; fi
  fi
  install_options+=(--prompt "$prompt")
  notice "已选提示符：$prompt" "Selected prompt: $prompt"
}

select_items() {
  local title=$1 answer key first=0 cursor=0 index marker focus rows instructions position
  shift
  local -a choices=("$@") checked=()
  selected_items=()
  (( ${#choices[@]} )) || return 0

  printf '\n%s\n' "$title"
  printf '  %s\n' "${choices[@]}"
  printf '%s ' "$(localized '全选？[y = 全选，回车 = 多选，s = 跳过，q = 退出]' 'Select all? [y = all, Enter = choose, s = skip, q = quit]')"
  IFS= read -rsn1 answer || exit 130
  printf '\n'
  case "$answer" in
    y|Y) selected_items=("${choices[@]}"); return 0 ;;
    s|S) return 0 ;;
    q|Q) exit 0 ;;
  esac

  instructions=$(localized 'j/k 或方向键移动 | 空格切换 | 回车应用 | q 退出' 'j/k or arrows move | Space toggles | Enter applies | q quits')
  position=$(localized '第 %d / %d 项' 'Item %d of %d')
  rows=$(tput lines 2>/dev/null || :)
  if [[ ! "$rows" =~ ^[0-9]+$ ]] || (( rows < 6 )); then rows=16; fi
  rows=$(( rows - 4 ))
  menu_open=1
  printf '\033[?1049h'
  while :; do
    if (( cursor < first )); then first=$cursor; fi
    if (( cursor >= first + rows )); then first=$(( cursor - rows + 1 )); fi
    printf '\033[H\033[2J%s\n%s\n\n' "$title" "$instructions"
    for ((index=first; index<first+rows && index<${#choices[@]}; index++)); do
      focus=' '
      marker='[ ]'
      if (( index == cursor )); then focus='>'; fi
      if [[ ${checked[index]:-0} == 1 ]]; then marker='[x]'; fi
      printf '%s %s %s\n' "$focus" "$marker" "${choices[index]}"
    done
    # shellcheck disable=SC2059
    printf "\n$position" "$((cursor + 1))" "${#choices[@]}"
    IFS= read -rsn1 key || exit 130
    if [[ "$key" == $'\e' ]]; then
      IFS= read -rsn2 -t 1 key || continue
      case "$key" in
        '[A'|'OA') key=k ;;
        '[B'|'OB') key=j ;;
        *) continue ;;
      esac
    fi
    case "$key" in
      j) if (( cursor + 1 < ${#choices[@]} )); then cursor=$((cursor + 1)); fi ;;
      k) if (( cursor > 0 )); then cursor=$((cursor - 1)); fi ;;
      ' ') checked[cursor]=$((1 - ${checked[cursor]:-0})) ;;
      '') break ;;
      q|Q) exit 0 ;;
    esac
  done
  printf '\033[?1049l'
  menu_open=0
  for index in "${!choices[@]}"; do
    if [[ ${checked[index]:-0} == 1 ]]; then selected_items+=("${choices[index]}"); fi
  done
  return 0
}

package_stage() {
  local kind=$1 zh=$2 en=$3 inventory entry
  local -a choices=()
  ensure_scratch
  inventory=$(/usr/bin/ruby "$repo/scripts/bundle-selection.rb" list "$kind" "$repo" 2>"$scratch/inventory.log") ||
    step_failed "$scratch/inventory.log"
  while IFS= read -r entry; do
    if [[ -n "$entry" ]]; then choices+=("$entry"); fi
  done <<< "$inventory"
  select_items "$(localized "$zh" "$en")" "${choices[@]}"
  (( ${#selected_items[@]} )) || return 0
  if (( dry )); then
    notice "将安装：${selected_items[*]}" "Would install: ${selected_items[*]}"
    return 0
  fi
  if ! find_brew; then
    fail '安装这些软件需要 Homebrew。请先访问 https://brew.sh/ 安装，或跳过软件阶段。' \
         'The selected packages require Homebrew. Install it from https://brew.sh/ or skip the package stage.'
  fi
  export PATH="${brew_bin%/*}:$PATH"
  /usr/bin/ruby "$repo/scripts/bundle-selection.rb" render "$kind" "$repo" "${selected_items[@]}" \
    > "$scratch/Brewfile" 2>"$scratch/inventory.log" || step_failed "$scratch/inventory.log"
  run_step "$zh" "$en" env HOMEBREW_NO_AUTO_UPDATE=1 \
    "HOMEBREW_CASK_OPTS=--appdir=~/Applications${HOMEBREW_CASK_OPTS:+ $HOMEBREW_CASK_OPTS}" \
    "$brew_bin" bundle install --no-upgrade --file="$scratch/Brewfile"
}

apply_preference_selection() {
  [[ -s "$scratch/preferences.tsv" ]] || return 0
  run_step 'macOS 偏好' 'macOS preferences' "$bootstrap" install --modules macos \
    --preferences "$scratch/preferences.tsv" "${install_options[@]}"
  if [[ -n "$save_preferences" ]]; then
    if ! (set -C; cat "$scratch/preferences.tsv" > "$save_preferences"); then
      keep_scratch=1
      fail "无法保存偏好到 $save_preferences。选择文件保留在 $scratch/preferences.tsv" \
           "Could not save preferences to $save_preferences. Selections retained at $scratch/preferences.tsv"
    fi
    notice "偏好选择已保存：$save_preferences" "Saved preference selections: $save_preferences"
  fi
}

preferences_stage() {
  local answer group domain key type value en_title zh_title en_preset zh_preset alternatives
  local option option_value en_label zh_label en_system zh_system system_value number total current=0
  local suffix
  local -a values=() labels=() variants=() option_types=() keys=()
  printf '\n%s\n' "$(localized 'macOS 偏好' 'macOS preferences')"
  while :; do
    printf '%s ' "$(localized '应用所有项目预设？y 应用全部，n 或回车逐项选择，s 跳过：' 'Apply all dotfiles presets? y to apply all, n or Enter to choose individually, s to skip:')"
    IFS= read -r answer || exit 130
    case "$answer" in
      y|Y)
        ensure_scratch
        awk -F'|' '!/^#/ && NF >= 5 { print $1 "|" $2 "|" $3 "|" $4 "|" $5 }' \
          "$repo/scripts/macos-settings.tsv" > "$scratch/preferences.tsv"
        apply_preference_selection
        return
        ;;
      n|N|'') break ;;
      s|S) return 0 ;;
    esac
  done
  ensure_scratch
  : > "$scratch/preferences.tsv"
  total=$(awk -F'|' '!/^#/ && NF >= 5 { n++ } END { print n+0 }' "$repo/scripts/macos-settings.tsv")
  while IFS='|' read -r -u 3 group domain key type value en_title zh_title en_preset zh_preset alternatives en_system zh_system system_value; do
    [[ -n "$group" && "$group" != \#* ]] || continue
    current=$((current + 1))
    printf '\n[%d/%d] %s\n' "$current" "$total" "$(localized "$zh_title" "$en_title")"
    keys=(1 y)
    values=('' "$value")
    option_types=(absent "$type")
    labels=("$(localized "${zh_system:-由 macOS 接管此项} (系统默认)" "${en_system:-Let macOS manage this setting} (system default)")"
            "$(localized "$zh_preset (项目默认)" "$en_preset (dotfiles preset)")")
    if [[ -n "$system_value" && "$system_value" == "$value" ]]; then
      printf '  1 / y) %s\n' "$(localized "$zh_preset (系统默认 / 项目默认)" "$en_preset (system default / dotfiles preset)")"
    else
      printf '  1) %s\n  y) %s\n' "${labels[0]}" "${labels[1]}"
    fi
    variants=()
    IFS='~' read -r -a variants <<< "$alternatives"
    for option in "${variants[@]}"; do
      [[ -n "$option" ]] || continue
      IFS=';' read -r option_value en_label zh_label <<< "$option"
      [[ "$option_value" != "$value" && "$option_value" != "$system_value" ]] || continue
      values+=("$option_value")
      option_types+=("$type")
      keys+=("${#labels[@]}")
      labels+=("$(localized "$zh_label" "$en_label")")
    done
    for number in "${!labels[@]}"; do
      (( number >= 2 )) || continue
      printf '  %s) %s\n' "${keys[number]}" "${labels[number]}"
    done

    while :; do
      if (( ${#labels[@]} > 10 )); then
        printf '%s ' "$(localized '输入编号并回车，y 使用项目预设，s 或直接回车跳过：' 'Type the number and press Enter, y for the dotfiles preset, s or Enter alone to skip:')"
      else
        printf '%s ' "$(localized '选择编号，y 使用项目预设，s 或回车跳过：' 'Select a number, y for the dotfiles preset, s or Enter to skip:')"
      fi
      IFS= read -rsn1 answer || exit 130
      if (( ${#labels[@]} > 10 )) && [[ "$answer" == [0-9] ]]; then
        printf '%s' "$answer"
        IFS= read -r suffix || exit 130
        answer+="$suffix"
      else
        printf '\n'
      fi
      case "$answer" in s|S|'') break ;; Y) answer=y ;; esac
      for number in "${!labels[@]}"; do
        [[ "$answer" == "${keys[number]}" ]] || continue
        printf '%s|%s|%s|%s|%s\n' "$group" "$domain" "$key" "${option_types[number]}" "${values[number]}" >> "$scratch/preferences.tsv"
        notice "已选择：${labels[number]}" "Selected: ${labels[number]}"
        break 2
      done
      printf '%s\n' "$(localized '请输入列表中的按键。' 'Enter a key from the list.')"
    done
  done 3< "$repo/scripts/macos-settings.tsv"
  apply_preference_selection
}

choose_prompt
package_stage brew 'CLI 工具（Homebrew Formula）' 'CLI tools (Homebrew formulae)'
package_stage cask '应用程序（Homebrew Cask）' 'Applications (Homebrew Casks)'

action=install
modules=shell,git,editorconfig,aria2,thefuck,adminrun
prompt_source=zsh/zshrc
sources=() targets=() target_modules=() link_choices=() target_args=()
link_modules=
setup_p10k=0
map_links
for index in "${!targets[@]}"; do
  if [[ -e "$repo/${sources[index]}" ]]; then link_choices+=("${targets[index]}"); fi
done
notice '选择 .zshrc 时，也会部署登录设置、交互模块和所选提示符的配置。' \
       'Selecting .zshrc also deploys the login profile, interactive modules, and the chosen prompt configuration.'
select_items "$(localized '配置链接（相对于个人文件夹）' 'Configuration links (relative to your home directory)')" "${link_choices[@]}"
for item in "${selected_items[@]}"; do
  target_args+=(--target "$item")
  for index in "${!targets[@]}"; do
    [[ "$item" == "${targets[index]}" ]] || continue
    module="${target_modules[index]}"
    if [[ ",$link_modules," != *",$module,"* ]]; then
      link_modules="${link_modules:+$link_modules,}$module"
    fi
    break
  done
  if [[ "$item" == .zshrc ]]; then
    target_args+=(--target .zprofile --target .zshrc.d)
    if [[ "$prompt" == p10k ]]; then
      target_args+=(--target .p10k.zsh)
      setup_p10k=1
    else
      target_args+=(--target .config/starship.toml)
      if (( ! dry )) && ! type -P starship >/dev/null; then
        notice '未找到 Starship。终端暂用普通提示符，可从 CLI 清单安装 Starship。' \
               'Starship is missing. The shell will use a basic prompt until Starship is installed from the CLI list.'
      fi
    fi
  fi
done
if (( ${#target_args[@]} )); then
  run_step '配置链接' 'configuration links' "$bootstrap" install --modules "$link_modules" "${target_args[@]}" "${install_options[@]}"
fi

select_items "$(localized 'Git 仓库' 'Git checkouts')" 'nvim' 'tmux'
if (( ${#selected_items[@]} )); then
  app_modules=$(IFS=,; printf '%s' "${selected_items[*]}")
  run_step 'Git 仓库' 'Git checkouts' "$bootstrap" install --modules "$app_modules" "${install_options[@]}"
fi

package_stage vscode 'Visual Studio Code 扩展' 'Visual Studio Code extensions'
if (( setup_p10k )); then
  run_step 'Powerlevel10k 主题及其 Shell 插件' 'Powerlevel10k theme and Shell plugins' \
    "$bootstrap" install --modules plugins "${install_options[@]}"
else
  select_items "$(localized 'Shell 插件' 'Shell plugins')" "$(localized 'Oh My Zsh 及其配置的插件' 'Oh My Zsh and its configured plugins')"
  if (( ${#selected_items[@]} )); then
    run_step 'Shell 插件' 'Shell plugins' "$bootstrap" install --modules plugins "${install_options[@]}"
  fi
fi

preferences_stage
notice '安装向导已完成。' 'Setup complete.'
