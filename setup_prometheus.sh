#!/bin/bash
# setup_prometheus.sh - Installation et configuration complète de Prometheus + exporters

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Configuration
PROMETHEUS_VERSION="2.48.0"
PROMETHEUS_USER="prometheus"
PROMETHEUS_DIR="/opt/prometheus"
PROMETHEUS_DATA="/var/lib/prometheus"
PROMETHEUS_CONFIG="/etc/prometheus"
NODE_EXPORTER_VERSION="1.7.0"
BLACKBOX_EXPORTER_VERSION="0.24.0"

echo -e "${BLUE}═══════════════════════════════════════════════════════${NC}"
echo -e "${BLUE}    Installation Prometheus + Exporters${NC}"
echo -e "${BLUE}═══════════════════════════════════════════════════════${NC}"
echo ""

# Vérifier les privilèges root
if [ "$EUID" -ne 0 ]; then
    echo -e "${RED}Ce script doit être exécuté en tant que root${NC}"
    echo "Utilisez: sudo $0"
    exit 1
fi

# Fonction pour télécharger et installer Prometheus
install_prometheus() {
    echo -e "${YELLOW}► Installation de Prometheus${NC}"

    # Créer l'utilisateur
    if ! id -u $PROMETHEUS_USER &>/dev/null; then
        useradd --no-create-home --shell /bin/false $PROMETHEUS_USER
        echo "  ✓ Utilisateur $PROMETHEUS_USER créé"
    fi

    # Créer les répertoires
    mkdir -p $PROMETHEUS_DIR $PROMETHEUS_DATA $PROMETHEUS_CONFIG
    mkdir -p $PROMETHEUS_CONFIG/consoles $PROMETHEUS_CONFIG/console_libraries

    # Télécharger Prometheus
    local arch="linux-arm64"
    if [ "$(uname -m)" = "armv7l" ]; then
        arch="linux-armv7"
    fi

    local url="https://github.com/prometheus/prometheus/releases/download/v${PROMETHEUS_VERSION}/prometheus-${PROMETHEUS_VERSION}.${arch}.tar.gz"

    echo "  Téléchargement de Prometheus ${PROMETHEUS_VERSION}..."
    cd /tmp
    wget -q --show-progress "$url" -O prometheus.tar.gz

    echo "  Extraction..."
    tar -xzf prometheus.tar.gz
    cd "prometheus-${PROMETHEUS_VERSION}.${arch}"

    # Copier les binaires
    cp prometheus promtool $PROMETHEUS_DIR/
    cp -r consoles/* $PROMETHEUS_CONFIG/consoles/
    cp -r console_libraries/* $PROMETHEUS_CONFIG/console_libraries/

    # Permissions
    chown -R $PROMETHEUS_USER:$PROMETHEUS_USER $PROMETHEUS_DIR $PROMETHEUS_DATA $PROMETHEUS_CONFIG

    echo -e "${GREEN}  ✓ Prometheus installé${NC}"
}

# Fonction pour créer le fichier de configuration Prometheus
create_prometheus_config() {
    echo -e "${YELLOW}► Création de la configuration Prometheus${NC}"

    cat > $PROMETHEUS_CONFIG/prometheus.yml << 'EOF'
global:
  scrape_interval: 15s
  evaluation_interval: 15s
  external_labels:
    monitor: 'raspberry-pi-network-monitor'

# Alertmanager configuration (optionnel)
# alerting:
#   alertmanagers:
#     - static_configs:
#         - targets: ['localhost:9093']

# Règles d'alerte (optionnel)
# rule_files:
#   - "alerts.yml"

scrape_configs:
  # Prometheus lui-même
  - job_name: 'prometheus'
    static_configs:
      - targets: ['localhost:9090']

  # Node Exporter (métriques système)
  - job_name: 'node'
    static_configs:
      - targets: ['localhost:9100']
        labels:
          instance: 'raspberry-pi-5'

  # Blackbox Exporter (tests réseau)
  - job_name: 'blackbox'
    static_configs:
      - targets: ['localhost:9115']

  # Blackbox - Tests ICMP (ping)
  - job_name: 'blackbox-icmp'
    metrics_path: /probe
    params:
      module: [icmp]
    static_configs:
      - targets:
          - 192.168.1.1      # Gateway
          - 8.8.8.8          # DNS Google
          - 1.1.1.1          # DNS Cloudflare
    relabel_configs:
      - source_labels: [__address__]
        target_label: __param_target
      - source_labels: [__param_target]
        target_label: instance
      - target_label: __address__
        replacement: localhost:9115

  # Blackbox - Tests HTTP
  - job_name: 'blackbox-http'
    metrics_path: /probe
    params:
      module: [http_2xx]
    static_configs:
      - targets:
          - http://192.168.1.1  # Votre gateway/routeur
    relabel_configs:
      - source_labels: [__address__]
        target_label: __param_target
      - source_labels: [__param_target]
        target_label: instance
      - target_label: __address__
        replacement: localhost:9115

  # Network Exporter personnalisé
  - job_name: 'network-exporter'
    static_configs:
      - targets: ['localhost:9101']
EOF

    chown $PROMETHEUS_USER:$PROMETHEUS_USER $PROMETHEUS_CONFIG/prometheus.yml
    echo -e "${GREEN}  ✓ Configuration créée${NC}"
}

# Fonction pour créer le service systemd
create_prometheus_service() {
    echo -e "${YELLOW}► Création du service systemd${NC}"

    cat > /etc/systemd/system/prometheus.service << EOF
[Unit]
Description=Prometheus Time Series Database
Documentation=https://prometheus.io/docs/introduction/overview/
After=network-online.target

[Service]
User=$PROMETHEUS_USER
Group=$PROMETHEUS_USER
Type=simple
ExecStart=$PROMETHEUS_DIR/prometheus \\
  --config.file=$PROMETHEUS_CONFIG/prometheus.yml \\
  --storage.tsdb.path=$PROMETHEUS_DATA \\
  --web.console.templates=$PROMETHEUS_CONFIG/consoles \\
  --web.console.libraries=$PROMETHEUS_CONFIG/console_libraries \\
  --web.listen-address=0.0.0.0:9090 \\
  --storage.tsdb.retention.time=30d

Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

    systemctl daemon-reload
    echo -e "${GREEN}  ✓ Service créé${NC}"
}

# Fonction pour installer Node Exporter
install_node_exporter() {
    echo -e "${YELLOW}► Installation de Node Exporter${NC}"

    local arch="linux-arm64"
    if [ "$(uname -m)" = "armv7l" ]; then
        arch="linux-armv7"
    fi

    local url="https://github.com/prometheus/node_exporter/releases/download/v${NODE_EXPORTER_VERSION}/node_exporter-${NODE_EXPORTER_VERSION}.${arch}.tar.gz"

    echo "  Téléchargement de Node Exporter ${NODE_EXPORTER_VERSION}..."
    cd /tmp
    wget -q --show-progress "$url" -O node_exporter.tar.gz

    echo "  Extraction..."
    tar -xzf node_exporter.tar.gz
    cd "node_exporter-${NODE_EXPORTER_VERSION}.${arch}"

    cp node_exporter /usr/local/bin/
    chown $PROMETHEUS_USER:$PROMETHEUS_USER /usr/local/bin/node_exporter

    # Service systemd
    cat > /etc/systemd/system/node_exporter.service << EOF
[Unit]
Description=Node Exporter
After=network.target

[Service]
User=$PROMETHEUS_USER
Group=$PROMETHEUS_USER
Type=simple
ExecStart=/usr/local/bin/node_exporter \\
  --collector.filesystem.mount-points-exclude='^/(sys|proc|dev|host|etc)($$|/)' \\
  --collector.netclass.ignored-devices='^(veth.*|docker.*|br-.*)$$' \\
  --collector.netdev.device-exclude='^(veth.*|docker.*|br-.*)$$'

Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

    systemctl daemon-reload
    echo -e "${GREEN}  ✓ Node Exporter installé${NC}"
}

# Fonction pour installer Blackbox Exporter
install_blackbox_exporter() {
    echo -e "${YELLOW}► Installation de Blackbox Exporter${NC}"

    local arch="linux-arm64"
    if [ "$(uname -m)" = "armv7l" ]; then
        arch="linux-armv7"
    fi

    local url="https://github.com/prometheus/blackbox_exporter/releases/download/v${BLACKBOX_EXPORTER_VERSION}/blackbox_exporter-${BLACKBOX_EXPORTER_VERSION}.${arch}.tar.gz"

    echo "  Téléchargement de Blackbox Exporter ${BLACKBOX_EXPORTER_VERSION}..."
    cd /tmp
    wget -q --show-progress "$url" -O blackbox_exporter.tar.gz

    echo "  Extraction..."
    tar -xzf blackbox_exporter.tar.gz
    cd "blackbox_exporter-${BLACKBOX_EXPORTER_VERSION}.${arch}"

    cp blackbox_exporter /usr/local/bin/
    chown $PROMETHEUS_USER:$PROMETHEUS_USER /usr/local/bin/blackbox_exporter

    # Configuration
    mkdir -p /etc/blackbox_exporter
    cat > /etc/blackbox_exporter/config.yml << 'EOF'
modules:
  http_2xx:
    prober: http
    timeout: 5s
    http:
      valid_status_codes: []
      method: GET
      preferred_ip_protocol: "ip4"

  icmp:
    prober: icmp
    timeout: 5s
    icmp:
      preferred_ip_protocol: "ip4"

  tcp_connect:
    prober: tcp
    timeout: 5s

  dns_query:
    prober: dns
    timeout: 5s
    dns:
      preferred_ip_protocol: "ip4"
      query_name: "google.com"
EOF

    chown -R $PROMETHEUS_USER:$PROMETHEUS_USER /etc/blackbox_exporter

    # Service systemd
    cat > /etc/systemd/system/blackbox_exporter.service << EOF
[Unit]
Description=Blackbox Exporter
After=network.target

[Service]
User=$PROMETHEUS_USER
Group=$PROMETHEUS_USER
Type=simple
ExecStart=/usr/local/bin/blackbox_exporter \\
  --config.file=/etc/blackbox_exporter/config.yml

Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

    systemctl daemon-reload
    echo -e "${GREEN}  ✓ Blackbox Exporter installé${NC}"
}

# Installation principale
echo "Cette installation va:"
echo "  - Installer Prometheus ${PROMETHEUS_VERSION}"
echo "  - Installer Node Exporter ${NODE_EXPORTER_VERSION}"
echo "  - Installer Blackbox Exporter ${BLACKBOX_EXPORTER_VERSION}"
echo "  - Créer les services systemd"
echo "  - Configurer le monitoring réseau"
echo ""
read -p "Continuer? (y/n) " -n 1 -r
echo
if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    exit 1
fi

install_prometheus
create_prometheus_config
create_prometheus_service
install_node_exporter
install_blackbox_exporter

# Démarrer les services
echo ""
echo -e "${YELLOW}► Démarrage des services${NC}"
systemctl enable prometheus node_exporter blackbox_exporter
systemctl start prometheus node_exporter blackbox_exporter

# Vérifier le statut
sleep 2
echo ""
echo -e "${YELLOW}► Statut des services${NC}"
systemctl status prometheus --no-pager -l | head -10
systemctl status node_exporter --no-pager -l | head -10
systemctl status blackbox_exporter --no-pager -l | head -10

echo ""
echo -e "${GREEN}═══════════════════════════════════════════════════════${NC}"
echo -e "${GREEN}✓ Installation terminée${NC}"
echo -e "${GREEN}═══════════════════════════════════════════════════════${NC}"
echo ""
echo "Prometheus UI:        http://$(hostname -I | awk '{print $1}'):9090"
echo "Node Exporter:        http://$(hostname -I | awk '{print $1}'):9100/metrics"
echo "Blackbox Exporter:    http://$(hostname -I | awk '{print $1}'):9115"
echo ""
echo "Configuration:        $PROMETHEUS_CONFIG/prometheus.yml"
echo "Données:              $PROMETHEUS_DATA"
echo ""
echo "Commandes utiles:"
echo "  systemctl status prometheus"
echo "  systemctl restart prometheus"
echo "  journalctl -u prometheus -f"
