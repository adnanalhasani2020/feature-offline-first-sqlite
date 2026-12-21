#!/bin/sh
# Install the two SDK packages from the same immutable fork revision.
set -eu
dest=${1:?"Pass an absolute path to a new virtual environment"}
case "$dest" in /*) ;; *) echo "Pass an absolute path" >&2; exit 2 ;; esac
if [ -e "$dest" ]; then echo "Choose a new directory for the agent" >&2; exit 2; fi
pin=625267d41d0f0f319512c97b6a3acf8fd80daf48
src=$(mktemp -d)
trap 'rm -rf -- "$src"' EXIT
git init -q "$src"
git -C "$src" remote add origin https://github.com/adnanalhasani2020/pydantic-ai.git
git -C "$src" sparse-checkout set --cone pydantic_ai_slim pydantic_graph
git -C "$src" fetch --quiet --filter=blob:none --depth=1 origin "$pin"
git -C "$src" checkout -q --detach FETCH_HEAD
test "$(git -C "$src" rev-parse HEAD)" = "$pin"
python3 -m venv "$dest"
"$dest/bin/python" -m pip install --disable-pip-version-check "$src/pydantic_graph" "$src/pydantic_ai_slim[openai]" httpx==0.28.1
"$dest/bin/python" -m pip check
"$dest/bin/python" "$(dirname "$0")/test_sdk.py"
