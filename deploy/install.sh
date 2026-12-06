#!/bin/bash
# Installs the Fruit Classifier systemd units and certbot hook on the server.
# Run from the repo on the server: sudo ./deploy/install.sh
set -euo pipefail

DEPLOY_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_DIR="$(dirname "${DEPLOY_DIR}")"

chmod +x "${APP_DIR}/launch_and_monitor.sh"

install -m 644 "${DEPLOY_DIR}/fruit_classifier.service" /etc/systemd/system/
install -m 644 "${DEPLOY_DIR}/fruit_classifier-monitor.service" /etc/systemd/system/
install -m 644 "${DEPLOY_DIR}/fruit_classifier-monitor.timer" /etc/systemd/system/

# Certbot runs deploy hooks after each successful renewal.
ln -sf "${APP_DIR}/launch_and_monitor.sh" \
    /etc/letsencrypt/renewal-hooks/deploy/fruit_classifier.sh

systemctl daemon-reload
systemctl enable fruit_classifier.service fruit_classifier-monitor.timer

# Copies the current certificate into place and (re)starts the app.
"${APP_DIR}/launch_and_monitor.sh"
systemctl start fruit_classifier-monitor.timer
