#!/bin/bash
# Compatibility entry point. See bootstrap.sh --help for current options.
exec "$(dirname -- "${BASH_SOURCE[0]}")/bootstrap.sh" "$@"
