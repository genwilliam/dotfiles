read_preference() {
  local result raw
  current_type=absent
  current_value=
  if result=$(LC_ALL=C defaults read-type "$1" "$2" 2>&1); then
    case "$result" in
      'Type is boolean') current_type=bool ;;
      'Type is integer') current_type=int ;;
      'Type is string') current_type=string ;;
      *) fail "unsupported existing preference type: $1 $2 ($result)" ;;
    esac
  else
    case "$result" in
      *'does not exist'*) return 0 ;;
      *) fail "could not read preference type: $1 $2 ($result)" ;;
    esac
  fi

  # Preserve trailing newlines in string values with a sentinel.
  raw=$(LC_ALL=C defaults read "$1" "$2" && printf '.') ||
    fail "could not read preference: $1 $2"
  raw=${raw%.}
  current_value=${raw%$'\n'}
  if [[ "$current_type" == bool ]]; then
    case "$current_value" in
      1|true|YES) current_value=true ;;
      0|false|NO) current_value=false ;;
      *) fail "invalid boolean preference: $1 $2" ;;
    esac
  fi
}

validate_preferences_file() {
  awk -F'|' '
    FNR == NR && $0 !~ /^#/ && NF >= 5 {
      id = $2 SUBSEP $3
      group[id] = $1
      type[id] = $4
      allowed[id SUBSEP $5] = 1
      count = split($10, options, "~")
      for (i = 1; i <= count; i++) {
        split(options[i], option, ";")
        if (option[1] != "") allowed[id SUBSEP option[1]] = 1
      }
      next
    }
    FNR == NR || /^#/ || /^[[:space:]]*$/ { next }
    {
      id = $2 SUBSEP $3
      valid = NF == 5 && (id in type) && $1 == group[id] && !seen[id]++
      if ($4 == "absent") valid = valid && $5 == ""
      else {
        valid = valid && $4 == type[id]
        if ($4 == "bool") valid = valid && $5 ~ /^(true|false)$/
        else valid = valid && ((id SUBSEP $5) in allowed)
      }
      if (!valid) {
        print "invalid preference selection at line " FNR > "/dev/stderr"
        failed = 1
      }
    }
    END { exit failed }
  ' "$repo/scripts/macos-settings.tsv" "$preferences_file"
}

plan_preferences() {
  pref_groups=() pref_domains=() pref_keys=() pref_types=() pref_values=()
  prior_types=() prior_values=()
  unrestored_preferences=0
  [[ ",$modules," == *,macos,* && "$action" != uninstall ]] || return 0
  if [[ "$action" == restore && ! -d "$snapshot/preferences" ]]; then return 0; fi
  [[ "$(sw_vers -productVersion)" == 15.* ]] || fail "macos module targets macOS 15"
  local manifest="$repo/scripts/macos-settings.tsv"
  if [[ -n "$preferences_file" ]]; then
    [[ -f "$preferences_file" && -r "$preferences_file" ]] || fail "unreadable preference selection: $preferences_file"
    validate_preferences_file || fail "invalid macOS preference selection"
    manifest="$preferences_file"
  fi
  local group domain key type value record expected ready rel
  local listed='|'
  while IFS='|' read -r group domain key type value _ || [[ -n "$group" ]]; do
    [[ -n "$group" && "$group" != \#* ]] || continue
    if [[ "$action" == reset ]]; then
      type=absent
      value=
    fi
    if [[ "$action" == restore ]]; then
      listed+="$domain/$key|"
      record="$snapshot/preferences/$domain/$key"
      # Only complete records are eligible for restoration.
      [[ -f "$record/ready" && ! -f "$record/restored" ]] || continue
      IFS= read -r type < "$record/type"
      case "$type" in absent|bool|int|string) ;; *) fail "invalid saved preference type" ;; esac
      value=$(cat "$record/value" && printf '.') || fail "incomplete saved preference"
      value=${value%.}
    fi
    if [[ "$action" == install ]] && (( dry )); then
      current_type=preview
      current_value=
    else
      read_preference "$domain" "$key"
    fi
    if [[ "$action" == check ]]; then
      if [[ "$current_type" != "$type" || "$current_value" != "$value" ]]; then
        log "preference differs: $domain $key"
        problems=1
      fi
      continue
    fi
    if [[ "$action" == restore && -f "$record/expected-type" ]]; then
      IFS= read -r expected < "$record/expected-type"
      if [[ "$current_type" != "$type" || "$current_value" != "$value" ]]; then
        [[ "$current_type" == "$expected" && "$current_value" == "$(cat "$record/expected-value")" ]] ||
          fail "preference changed since snapshot: $domain $key"
      fi
    fi
    if [[ "$action" == install || "$action" == reset ]] &&
        [[ "$current_type" == "$type" && "$current_value" == "$value" ]]; then
      continue
    fi
    pref_groups+=("$group")
    pref_domains+=("$domain")
    pref_keys+=("$key")
    pref_types+=("$type")
    pref_values+=("$value")
    prior_types+=("$current_type")
    prior_values+=("$current_value")
  done < "$manifest"
  if [[ "$action" == restore ]]; then
    for ready in "$snapshot"/preferences/*/*/ready; do
      [[ -f "$ready" && ! -f "${ready%/*}/restored" ]] || continue
      rel=${ready#"$snapshot/preferences/"}
      rel=${rel%/ready}
      if [[ "$listed" != *"|$rel|"* ]]; then
        log "cannot restore preference missing from current manifest: $rel"
        unrestored_preferences=1
      fi
    done
  fi
  return 0
}

apply_preferences() {
  local index domain key type value record
  for index in "${!pref_keys[@]}"; do
    domain=${pref_domains[index]}
    key=${pref_keys[index]}
    type=${pref_types[index]}
    value=${pref_values[index]}
    if (( dry )) && [[ "$action" == install ]]; then
      if [[ "$type" == absent ]]; then
        log "clear preference override [${pref_groups[index]}] $domain $key (system default)"
      else
        log "set preference [${pref_groups[index]}] $domain $key ($type) = $value"
      fi
      continue
    fi
    log "$action preference [${pref_groups[index]}] $domain $key ($type)"
    (( ! dry )) || continue

    # Recheck before committing to avoid clobbering a concurrent UI edit.
    read_preference "$domain" "$key"
    [[ "$current_type" == "${prior_types[index]}" && "$current_value" == "${prior_values[index]}" ]] ||
      fail "preference changed during operation: $domain $key"
    ensure_snapshot
    record="$snapshot/preferences/$domain/$key"
    if [[ "$action" != restore ]]; then
      mkdir -p "$record"
      printf '%s\n' "$current_type" > "$record/type"
      printf '%s' "$current_value" > "$record/value"
      if [[ "$action" == install || "$action" == reset ]]; then
        printf '%s\n' "$type" > "$record/expected-type"
        printf '%s' "$value" > "$record/expected-value"
      fi
      : > "$record/ready"
    fi

    if [[ "$action" != backup && ( "$current_type" != "$type" || "$current_value" != "$value" ) ]]; then
      if [[ "$type" == absent ]]; then
        defaults delete "$domain" "$key"
      else
        defaults write "$domain" "$key" "-$type" "$value"
      fi
    fi
    if [[ "$action" == restore ]]; then : > "$record/restored"; fi
  done
  return 0
}
