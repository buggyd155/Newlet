#!/bin/bash
set -euo pipefail
if [[ $# -ne 1 ]]; then
  echo '用法：scripts/install.sh /路径/Newlet.app' >&2
  exit 2
fi
exec /usr/bin/python3 "$(dirname "$0")/manage-app.py" install "$1"
