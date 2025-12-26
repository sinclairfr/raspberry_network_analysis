# Problèmes Connus et Solutions

## ✅ Problèmes Corrigés

### 1. gather_system_info.sh - Traceroute manquant
**Symptôme:** Erreur "traceroute: command not found"
**Impact:** Faible - script continue avec `|| true`
**Solution appliquée:** Vérification de la présence de traceroute avant utilisation
**Fichier:** [gather_system_info.sh](gather_system_info.sh:44-49)

**Code corrigé:**
```bash
if command -v traceroute &> /dev/null; then
  traceroute -n 192.168.10.1 || true
else
  echo "traceroute non installé (optionnel)"
fi
```

**Installation optionnelle:**
```bash
sudo apt-get install traceroute
```

---

### 2. install_grafana.sh - Incompatibilité Debian Trixie
**Symptôme:** "E: Unable to locate package software-properties-common"
**Impact:** Critique - empêche l'installation de Grafana
**Solution appliquée:** Remplacement par curl + gnupg (disponibles sur Debian)
**Fichier:** [install_grafana.sh](install_grafana.sh:24-33)

**Code corrigé:**
```bash
apt-get install -y adduser libfontconfig1 apt-transport-https curl gnupg
curl -fsSL https://apt.grafana.com/gpg.key | gpg --dearmor -o /usr/share/keyrings/grafana.gpg
echo "deb [signed-by=/usr/share/keyrings/grafana.gpg] https://apt.grafana.com stable main" | tee /etc/apt/sources.list.d/grafana.list
```

---

## ⚠️ Limitations Connues

### 1. Tests de Bande Passante - Serveur iperf3 Requis

**Scripts concernés:**
- `bandwidth_test.sh`
- `run_all_tests.sh` (mode full/quick avec -s option)

**Problème:** Ces scripts nécessitent un serveur iperf3 distant pour fonctionner

**Solutions:**
1. **Démarrer un serveur iperf3 sur une autre machine:**
   ```bash
   # Sur la machine cible
   iperf3 -s
   ```

2. **Utiliser un serveur public (attention aux limitations):**
   ```bash
   ./bandwidth_test.sh -t iperf.he.net -p 5201
   ```

3. **Démarrer iperf3 en local (pour tests uniquement):**
   ```bash
   iperf3 -s &
   ./bandwidth_test.sh -t 127.0.0.1
   ```

---

### 2. Tests VPN - Tunnel Actif Requis

**Script concerné:** `vpn_test.sh`

**Problème:** Nécessite un tunnel VPN actif (tun0, wg0, etc.)

**Solution:** Établir une connexion VPN avant le test
```bash
# Vérifier les interfaces VPN
ip link show | grep -E "tun|wg"

# Lancer le test
./vpn_test.sh -i tun0
```

---

### 3. Scan Réseau - Permissions Root

**Script concerné:** `scan_lan.sh`

**Problème:** nmap nécessite des privilèges root pour certaines fonctionnalités

**Solution:**
```bash
sudo ./scan_lan.sh -n 192.168.1.0/24
```

**⚠️ IMPORTANT:** N'utilisez que sur vos propres réseaux autorisés !

---

### 4. Diagnostic Pertes - Permissions tcpdump

**Script concerné:** `diagnose_loss.sh`

**Problème:** tcpdump nécessite des privilèges root ou groupe wireshark

**Solutions:**

**Option 1 - Exécuter avec sudo:**
```bash
sudo ./diagnose_loss.sh -t 192.168.10.1
```

**Option 2 - Ajouter utilisateur au groupe wireshark:**
```bash
sudo usermod -aG wireshark $USER
# Se déconnecter/reconnecter
```

---

### 5. Network Exporter - Port 9101 Occupé

**Script concerné:** `network_exporter.py`

**Problème:** Le port 9101 pourrait être déjà utilisé

**Diagnostic:**
```bash
sudo netstat -tulpn | grep 9101
```

**Solution:** Modifier le port dans `network_exporter.py`
```python
PORT = 9102  # Changer le port
```

Et dans `/etc/prometheus/prometheus.yml`:
```yaml
- job_name: 'network-exporter'
  static_configs:
    - targets: ['localhost:9102']  # Nouveau port
```

---

## 🔍 Problèmes Potentiels

### 1. Latency Monitor - Cibles Inaccessibles

