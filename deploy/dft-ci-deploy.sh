#!/usr/bin/env bash
# Root-owned, fixed deployment entrypoint. GitHub cannot replace this script.
set -Eeuo pipefail
umask 027

die() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

[[ "$EUID" -eq 0 ]] || die "Must run as root."
[[ "$#" -eq 1 && "$1" =~ ^[0-9a-f]{40}$ ]] || die "Expected exactly one 40-character commit SHA."
readonly REQUESTED_SHA="$1"
readonly SOURCE_DIR="/var/lib/dft-ci/source"
readonly REMOTE="https://github.com/AllesVollRalfen/dacia-freunde-thueringen.git"

[[ -d "$SOURCE_DIR/.git" ]] || die "Missing isolated Git checkout: $SOURCE_DIR"
[[ -x /usr/local/sbin/dft-ci-release ]] || die "Missing installed trusted release script."

exec 9>/run/lock/dft-ci-deploy.lock
flock -n 9 || die "Another GitHub Actions deployment is already running."

origin="$(runuser -u dft-ci -- git -C "$SOURCE_DIR" remote get-url origin)"
[[ "$origin" == "$REMOTE" ]] || die "Unexpected Git origin; refusing deployment."

printf 'Fetching latest main from %s...\n' "$REMOTE"
runuser -u dft-ci -- git -C "$SOURCE_DIR" fetch --no-tags --force --depth=1 origin refs/heads/main
fetched_sha="$(runuser -u dft-ci -- git -C "$SOURCE_DIR" rev-parse --verify 'FETCH_HEAD^{commit}')"
[[ "$REQUESTED_SHA" == "$fetched_sha" ]] || die "The selected workflow commit is no longer the latest origin/main. Start a new workflow on main."

runuser -u dft-ci -- git -C "$SOURCE_DIR" -c advice.detachedHead=false checkout --detach --force "$REQUESTED_SHA"
runuser -u dft-ci -- git -C "$SOURCE_DIR" reset --hard "$REQUESTED_SHA"
runuser -u dft-ci -- git -C "$SOURCE_DIR" clean -fdx

checked_out_sha="$(runuser -u dft-ci -- git -C "$SOURCE_DIR" rev-parse HEAD)"
[[ "$checked_out_sha" == "$REQUESTED_SHA" ]] || die "Checked-out commit differs from requested commit."

printf 'Deploying verified commit %s...\n' "$checked_out_sha"
/bin/bash /usr/local/sbin/dft-ci-release "$SOURCE_DIR"

printf 'Checking public production endpoints...\n'
/usr/local/sbin/dft-smoke-check --public

printf '\nGitHub Actions production deploy complete: %s\n' "$checked_out_sha"
