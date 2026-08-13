#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib_common.sh
source "$SCRIPT_DIR/lib_common.sh"

# Teste connectivité, ports bloqués/autorisés, règles NAT, egress, etc.
TARGET="192.168.10.1"
OUTDIR="results/$(date +%Y%m%d_%H%M%S)_firewall"

usage(){
  cat <<EOF
Usage: $0 [-t target] [-o outdir] [-v]
Tests des règles firewall (ICMP, ports TCP/UDP, egress, fragmentation…).

  -t TARGET   Adresse cible (défaut: $TARGET)
  -o OUTDIR   Répertoire de sortie
  -v          Mode verbose (affiche les résultats détaillés en direct)
  -h          Aide
EOF
}

# Rétro-compatibilité : premier argument positionnel = cible
if [ "${1:-}" ] && [ "${1:0:1}" != "-" ]; then
  TARGET="$1"; shift
  if [ "${1:-}" ] && [ "${1:0:1}" != "-" ]; then OUTDIR="$1"; shift; fi
fi

while getopts ":t:o:vh" o; do
  case "${o}" in
    t) TARGET=${OPTARG} ;;
    o) OUTDIR=${OPTARG} ;;
    v) VERBOSE=true ;;
    h) usage; exit 0 ;;
    *) usage; exit 1 ;;
  esac
done
mkdir -p "$OUTDIR"

# Affiche le contenu d'un fichier de résultat en mode verbose
show_v() { [ "$VERBOSE" = true ] && sed 's/^/    /' "$1"; return 0; }

section "Test des règles Firewall → $TARGET"
info "Sortie : $OUTDIR"
echo ""

PORTS_TCP=(22 80 443 8080 3389 445 139 21 25 110 143 3306 5432)
PORTS_UDP=(53 123 161 500 4500)

# 1. Connectivité ICMP
info "1. Test de connectivité ICMP…"
{
    echo "=== Test ICMP ==="
    if ping -c 4 -W 2 "$TARGET" > /dev/null 2>&1; then
        echo "✓ ICMP autorisé vers $TARGET"
        ping -c 4 "$TARGET"
    else
        echo "✗ ICMP bloqué ou hôte inaccessible"
    fi
} > "$OUTDIR/icmp_test.txt"
show_v "$OUTDIR/icmp_test.txt"

# 2. Ports TCP (avec barre de progression)
info "2. Test des ports TCP (${#PORTS_TCP[@]} ports)…"
echo "=== Scan TCP ===" > "$OUTDIR/tcp_scan.txt"
idx=0
for port in "${PORTS_TCP[@]}"; do
    idx=$((idx + 1))
    progress_bar "$idx" "${#PORTS_TCP[@]}" "TCP/$port"
    if timeout 2 bash -c "echo >/dev/tcp/$TARGET/$port" 2>/dev/null; then
        echo "✓ TCP/$port OUVERT" >> "$OUTDIR/tcp_scan.txt"
    else
        echo "✗ TCP/$port FERMÉ/FILTRÉ" >> "$OUTDIR/tcp_scan.txt"
    fi
done
echo "   Ports TCP ouverts :"
grep "OUVERT" "$OUTDIR/tcp_scan.txt" | sed 's/^/     /' || echo "     Aucun"

# 3. Ports UDP (nmap)
info "3. Test des ports UDP…"
if command -v nmap &>/dev/null; then
    echo "=== Scan UDP ===" > "$OUTDIR/udp_scan.txt"
    idx=0
    for port in "${PORTS_UDP[@]}"; do
        idx=$((idx + 1))
        progress_bar "$idx" "${#PORTS_UDP[@]}" "UDP/$port"
        result=$(timeout 3 nmap -sU -p "$port" "$TARGET" 2>/dev/null | grep "^$port" || echo "$port/udp filtered")
        echo "$result" >> "$OUTDIR/udp_scan.txt"
    done
    show_v "$OUTDIR/udp_scan.txt"
else
    warn "nmap requis pour le scan UDP : sudo apt install nmap"
fi

# 4. Règles de sortie (egress)
info "4. Test des règles de sortie (egress)…"
{
    echo "=== Test Egress ==="
    echo "HTTP (port 80):"
    timeout 3 curl -s -o /dev/null http://example.com >/dev/null 2>&1 && echo "  ✓ Sortie HTTP autorisée" || echo "  ✗ Sortie HTTP bloquée"
    echo "HTTPS (port 443):"
    timeout 3 curl -s -o /dev/null https://example.com >/dev/null 2>&1 && echo "  ✓ Sortie HTTPS autorisée" || echo "  ✗ Sortie HTTPS bloquée"
    echo "DNS (port 53):"
    timeout 3 nslookup example.com >/dev/null 2>&1 && echo "  ✓ DNS autorisé" || echo "  ✗ DNS bloqué"
    echo "NTP (port 123):"
    timeout 3 ntpdate -q pool.ntp.org >/dev/null 2>&1 && echo "  ✓ NTP autorisé" || echo "  ⚠️  NTP inaccessible (ou ntpdate non installé)"
} > "$OUTDIR/egress_test.txt"
show_v "$OUTDIR/egress_test.txt"

# 5. Fragmentation IP
info "5. Test de fragmentation IP…"
{
    echo "=== Test Fragmentation ==="
    if ping -c 3 -s 2000 "$TARGET" > /dev/null 2>&1; then
        echo "  ✓ Fragmentation autorisée"
    else
        echo "  ✗ Fragmentation bloquée ou MTU insuffisant"
    fi
} > "$OUTDIR/fragmentation_test.txt"
show_v "$OUTDIR/fragmentation_test.txt"

# 6. Protocoles (hping3, root)
info "6. Test par protocole…"
if command -v hping3 &>/dev/null && [[ $EUID -eq 0 ]]; then
    {
        echo "=== Test Protocoles (hping3) ==="
        echo "TCP SYN scan (port 80):"
        timeout 3 hping3 -S -p 80 -c 3 "$TARGET" 2>&1 | tail -5
        echo "UDP scan (port 53):"
        timeout 3 hping3 --udp -p 53 -c 3 "$TARGET" 2>&1 | tail -5
    } > "$OUTDIR/protocol_test.txt"
    show_v "$OUTDIR/protocol_test.txt"
else
    warn "hping3 requis (root) : sudo apt install hping3"
fi

# 7. Connexions établies
info "7. Connexions établies actuelles…"
{
    echo "=== Connexions actives ==="
    ss -tunap 2>/dev/null | head -20
} > "$OUTDIR/active_connections.txt"

# 8. Règles iptables locales (root)
if [[ $EUID -eq 0 ]]; then
    info "8. Règles iptables locales…"
    {
        echo "=== Règles iptables ==="
        echo "Filter table:"; iptables -L -n -v
        echo; echo "NAT table:"; iptables -t nat -L -n -v
    } > "$OUTDIR/iptables_rules.txt"
else
    warn "8. Règles iptables : nécessite root (sudo ./test_firewall.sh)"
fi

# 9. Rapport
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

ok "Tests firewall terminés — rapport : $OUTDIR/REPORT.txt"
task_footer "$OUTDIR"
