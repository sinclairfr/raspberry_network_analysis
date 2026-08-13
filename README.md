# 🌐 Suite Complète de Tests Réseau pour Raspberry Pi

Suite d'outils professionnels pour tester, surveiller et diagnostiquer votre réseau depuis un Raspberry Pi 5.

## 📋 Table des Matières

- [Fonctionnalités](#fonctionnalités)
- [Installation Rapide](#installation-rapide)
- [Scripts de Tests](#scripts-de-tests)
- [Monitoring avec Prometheus](#monitoring-avec-prometheus)
- [Visualisation avec Grafana](#visualisation-avec-grafana)
- [Utilisation](#utilisation)
- [Dépendances](#dépendances)
- [Exemples d'Utilisation](#exemples-dutilisation)
- [Résolution de Problèmes](#résolution-de-problèmes)

---

## ✨ Fonctionnalités

### Tests Réseau
- ✅ Mesure de latence inter-VLAN
- ✅ Tests VPN (MTU, latence, throughput)
- ✅ Comparaison d'interfaces réseau
- ✅ Tests de bande passante (iperf3)
- ✅ Simulation de charge réseau
- ✅ Diagnostic de pertes de paquets
- ✅ Scan réseau (sécurisé)
- ✅ Tests de règles firewall

### Monitoring Continu
- 📊 Prometheus + Node Exporter + Blackbox Exporter
- 📊 Exporter réseau personnalisé (métriques avancées)
- 📊 Détection de latences suspectes en temps réel
- 📊 Dashboards Grafana préconfigurés

### Sécurité
- 🔒 Scanner LAN depuis un point neutre
- 🔒 Tests de règles firewall
- 🔒 Détection d'anomalies réseau

---

## 🚀 Installation Rapide

### 1. Cloner ou télécharger ce répertoire

```bash
cd /home/medo/network-tests
chmod +x *.sh *.py
```

### 2. Installer les dépendances de base

```bash
sudo apt-get update
sudo apt-get install -y \
    iperf3 mtr tcpdump tshark ethtool \
    nmap hping3 bc jq python3 python3-psutil \
    net-tools iproute2
```

### 3. (Optionnel) Installer le stack de monitoring

```bash
# Installer Prometheus + Exporters
sudo ./setup_prometheus.sh

# Installer Grafana
sudo ./install_grafana.sh

# Démarrer l'exporter réseau personnalisé
sudo cp network_exporter.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable network_exporter
sudo systemctl start network_exporter
```

---

## 📁 Scripts de Tests

### Tests de Base

#### `gather_system_info.sh`
Collecte les informations système et réseau de base.

```bash
./gather_system_info.sh -o results/
```

**Collecte:**
- Informations CPU, RAM, disque
- Configuration réseau (interfaces, routes, DNS)
- Connexions actives
- Version du noyau et OS

---

#### `inter_vlan_test.sh`
Tests de connectivité inter-VLAN avec ping, mtr et iperf3.

```bash
./inter_vlan_test.sh -t 192.168.10.1 -d 30 -o results/
```

**Options:**
- `-t TARGET`: Adresse cible
- `-d DURATION`: Durée en secondes
- `-o DIR`: Répertoire de sortie

**Métriques:**
- RTT min/avg/max
- Jitter
- Perte de paquets
- Traceroute avec statistiques

---

#### `vpn_test.sh`
Tests spécifiques pour tunnels VPN.

```bash
./vpn_test.sh -t 10.8.0.1 -s 60 -o results/ -v
```

**Options:**
- `-t TARGET`: Adresse cible à travers le tunnel
- `-s DURATION`: Durée de référence (ping + iperf3)
- `-o DIR`: Répertoire de sortie
- `-v`: Mode verbose (sortie détaillée en direct)

**Tests:**
- MTU discovery
- Latence sur tunnel
- Throughput (si serveur iperf disponible)
- Stabilité de connexion

---

#### `compare_interfaces.sh`
Compare les performances entre plusieurs interfaces réseau.

```bash
./compare_interfaces.sh -o results/
```

**Compare:**
- Vitesse des interfaces
- Statistiques TX/RX
- Erreurs et drops
- Recommandation de la meilleure interface

---

#### `bandwidth_test.sh` ⭐ NOUVEAU
Tests de bande passante complets avec iperf3.

```bash
# Test TCP basique
./bandwidth_test.sh -t 192.168.10.1

# Test avec 4 flux parallèles, 30 secondes
./bandwidth_test.sh -t 192.168.10.1 -P 4 -d 30

# Test UDP à 100 Mbps
./bandwidth_test.sh -t 192.168.10.1 -u -b 100

# Test en mode reverse (serveur -> client)
./bandwidth_test.sh -t 192.168.10.1 -r
```

**Options:**
- `-t TARGET`: Serveur iperf3
- `-d DURATION`: Durée (défaut: 10s)
- `-P PARALLEL`: Flux parallèles (défaut: 1)
- `-u`: Utiliser UDP au lieu de TCP
- `-b BANDWIDTH`: Bande passante UDP en Mbps
- `-r`: Mode reverse

**Résultats:**
- Débit en Mbps
- Retransmissions TCP
- Jitter UDP
- Perte de paquets UDP
- Export JSON et texte

---

#### `simulate_load.sh`
Génère une charge réseau contrôlée pour les tests.

```bash
./simulate_load.sh -t 192.168.10.1 -P 20 -T 60 -n "loss 1%" -v
```

**Options:**
- `-t TARGET`: Cible
- `-P PARALLELS`: Nombre de flux iperf3 parallèles
- `-T TIME`: Durée en secondes
- `-n NETEM`: Action tc/netem (ex: `"delay 50ms"`, `"loss 1%"`)
- `-v`: Mode verbose

**Utilise:**
- iperf3 pour générer du trafic
- tc/netem pour ajouter latence/perte artificielles

---

#### `diagnose_loss.sh`
Diagnostic approfondi des pertes de paquets.

```bash
./diagnose_loss.sh -t 192.168.10.1 -d 30 -o results/
```

**Analyse:**
- Capture tcpdump complète
- Analyse avec tshark
- Statistiques MTR
- Identification des causes de perte

---

### Tests de Sécurité

#### `scan_lan.sh`
Scanner réseau sécurisé pour découverte et audit.

```bash
./scan_lan.sh -n 192.168.1.0/24 -o results/
```

**Options:**
- `-n NETWORK`: Réseau à scanner (CIDR)
- `-q`: Mode rapide
- `-f`: Scan complet (ports, services, OS)

**⚠️ IMPORTANT:** N'utilisez que sur vos propres réseaux autorisés!

---

#### `test_firewall.sh`
Tests de règles firewall et ACLs.

```bash
./test_firewall.sh -o results/
```

**Tests:**
- Règles iptables actives
- Ports ouverts/fermés
- Connexions NAT
- Routage et forwarding

---

### Monitoring Continu

#### `latency_monitor.sh` ⭐ NOUVEAU
Surveillance continue de la latence réseau avec détection d'anomalies.

```bash
# Monitoring continu (Ctrl+C pour arrêter)
./latency_monitor.sh

# Monitoring personnalisé
./latency_monitor.sh -t 192.168.10.1,192.168.20.1 -i 1 -w 30 -c 80 -d 300
```

**Options:**
- `-t TARGETS`: Cibles séparées par virgules
- `-i INTERVAL`: Intervalle entre pings (secondes)
- `-w WARNING`: Seuil warning en ms (défaut: 50)
- `-c CRITICAL`: Seuil critique en ms (défaut: 100)
- `-j JITTER`: Seuil jitter en ms (défaut: 30)
- `-d DURATION`: Durée totale (0 = infini)

**Fonctionnalités:**
- Affichage en couleur dans le terminal
- Détection automatique des anomalies
- Export CSV pour analyse
- Fichier d'alertes dédié
- Statistiques min/max/avg par cible
- Calcul du jitter

**Alertes:**
- 🟢 OK - Latence normale
- 🟡 WARNING - Latence élevée
- 🔴 CRITICAL - Latence critique
- 🟣 JITTER - Variation importante
- ✗ TIMEOUT - Pas de réponse

---

#### `run_all_tests.sh` ⭐ NOUVEAU
Script maître pour orchestrer tous les tests en une seule commande.

```bash
# Mode interactif (recommandé)
./run_all_tests.sh

# Tous les tests
./run_all_tests.sh -m full -s 192.168.10.1 -t 192.168.10.1

# Tests rapides uniquement
./run_all_tests.sh -m quick

# Tests personnalisés
./run_all_tests.sh -m custom --only-bandwidth --only-vlan -s 192.168.10.1 -t 192.168.10.1
```

**Modes:**
- `interactive`: Demande interactivement quels tests exécuter
- `full`: Tous les tests (sauf monitoring continu)
- `quick`: Tests rapides (sysinfo, vlan, bandwidth)
- `custom`: Sélection manuelle avec flags `--only-*`

**Options utiles:**
- `-v`, `--verbose`: Affiche le détail de chaque test **en direct** dans le terminal (propagé à tous les sous-scripts)
- `-V`, `--vpn-if IFACE`: Interface VPN à tester (ex: `tun0`, `wg0`)
- `-t TARGET`, `-s SERVER`, `-n NETWORK`, `-d DURATION`, `-o DIR`

```bash
# Voir tout le détail en direct
./run_all_tests.sh -m full -v -s 192.168.10.1 -t 192.168.10.1
```

> 💡 **Convivialité :** hors mode verbose, chaque test affiche une **barre de progression
> avec minuteur et temps restant estimé** (ETA) — plus besoin de deviner combien de temps
> attendre. En mode verbose (`-v`), la sortie brute de chaque outil (ping, mtr, iperf3…)
> défile en direct. Les étapes longues (découverte MTU, scan de ports…) ont aussi une
> barre de progression indiquant l'avancement.

**Résultats:**
- Répertoire horodaté avec tous les résultats
- Fichier de résumé global
- CSV des résultats de tests
- Logs complets
- Statistiques de succès/échec

---

## 📊 Monitoring avec Prometheus

### Installation

```bash
sudo ./setup_prometheus.sh
```

**Installe:**
- Prometheus 2.48.0
- Node Exporter 1.7.0 (métriques système)
- Blackbox Exporter 0.24.0 (tests ICMP/HTTP)
- Network Exporter personnalisé (métriques réseau avancées)

### Services installés

```bash
# Vérifier les services
sudo systemctl status prometheus
sudo systemctl status node_exporter
sudo systemctl status blackbox_exporter
sudo systemctl status network_exporter

# Accéder aux interfaces
# Prometheus: http://VOTRE_IP:9090
# Node Exporter: http://VOTRE_IP:9100/metrics
# Blackbox: http://VOTRE_IP:9115
# Network Exporter: http://VOTRE_IP:9101/metrics
```

### Exporter Réseau Personnalisé (`network_exporter.py`)

Fournit des métriques réseau avancées :

**Métriques exposées:**
- Statistiques par interface (bytes, packets, errors, drops)
- Vitesse des interfaces (Mbps)
- Connexions actives par état (ESTABLISHED, TIME_WAIT, etc.)
- Tests de ping vers cibles configurées (RTT min/avg)
- Temps de résolution DNS

**Configuration:**
Éditer `network_exporter.py` pour changer les cibles :

```python
TARGETS = [
    "8.8.8.8",      # Google DNS
    "1.1.1.1",      # Cloudflare DNS
    "192.168.1.1"   # Votre gateway
]
```

---

## 📈 Visualisation avec Grafana

### Installation

```bash
sudo ./install_grafana.sh
```

**Accès:**
- URL: `http://VOTRE_IP:3000`
- Utilisateur: `admin`
- Mot de passe: `admin` (changement demandé à la première connexion)

### Dashboard Préconfigué

Le dashboard "Raspberry Pi Network Monitoring" inclut :

1. **Network Latency (Ping RTT)** - Latence vers différentes cibles
2. **Ping Success Rate** - Taux de succès des pings
3. **Network Interface Throughput** - Débit TX/RX par interface
4. **Network Errors and Drops** - Erreurs et pertes de paquets
5. **Active Connections** - Connexions actives par état
6. **DNS Resolution Time** - Temps de résolution DNS
7. **CPU Usage** - Utilisation CPU
8. **Memory Usage** - Utilisation mémoire
9. **Network Interface Speed** - Vitesse des interfaces
10. **Packet Loss Rate** - Taux de perte de paquets

**Alertes configurées:**
- High Latency Alert (> 100ms)
- Packet Loss Alert (> 1%)

---

## 🎯 Utilisation

### Scénario 1: Tests Réseau Rapides

```bash
# Tester la connectivité et bande passante vers un serveur
./run_all_tests.sh -m quick -t 192.168.10.1 -s 192.168.10.1
```

### Scénario 2: Audit Réseau Complet

```bash
# Tous les tests y compris scan réseau (avec détail en direct)
./run_all_tests.sh -m full \
    -t 192.168.10.1 \
    -s 192.168.10.1 \
    -n 192.168.1.0/24 \
    -V tun0 \
    -v
```

### Scénario 3: Monitoring Continu de Latence

```bash
# Surveiller 3 cibles avec alertes personnalisées
./latency_monitor.sh \
    -t 192.168.1.1,192.168.10.1,8.8.8.8 \
    -i 2 \
    -w 40 \
    -c 100 \
    -j 25
```

### Scénario 4: Tests de Bande Passante Détaillés

```bash
# Test TCP avec 4 flux parallèles
./bandwidth_test.sh -t 192.168.10.1 -P 4 -d 60

# Test UDP à 500 Mbps
./bandwidth_test.sh -t 192.168.10.1 -u -b 500 -d 30

# Test bidirectionnel
./bandwidth_test.sh -t 192.168.10.1 -P 2 -d 30
./bandwidth_test.sh -t 192.168.10.1 -P 2 -d 30 -r
```

### Scénario 5: Diagnostic de Problème de Latence

```bash
# Lancer le monitoring en arrière-plan
./latency_monitor.sh -d 3600 &  # 1 heure

# Pendant ce temps, exécuter des tests
./diagnose_loss.sh -t CIBLE_PROBLEMATIQUE -d 120
```

### Scénario 6: Setup Monitoring Permanent

```bash
# 1. Installer le stack
sudo ./setup_prometheus.sh
sudo ./install_grafana.sh

# 2. Démarrer l'exporter personnalisé
sudo systemctl start network_exporter

# 3. Accéder à Grafana
# http://VOTRE_IP:3000

# 4. Le dashboard devrait être automatiquement chargé
```

---

## 📦 Dépendances

### Obligatoires (tests de base)
```bash
sudo apt-get install -y iperf3 mtr tcpdump tshark ethtool ping bc jq
```

### Optionnelles (features avancées)
```bash
# Pour le scan réseau
sudo apt-get install -y nmap

# Pour l'exporter Python
sudo apt-get install -y python3 python3-psutil

# Pour le monitoring
sudo apt-get install -y prometheus grafana
```

### Vérifier les dépendances

```bash
# Vérifier quelles dépendances sont présentes
for cmd in iperf3 mtr tcpdump tshark ethtool ping nmap bc jq python3; do
    if command -v $cmd &> /dev/null; then
        echo "✓ $cmd installé"
    else
        echo "✗ $cmd MANQUANT"
    fi
done
```

---

## 💡 Exemples d'Utilisation

### Comparer deux VLANs

```bash
# VLAN 10
./inter_vlan_test.sh -t 192.168.10.1 -d 60 -o results/vlan10

# VLAN 20
./inter_vlan_test.sh -t 192.168.20.1 -d 60 -o results/vlan20

# Comparer les résultats dans results/
```

### Tester un VPN avant/après connexion

```bash
# Avant VPN
./bandwidth_test.sh -t 8.8.8.8 -d 30 -o results/before_vpn

# Après connexion VPN
./vpn_test.sh -t 10.8.0.1 -s 30 -o results/with_vpn
./bandwidth_test.sh -t 8.8.8.8 -d 30 -o results/after_vpn
```

### Surveiller la stabilité réseau pendant 24h

```bash
# Lancer en arrière-plan avec nohup
nohup ./latency_monitor.sh -d 86400 -i 5 &

# Consulter les résultats en temps réel
tail -f results/TIMESTAMP_latency_monitor/latency_monitor.log
```

---

## 🔧 Résolution de Problèmes

### Problème: "iperf3: command not found"

```bash
sudo apt-get install -y iperf3
```

### Problème: Permission denied pour tcpdump

```bash
# Ajouter votre utilisateur au groupe wireshark
sudo usermod -aG wireshark $USER
# Ou exécuter avec sudo
sudo ./diagnose_loss.sh -t TARGET
```

### Problème: Network exporter ne démarre pas

```bash
# Vérifier les logs
sudo journalctl -u network_exporter -f

# Vérifier les permissions
sudo chown prometheus:prometheus /home/medo/network-tests/network_exporter.py

# Installer psutil si manquant
sudo apt-get install -y python3-psutil
```

### Problème: Prometheus ne scrape pas les métriques

```bash
# Vérifier la config
sudo cat /etc/prometheus/prometheus.yml

# Tester l'endpoint manuellement
curl http://localhost:9100/metrics
curl http://localhost:9101/metrics
curl http://localhost:9115/metrics

# Redémarrer Prometheus
sudo systemctl restart prometheus
```

### Problème: Grafana - Dashboard ne s'affiche pas

```bash
# Vérifier que Prometheus est configuré comme datasource
# Dans Grafana: Configuration > Data Sources > Prometheus

# Vérifier que les métriques sont disponibles
# Dans Grafana: Explore > Sélectionner une métrique

# Importer manuellement le dashboard
# Dashboards > Import > Upload grafana_dashboard.json
```

---

## 📝 Structure des Résultats

Chaque test crée un répertoire horodaté dans `results/` :

```
results/
└── 20251226_140026_master_suite/
    ├── master_summary.txt          # Résumé global
    ├── master_log.txt              # Logs complets
    ├── test_results.csv            # CSV des résultats
    ├── bandwidth_main.json         # Résultats iperf3 JSON
    ├── bandwidth_main.txt          # Résultats iperf3 texte
    ├── latency_monitor.log         # Logs de monitoring
    ├── alerts.log                  # Alertes détectées
    ├── stats.csv                   # Stats de latence CSV
    └── summary.txt                 # Résumé du test
```

---

## ⚠️ Avertissements

1. **Scans réseau:** N'exécutez des scans que sur vos propres réseaux autorisés
2. **Charge réseau:** Les tests de bande passante peuvent saturer votre réseau
3. **VPN:** Certains tests VPN nécessitent un tunnel actif
4. **Permissions:** Certains outils (tcpdump, nmap) nécessitent des privilèges root
5. **Serveur iperf3:** Les tests de bande passante nécessitent un serveur iperf3 distant

---

## 🤝 Contribution

Pour signaler des bugs ou proposer des améliorations, créez une issue ou pull request.

---

## 📄 Licence

Ce projet est fourni "tel quel" sans garantie. Utilisez à vos propres risques.

---

## 🔗 Ressources

- [Documentation Prometheus](https://prometheus.io/docs/)
- [Documentation Grafana](https://grafana.com/docs/)
- [Documentation iperf3](https://iperf.fr/)
- [Documentation MTR](https://www.bitwizard.nl/mtr/)
- [Guide Raspberry Pi Network](https://www.raspberrypi.org/documentation/)

---

**Créé pour Raspberry Pi 5 4GB** - Optimisé pour les tests et monitoring réseau professionnels
# raspberry_network_analysis
