#!/bin/bash
# Preview or reset user configuration before deploying this checkout.
exec "$(dirname -- "${BASH_SOURCE[0]}")/bootstrap.sh" reset "$@"
