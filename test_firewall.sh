#!/usr/bin/env bash
set -euo pipefail

# Script de test des règles firewall
# Teste connectivité, ports bloqués/autorisés, règles NAT, etc.

TARGET="${1:-192.168.10.1}"
OUTDIR="${2:-results/firewall_$(date +%Y%m%d_%H%M%S)}"

mkdir -p "$OUTDIR"

echo "=== Test des règles Firewall ==="
echo "Cible: $TARGET"
echo "Résultats dans: $OUTDIR"
echo

# Configuration des tests
PORTS_TCP=(22 80 443 8080 3389 445 139 21 25 110 143 3306 5432)
PORTS_UDP=(53 123 161 500 4500)

# 1. Test de connectivité de base
echo "1. Test de connectivité ICMP..."
{
    echo "=== Test ICMP ==="
    if ping -c 4 -W 2 "$TARGET" > /dev/null 2>&1; then
        echo "✓ ICMP autorisé vers $TARGET"
        ping -c 4 "$TARGET"
    else
        echo "✗ ICMP bloqué ou hôte inaccessible"
    fi
} > "$OUTDIR/icmp_test.txt"
cat "$OUTDIR/icmp_test.txt"
echo

# 2. Test des ports TCP
echo "2. Test des ports TCP (${#PORTS_TCP[@]} ports)..."
{
    echo "=== Scan TCP ==="
    for port in "${PORTS_TCP[@]}"; do
        if timeout 2 bash -c "echo >/dev/tcp/$TARGET/$port" 2>/dev/null; then
            echo "✓ TCP/$port OUVERT"
        else
            echo "✗ TCP/$port FERMÉ/FILTRÉ"
        fi
    done
} > "$OUTDIR/tcp_scan.txt"
echo "   → $OUTDIR/tcp_scan.txt"

# Affichage des ports ouverts
echo "   Ports TCP ouverts:"
grep "OUVERT" "$OUTDIR/tcp_scan.txt" || echo "     Aucun"
echo

# 3. Test des ports UDP (nécessite nmap ou nc)
echo "3. Test des ports UDP..."
if command -v nmap &>/dev/null; then
    {
        echo "=== Scan UDP ==="
        for port in "${PORTS_UDP[@]}"; do
            result=$(timeout 3 nmap -sU -p "$port" "$TARGET" 2>/dev/null | grep "^$port" || echo "$port/udp filtered")
            echo "$result"
        done
    } > "$OUTDIR/udp_scan.txt"
    echo "   → $OUTDIR/udp_scan.txt"
else
    echo "   ⚠️  nmap requis pour scan UDP: sudo apt install nmap"
fi
echo

# 4. Test des règles de sortie (egress)
echo "4. Test des règles de sortie (egress)..."
{
    echo "=== Test Egress ==="

    # Test HTTP/HTTPS
    echo "HTTP (port 80):"
    if timeout 3 curl -s -o /dev/null -w "%{http_code}" http://example.com > /dev/null 2>&1; then
        echo "  ✓ Sortie HTTP autorisée"
    else
        echo "  ✗ Sortie HTTP bloquée"
    fi

    echo "HTTPS (port 443):"
    if timeout 3 curl -s -o /dev/null -w "%{http_code}" https://example.com > /dev/null 2>&1; then
        echo "  ✓ Sortie HTTPS autorisée"
    else
        echo "  ✗ Sortie HTTPS bloquée"
    fi

    # Test DNS
    echo "DNS (port 53):"
    if timeout 3 nslookup example.com > /dev/null 2>&1; then
        echo "  ✓ DNS autorisé"
    else
        echo "  ✗ DNS bloqué"
    fi

    # Test NTP
    echo "NTP (port 123):"
    if timeout 3 ntpdate -q pool.ntp.org > /dev/null 2>&1; then
        echo "  ✓ NTP autorisé"
    else
        echo "  ⚠️  NTP inaccessible (ou ntpdate non installé)"
    fi
} > "$OUTDIR/egress_test.txt"
cat "$OUTDIR/egress_test.txt"
echo

# 5. Test de fragmentation IP
echo "5. Test de fragmentation IP..."
{
    echo "=== Test Fragmentation ==="
    echo "Ping avec gros paquets (fragmentation):"
    if ping -c 3 -s 2000 "$TARGET" > /dev/null 2>&1; then
        echo "  ✓ Fragmentation autorisée"
    else
        echo "  ✗ Fragmentation bloquée ou MTU insuffisant"
    fi
} > "$OUTDIR/fragmentation_test.txt"
cat "$OUTDIR/fragmentation_test.txt"
echo

# 6. Test de règles par protocole
echo "6. Test par protocole..."
if command -v hping3 &>/dev/null && [[ $EUID -eq 0 ]]; then
    {
        echo "=== Test Protocoles (hping3) ==="

        echo "TCP SYN scan (port 80):"
        timeout 3 hping3 -S -p 80 -c 3 "$TARGET" 2>&1 | tail -5

        echo "UDP scan (port 53):"
        timeout 3 hping3 --udp -p 53 -c 3 "$TARGET" 2>&1 | tail -5

    } > "$OUTDIR/protocol_test.txt"
    echo "   → $OUTDIR/protocol_test.txt"
else
    echo "   ⚠️  hping3 requis (root): sudo apt install hping3"
fi
echo

# 7. Vérification des connexions établies
echo "7. Connexions établies actuelles..."
{
    echo "=== Connexions actives ==="
    ss -tunap 2>/dev/null | head -20
} > "$OUTDIR/active_connections.txt"
echo "   → $OUTDIR/active_connections.txt"
echo

# 8. Vérification des règles iptables locales (si root)
if [[ $EUID -eq 0 ]]; then
    echo "8. Règles iptables locales..."
    {
        echo "=== Règles iptables ==="
        echo "Filter table:"
        iptables -L -n -v
        echo
        echo "NAT table:"
        iptables -t nat -L -n -v
    } > "$OUTDIR/iptables_rules.txt"
    echo "   → $OUTDIR/iptables_rules.txt"
else
    echo "8. Règles iptables (nécessite root)"
    echo "   Réexécuter avec: sudo ./test_firewall.sh"
fi
echo

# 9. Génération du rapport
{
    echo "=== Rapport de test Firewall ==="
    echo "Date: $(date)"
    echo "Cible: $TARGET"
    echo
    echo "Résumé des ports TCP ouverts:"
    grep "OUVERT" "$OUTDIR/tcp_scan.txt" 2>/dev/null || echo "  Aucun"
    echo
    echo "Résumé egress:"
    grep "✓" "$OUTDIR/egress_test.txt" 2>/dev/null || echo "  Tous bloqués"
    echo
    echo "Fichiers générés:"
    ls -lh "$OUTDIR"
} > "$OUTDIR/REPORT.txt"

echo "✓ Tests firewall terminés"
echo "  Rapport: $OUTDIR/REPORT.txt"
echo
echo "Analyse détaillée:"
echo "  - Ports TCP: cat $OUTDIR/tcp_scan.txt"
echo "  - Règles egress: cat $OUTDIR/egress_test.txt"
echo "  - Connexions: cat $OUTDIR/active_connections.txt"