**Symptôme:** Tous les pings en TIMEOUT

**Causes possibles:**
- Firewall bloque ICMP
- Cibles inexistantes
- Pas de route vers les cibles

**Diagnostic:**
```bash
# Tester manuellement
ping -c 1 8.8.8.8

# Vérifier les routes
ip route show
```

**Solution:** Modifier les cibles dans la commande
```bash
./latency_monitor.sh -t VOTRE_GATEWAY,8.8.8.8
```

---

### 2. Prometheus - Métriques Non Scrapées

**Symptôme:** Grafana n'affiche pas de données

**Diagnostic:**
```bash
# Vérifier que Prometheus tourne
sudo systemctl status prometheus

# Tester les endpoints manuellement
curl http://localhost:9090/-/healthy
curl http://localhost:9100/metrics | head
curl http://localhost:9101/metrics | head

# Vérifier les logs
sudo journalctl -u prometheus -f
```

**Solutions:**

1. **Redémarrer Prometheus:**
   ```bash
   sudo systemctl restart prometheus
   ```

2. **Vérifier la config:**
   ```bash
   sudo cat /etc/prometheus/prometheus.yml
   ```

3. **Vérifier les cibles dans Prometheus UI:**
   Ouvrir http://VOTRE_IP:9090/targets

---

### 3. Grafana - Dashboard Vide

**Symptôme:** Le dashboard ne montre aucune métrique

**Solutions:**

1. **Vérifier la datasource:**
   - Aller dans Configuration > Data Sources
   - Vérifier que Prometheus est configuré avec `http://localhost:9090`
   - Cliquer "Test" pour vérifier la connexion

2. **Importer manuellement le dashboard:**
   ```bash
   # Dans Grafana UI
   Dashboards > Import > Upload grafana_dashboard.json
   ```

3. **Vérifier les queries:**
   - Aller dans Explore
   - Essayer une query simple: `up`
   - Devrait montrer toutes les cibles actives

---

### 4. Run All Tests - Tests Sautés

**Symptôme:** Certains tests sont sautés silencieusement

**Cause:** Options manquantes (ex: -s pour iperf3, -v pour VPN)

**Solution:** Fournir toutes les options nécessaires
```bash
# Exemple complet
./run_all_tests.sh -m full \
    -t 192.168.10.1 \
    -s 192.168.10.1 \
    -n 192.168.1.0/24 \
    -v tun0 \
    -d 30
```

---

## 📝 Recommandations

### Avant de Commencer

1. **Installer toutes les dépendances:**
   ```bash
   sudo apt-get update
   sudo apt-get install -y \
       iperf3 mtr tcpdump tshark ethtool \
       nmap bc jq python3 python3-psutil \
       net-tools iproute2 traceroute
   ```

2. **Vérifier les permissions:**
   ```bash
   chmod +x *.sh *.py
   ```

3. **Tester avec un script simple:**
   ```bash
   ./gather_system_info.sh
   ```

### Configuration Serveur iperf3

Pour des tests complets, configurez un serveur iperf3 permanent:

```bash
# Sur la machine serveur
sudo apt-get install iperf3

# Créer un service systemd
sudo tee /etc/systemd/system/iperf3.service << EOF
[Unit]
Description=iperf3 server
After=network.target

[Service]
ExecStart=/usr/bin/iperf3 -s
Restart=always

[Install]
WantedBy=multi-user.target
EOF

sudo systemctl enable iperf3
sudo systemctl start iperf3

# Ouvrir le port dans le firewall si nécessaire
sudo ufw allow 5201/tcp
```

---

## 🆘 Support

Si vous rencontrez un problème non listé ici:

1. **Vérifier les logs:**
   ```bash
   # Logs système
   sudo journalctl -xe

   # Logs Prometheus/Grafana
   sudo journalctl -u prometheus -f
   sudo journalctl -u grafana-server -f
   ```

2. **Consulter les fichiers de résultats:**
   ```bash
   ls -lah results/
   cat results/DERNIER_TEST/master_log.txt
   ```

3. **Tester manuellement les composants:**
   ```bash
   # Ping
   ping -c 3 8.8.8.8

   # iperf3
   iperf3 -c SERVEUR_IP -t 5

   # MTR
   mtr -c 10 -r 8.8.8.8
   ```

---

**Dernière mise à jour:** 2025-12-26
