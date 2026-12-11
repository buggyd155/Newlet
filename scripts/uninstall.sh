#!/bin/bash
set -euo pipefail
if [[ $# -ne 0 ]]; then
  echo '用法：scripts/uninstall.sh' >&2
  exit 2
fi
exec /usr/bin/python3 "$(dirname "$0")/manage-app.py" uninstall
