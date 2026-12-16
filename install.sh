#!/bin/bash
set -e
repo=$(cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

case "${1:-}" in
  '') exec /bin/bash "$repo/scripts/interactive.sh" ;;
  --save-preferences) exec /bin/bash "$repo/scripts/interactive.sh" "$@" ;;
  --interactive)
    shift
    exec /bin/bash "$repo/scripts/interactive.sh" "$@"
    ;;
  --non-interactive)
    shift
    exec "$repo/bootstrap.sh" "$@"
    ;;
esac
if [[ -t 0 && -t 1 ]]; then
  case "${1:-}" in
    --dry-run|--replace|--prompt)
      # Explicit module or action arguments keep their scripted behavior.
      for arg in "$@"; do
        if [[ "$arg" == --modules ]]; then exec "$repo/bootstrap.sh" "$@"; fi
      done
      exec /bin/bash "$repo/scripts/interactive.sh" "$@"
      ;;
  esac
fi
exec "$repo/bootstrap.sh" "$@"
