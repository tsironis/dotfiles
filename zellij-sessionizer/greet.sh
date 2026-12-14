#!/usr/bin/env bash
# Shown once when zellij-sessionizer creates a brand-new session for a project
# directory (see greeting-layout.kdl). Prints a pointer to the tool registry,
# then hands off to a normal interactive shell.
set -uo pipefail

echo
echo "Tip: run 'tools-registry list' to see managed CLI tools."
echo

exec "${SHELL:-/bin/zsh}" -l
