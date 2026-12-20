#!/usr/bin/env bash
# Forced SSH command: the CI key cannot open an interactive shell.
set -Eeuo pipefail

readonly request_regex='^deploy ([0-9a-f]{40})$'
request="${SSH_ORIGINAL_COMMAND:-}"

if [[ ! "$request" =~ $request_regex ]]; then
    printf 'Only "deploy <40-character-main-commit-sha>" is permitted.\n' >&2
    exit 2
fi

exec /usr/bin/sudo -n /usr/local/sbin/dft-ci-deploy "${BASH_REMATCH[1]}"
