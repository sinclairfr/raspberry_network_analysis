#!/usr/bin/env bash
set -euo pipefail

# Script minimal pour télécharger et installer node_exporter en tant que service systemd
VERSION="1.7.1"
BIN_DIR="/usr/local/bin"
SERVICE_PATH="/etc/systemd/system/node_exporter.service"

echo "Téléchargement node_exporter $VERSION"
TMP=$(mktemp -d)
cd "$TMP"

URL="https://github.com/prometheus/node_exporter/releases/download/v$VERSION/node_exporter-$VERSION.linux-arm64.tar.gz"
# Adjust URL if needed for arch
wget -q "$URL"
tar xzf node_exporter-*.tar.gz
sudo cp node_exporter-*/node_exporter "$BIN_DIR/"

sudo tee "$SERVICE_PATH" >/dev/null <<EOF
[Unit]
Description=Prometheus Node Exporter
After=network.target

[Service]
User=nobody
ExecStart=$BIN_DIR/node_exporter

[Install]
WantedBy=multi-user.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable --now node_exporter

echo "node_exporter installé et démarré (si téléchargement OK)."