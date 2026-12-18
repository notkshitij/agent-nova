#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p .build/jarvis/home
cd .build/jarvis
export UV_CACHE_DIR="$PWD/cache" UV_PYTHON_INSTALL_DIR="$PWD/python" UV_SYSTEM_CERTS=true
if [[ ! -x tools/bin/uv ]]; then
  python3 -m pip install --target tools uv==0.14.0
fi
[[ -x .venv/bin/python ]] || ./tools/bin/uv venv --python 3.12 .venv
./tools/bin/uv pip install --python .venv/bin/python openjarvis==1.0.4
./tools/bin/uv pip check --python .venv/bin/python
