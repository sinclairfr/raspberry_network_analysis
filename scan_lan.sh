#!/usr/bin/env bash
set -euo pipefail

# Script de scan LAN depuis un point neutre
# Détecte les hôtes actifs, ports ouverts et services

OUTDIR="${1:-results/scan_$(date +%Y%m%d_%H%M%S)}"
SUBNET="${2:-192.168.10.0/16}"

mkdir -p "$OUTDIR"

echo "=== Scan LAN depuis point neutre ==="
echo "Subnet: $SUBNET"
echo "Résultats dans: $OUTDIR"
echo

# Vérification des dépendances
DEPS=(nmap arp-scan ping)
for cmd in "${DEPS[@]}"; do
    if ! command -v "$cmd" &>/dev/null; then
        echo "⚠️  Manquant: $cmd (installation: sudo apt install $cmd)"
    fi
done

# 1. Découverte rapide des hôtes actifs avec ARP
if command -v arp-scan &>/dev/null && [[ $EUID -eq 0 ]]; then
    echo "1. Scan ARP du réseau local..."
    arp-scan --interface=eth0 --localnet > "$OUTDIR/arp_scan.txt" 2>&1 || true
    echo "   → $OUTDIR/arp_scan.txt"
fi

# 2. Ping sweep pour découverte réseau
echo "2. Ping sweep (découverte hôtes)..."
if command -v nmap &>/dev/null; then
    nmap -sn -T4 "$SUBNET" -oN "$OUTDIR/ping_sweep.txt" > /dev/null 2>&1 &
    PING_PID=$!
    echo "   → En cours (PID: $PING_PID)..."
else
    echo "   ⚠️  nmap non disponible, utilisez: sudo apt install nmap"
fi

# 3. Scan de ports des hôtes découverts
echo "3. Scan de ports (top 1000)..."
if command -v nmap &>/dev/null; then
    # Attend que le ping sweep soit terminé
    wait $PING_PID 2>/dev/null || true

    # Extrait les IPs découvertes
    HOSTS=$(grep -oP '\d+\.\d+\.\d+\.\d+' "$OUTDIR/ping_sweep.txt" 2>/dev/null | sort -u)

    if [[ -n "$HOSTS" ]]; then
        echo "$HOSTS" > "$OUTDIR/discovered_hosts.txt"
        echo "   Hôtes découverts: $(echo "$HOSTS" | wc -l)"

        # Scan des ports sur les hôtes découverts
        echo "   Scan des ports en cours..."
        nmap -sV -T4 --top-ports 1000 -iL "$OUTDIR/discovered_hosts.txt" \
            -oN "$OUTDIR/port_scan.txt" \
            -oX "$OUTDIR/port_scan.xml" > /dev/null 2>&1 &
        echo "   → En arrière-plan, résultats dans $OUTDIR/port_scan.txt"
    else
        echo "   ⚠️  Aucun hôte découvert"
    fi
fi

# 4. Capture du trafic réseau pour analyse passive
echo "4. Capture passive du trafic (30s)..."
if command -v tcpdump &>/dev/null && [[ $EUID -eq 0 ]]; then
    timeout 30 tcpdump -i any -c 1000 -w "$OUTDIR/traffic_sample.pcap" 2>&1 | head -5 &
    echo "   → Capture en cours (30s)..."
else
    echo "   ⚠️  tcpdump nécessite root: sudo ./scan_lan.sh"
fi

# 5. Tableau ARP local
echo "5. Table ARP locale..."
arp -a > "$OUTDIR/arp_table.txt" 2>&1
ip neigh show > "$OUTDIR/ip_neigh.txt" 2>&1
echo "   → $OUTDIR/arp_table.txt"

# 6. Détection d'anomalies réseau
echo "6. Détection d'anomalies..."
{
    echo "=== Recherche d'anomalies ==="
    echo
    echo "IPs avec plusieurs MACs (possible spoofing):"
    arp -a | awk '{print $2, $4}' | sort | uniq -d || echo "  Aucune"
    echo
    echo "Interfaces en mode promiscuous:"
    ip link show | grep -i promisc || echo "  Aucune"
    echo
} > "$OUTDIR/anomalies.txt"

cat "$OUTDIR/anomalies.txt"

# 7. Génération d'un rapport sommaire
{
    echo "=== Rapport de scan LAN ==="
    echo "Date: $(date)"
    echo "Subnet scanné: $SUBNET"
    echo
    echo "Hôtes découverts:"
    if [[ -f "$OUTDIR/discovered_hosts.txt" ]]; then
        cat "$OUTDIR/discovered_hosts.txt"
    else
        echo "  (scan en cours ou nmap non disponible)"
    fi
    echo
    echo "Fichiers générés:"
    ls -lh "$OUTDIR"
} > "$OUTDIR/REPORT.txt"

echo
echo "✓ Scan terminé (certains scans peuvent être encore en cours)"
echo "  Rapport: $OUTDIR/REPORT.txt"
echo
echo "Pour analyse approfondie:"
echo "  - Ports ouverts: cat $OUTDIR/port_scan.txt"
echo "  - Trafic capturé: wireshark $OUTDIR/traffic_sample.pcap"
echo "  - Anomalies: cat $OUTDIR/anomalies.txt"
