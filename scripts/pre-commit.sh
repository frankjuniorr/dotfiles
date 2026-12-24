#!/usr/bin/env bash

ensure_plugin_on() {
  if command -v just >/dev/null 2>&1; then
    just plugin on
  else
    sed -i '/^# *stdout_callback = beautiful_output/s/^# *//' src/ansible.cfg
    echo "Plugin 'beautiful_output' ATIVADO via fallback (sed)."
  fi
}

run_lint() {
  echo "Running ansible-lint..."
  if ! scripts/lint.sh; then
    echo "pre-commit: commit blocked, fix the ansible-lint errors above." >&2
    exit 1
  fi
}

add_git_files() {
  FILES=$(git diff --cached --name-only --diff-filter=ACMR)
  if [ -n "$FILES" ]; then
    git add $FILES
  fi
}

ensure_scripts_executable() {
  chmod +x scripts/*.sh
  chmod +x bin/*
  chmod +x .git/hooks/pre-commit
  chmod +x src/roles/dotfiles/files/commands/*
}

ensure_scripts_executable
ensure_plugin_on
run_lint
add_git_files

exit 0
