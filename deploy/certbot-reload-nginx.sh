#!/usr/bin/env bash
set -Eeuo pipefail

# Certbot runs deploy hooks only after a certificate was renewed successfully.
# Validate the complete Nginx configuration before replacing the live workers.
/usr/sbin/nginx -t
/usr/bin/systemctl reload nginx.service
