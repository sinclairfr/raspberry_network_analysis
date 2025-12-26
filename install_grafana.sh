#!/bin/bash
# install_grafana.sh - Installation de Grafana pour visualiser les métriques Prometheus

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}═══════════════════════════════════════════════════════${NC}"
echo -e "${BLUE}    Installation de Grafana${NC}"
echo -e "${BLUE}═══════════════════════════════════════════════════════${NC}"
echo ""

# Vérifier les privilèges root
if [ "$EUID" -ne 0 ]; then
    echo -e "${RED}Ce script doit être exécuté en tant que root${NC}"
    echo "Utilisez: sudo $0"
    exit 1
fi

echo -e "${YELLOW}► Installation des dépendances${NC}"
apt-get update
apt-get install -y adduser libfontconfig1 apt-transport-https curl gnupg

echo -e "${YELLOW}► Ajout du dépôt Grafana${NC}"
# Télécharger la clé GPG
curl -fsSL https://apt.grafana.com/gpg.key | gpg --dearmor -o /usr/share/keyrings/grafana.gpg

# Ajouter le dépôt
echo "deb [signed-by=/usr/share/keyrings/grafana.gpg] https://apt.grafana.com stable main" | tee /etc/apt/sources.list.d/grafana.list

echo -e "${YELLOW}► Installation de Grafana${NC}"
apt-get update
apt-get install -y grafana

echo -e "${YELLOW}► Configuration de Grafana${NC}"

# Configuration de base
cat > /etc/grafana/grafana.ini << 'EOF'
[server]
protocol = http
http_addr = 0.0.0.0
http_port = 3000
domain = localhost
root_url = %(protocol)s://%(domain)s:%(http_port)s/

[security]
admin_user = admin
admin_password = admin

[users]
allow_sign_up = false
allow_org_create = false

[auth.anonymous]
enabled = false

[dashboards]
default_home_dashboard_path = /var/lib/grafana/dashboards/network-monitoring.json
EOF

# Créer le répertoire des dashboards
mkdir -p /var/lib/grafana/dashboards
chown -R grafana:grafana /var/lib/grafana/dashboards

# Copier le dashboard s'il existe
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ -f "$SCRIPT_DIR/grafana_dashboard.json" ]; then
    cp "$SCRIPT_DIR/grafana_dashboard.json" /var/lib/grafana/dashboards/network-monitoring.json
    chown grafana:grafana /var/lib/grafana/dashboards/network-monitoring.json
    echo -e "${GREEN}  ✓ Dashboard copié${NC}"
fi

# Configurer le datasource Prometheus
mkdir -p /etc/grafana/provisioning/datasources
cat > /etc/grafana/provisioning/datasources/prometheus.yml << 'EOF'
apiVersion: 1

datasources:
  - name: Prometheus
    type: prometheus
    access: proxy
    url: http://localhost:9090
    isDefault: true
    editable: true
EOF

# Configurer le provisioning des dashboards
mkdir -p /etc/grafana/provisioning/dashboards
cat > /etc/grafana/provisioning/dashboards/default.yml << 'EOF'
apiVersion: 1

providers:
  - name: 'Network Monitoring'
    orgId: 1
    folder: ''
    type: file
    disableDeletion: false
    updateIntervalSeconds: 10
    allowUiUpdates: true
    options:
      path: /var/lib/grafana/dashboards
EOF

echo -e "${YELLOW}► Démarrage de Grafana${NC}"
systemctl daemon-reload
systemctl enable grafana-server
systemctl start grafana-server

# Vérifier le statut
sleep 3
echo ""
echo -e "${YELLOW}► Statut du service${NC}"
systemctl status grafana-server --no-pager -l | head -15

echo ""
echo -e "${GREEN}═══════════════════════════════════════════════════════${NC}"
echo -e "${GREEN}✓ Installation de Grafana terminée${NC}"
echo -e "${GREEN}═══════════════════════════════════════════════════════${NC}"
echo ""
echo "Grafana UI:           http://$(hostname -I | awk '{print $1}'):3000"
echo ""
echo "Identifiants par défaut:"
echo "  Utilisateur: admin"
echo "  Mot de passe: admin"
echo "  (Il vous sera demandé de changer le mot de passe à la première connexion)"
echo ""
echo "Le dashboard 'Network Monitoring' devrait être automatiquement chargé."
echo "Si ce n'est pas le cas, importez manuellement: grafana_dashboard.json"
echo ""
echo "Commandes utiles:"
echo "  systemctl status grafana-server"
echo "  systemctl restart grafana-server"
echo "  journalctl -u grafana-server -f"
