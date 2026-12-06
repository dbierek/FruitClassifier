#!/bin/bash
# Keeps the Fruit Classifier's TLS certificate current and restarts the app
# if it stops responding.
#
# Runs as root from fruit_classifier-monitor.timer (every 20 minutes) and from
# the certbot deploy hook after a renewal. Gunicorn itself is run by
# fruit_classifier.service (as bitnami), which restarts it if it crashes.
#
# Certbot keeps the certificate under /etc/letsencrypt, which bitnami cannot
# read, so a copy is kept in ./certs and refreshed whenever certbot renews it.

set -u

APP_DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
SERVICE="fruit_classifier.service"
DOMAIN="dannybierek.com"
PORT=5000
LIVE_DIR="/etc/letsencrypt/live/${DOMAIN}"
CERT_DIR="${APP_DIR}/certs"
APP_USER="bitnami"

log() { echo "[$(date '+%F %T')] $*"; }

restart_needed=0

# 1. Copy a renewed certificate into the app's certs directory.
if [ -r "${LIVE_DIR}/fullchain.pem" ] && [ -r "${LIVE_DIR}/privkey.pem" ]; then
    mkdir -p "${CERT_DIR}"
    for f in fullchain.pem privkey.pem; do
        if ! cmp -s "${LIVE_DIR}/${f}" "${CERT_DIR}/${f}"; then
            install -o "${APP_USER}" -g "${APP_USER}" -m 600 "${LIVE_DIR}/${f}" "${CERT_DIR}/${f}"
            log "Updated ${CERT_DIR}/${f} from ${LIVE_DIR}"
            restart_needed=1
        fi
    done
else
    log "Cannot read ${LIVE_DIR}; run this script as root."
fi

# 2. Check the app answers over HTTPS with the real hostname, so an expired or
#    mismatched certificate counts as a failure too.
if [ "${restart_needed}" -eq 0 ]; then
    if systemctl is-active --quiet "${SERVICE}"; then
        curl --silent --show-error --fail --output /dev/null --max-time 60 \
            --resolve "${DOMAIN}:${PORT}:127.0.0.1" \
            "https://${DOMAIN}:${PORT}/get-file-names"
        status=$?
        if [ "${status}" -ne 0 ]; then
            log "Health check failed (curl exit ${status})."
            restart_needed=1
        else
            log "Server is responsive."
        fi
    else
        log "${SERVICE} is not active."
        restart_needed=1
    fi
fi

# 3. Restart the app if the certificate changed or it is unhealthy.
if [ "${restart_needed}" -eq 1 ]; then
    log "Restarting ${SERVICE}..."
    systemctl restart "${SERVICE}"
fi
