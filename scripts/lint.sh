#!/usr/bin/env bash
# Runs ansible-lint over the whole repo (config: .ansible-lint).
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

if ! command -v ansible-lint >/dev/null 2>&1; then
  echo "lint: ansible-lint not found. Install it with: bin/dotfiles system-base" >&2
  exit 1
fi

# ansible-lint resolves "{{ playbook_dir }}" against the file being linted unless
# told otherwise, and then fails to find the shared snippets in roles/common.
export ANSIBLE_PLAYBOOK_DIR="$PWD/src"

exec ansible-lint -q "$@"
