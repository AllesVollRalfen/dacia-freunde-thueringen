#!/usr/bin/env bash
# One-time, administrator-run VPS setup. Pass a locally verified SSH public key file.
set -Eeuo pipefail
umask 077

die() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

[[ "$EUID" -eq 0 ]] || die "Run as root, using sudo."
[[ "$#" -eq 1 ]] || die "Usage: sudo bash deploy/setup-github-actions.sh /path/to/dft-github-actions.pub"
[[ -r "$1" ]] || die "SSH public key file is not readable."
command -v git >/dev/null || die "Install Git on the VPS first."
command -v visudo >/dev/null || die "sudo/visudo is required."
command -v ssh-keygen >/dev/null || die "OpenSSH is required."
[[ -f /etc/dft/dft.env ]] || die "This VPS has not been bootstrapped for DFT."
[[ -f /etc/systemd/system/dft-gunicorn.service ]] || die "Missing DFT Gunicorn service."
[[ -x /usr/local/sbin/dft-smoke-check ]] || die "Missing DFT smoke-check command."

readonly SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
readonly HOME_DIR="/var/lib/dft-ci"
readonly SOURCE_DIR="$HOME_DIR/source"
readonly REMOTE="https://github.com/AllesVollRalfen/dacia-freunde-thueringen.git"

ssh-keygen -l -f "$1" >/dev/null || die "Invalid SSH public key."
IFS= read -r key_line < "$1" || die "Could not read the public key."
[[ "$key_line" =~ ^ssh-ed25519[[:space:]]+[A-Za-z0-9+/=]+([[:space:]][A-Za-z0-9._@+-]+)?$ ]] || die "Expected a single-line ed25519 SSH public key."
[[ "$(wc -l < "$1")" -eq 1 ]] || die "Public key file must contain one line."

if ! id -u dft-ci >/dev/null 2>&1; then
    useradd --system --home-dir "$HOME_DIR" --create-home --shell /bin/bash dft-ci
fi
# An invalid password hash disables password logins while allowing the SSH public key.
# An exclamation-mark locked account can be rejected outright by OpenSSH on Ubuntu.
usermod --password "*" dft-ci
usermod --shell /bin/bash dft-ci
install -d -o dft-ci -g dft-ci -m 0700 "$HOME_DIR"
install -d -o dft-ci -g dft-ci -m 0700 "$HOME_DIR/.ssh"

# Fixed, root-owned code. Updates to deploy.sh need a deliberate root-side install.
install -o root -g root -m 0755 "$SCRIPT_DIR/deploy.sh" /usr/local/sbin/dft-ci-release
install -o root -g root -m 0755 "$SCRIPT_DIR/dft-ci-deploy.sh" /usr/local/sbin/dft-ci-deploy
install -o root -g root -m 0755 "$SCRIPT_DIR/dft-ci-ssh.sh" /usr/local/sbin/dft-ci-ssh

authorized_file="$(mktemp "$HOME_DIR/.ssh/.authorized_keys.XXXXXXXX")"
printf 'restrict,command="/usr/local/sbin/dft-ci-ssh" %s\n' "$key_line" > "$authorized_file"
chown dft-ci:dft-ci "$authorized_file"
chmod 0600 "$authorized_file"
mv -f -- "$authorized_file" "$HOME_DIR/.ssh/authorized_keys"

sudoers_temp="$(mktemp /tmp/dft-ci-sudoers.XXXXXXXX)"
trap 'rm -f -- "$sudoers_temp"' EXIT
printf 'dft-ci ALL=(root) NOPASSWD: /usr/local/sbin/dft-ci-deploy *\n' > "$sudoers_temp"
chmod 0440 "$sudoers_temp"
visudo -cf "$sudoers_temp" >/dev/null || die "The restricted sudoers rule failed validation."
install -o root -g root -m 0440 "$sudoers_temp" /etc/sudoers.d/dft-ci
rm -f -- "$sudoers_temp"
trap - EXIT

if [[ ! -e "$SOURCE_DIR" ]]; then
    runuser -u dft-ci -- git clone --depth=1 --branch main "$REMOTE" "$SOURCE_DIR"
else
    [[ -d "$SOURCE_DIR/.git" ]] || die "Refusing to overwrite an existing non-Git directory: $SOURCE_DIR"
    origin="$(runuser -u dft-ci -- git -C "$SOURCE_DIR" remote get-url origin)"
    [[ "$origin" == "$REMOTE" ]] || die "Existing source checkout has unexpected Git origin."
fi

printf '\nGitHub Actions SSH endpoint installed.\n'
printf 'The SSH key is restricted to deploying a SHA from origin/main.\n'
printf 'Finish by setting GitHub environment/repository secrets (see deploy/GITHUB_ACTIONS.md).\n'
printf 'No deployment was started.\n'
