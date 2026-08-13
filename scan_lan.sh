#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib_common.sh
source "$SCRIPT_DIR/lib_common.sh"

# Scan LAN : hôtes actifs, ports ouverts, services, anomalies.
SUBNET="192.168.10.0/24"
OUTDIR="results/$(date +%Y%m%d_%H%M%S)_scan"

usage(){
  cat <<EOF
Usage: $0 [-n subnet] [-o outdir] [-v]
Découverte réseau et audit (ARP, ping sweep, scan de ports, anomalies).

  -n SUBNET   Réseau à scanner en CIDR (défaut: $SUBNET)
  -o OUTDIR   Répertoire de sortie
  -v          Mode verbose (affiche les détails en direct)
  -h          Aide

⚠️  N'utilisez que sur vos propres réseaux autorisés.
EOF
}

# Rétro-compatibilité : arguments positionnels (outdir puis subnet)
if [ "${1:-}" ] && [ "${1:0:1}" != "-" ]; then
  OUTDIR="$1"; shift
  if [ "${1:-}" ] && [ "${1:0:1}" != "-" ]; then SUBNET="$1"; shift; fi
fi

while getopts ":n:o:vh" o; do
  case "${o}" in
    n) SUBNET=${OPTARG} ;;
    o) OUTDIR=${OPTARG} ;;
    v) VERBOSE=true ;;
    h) usage; exit 0 ;;
    *) usage; exit 1 ;;
  esac
done
mkdir -p "$OUTDIR"

show_v() { [ "$VERBOSE" = true ] && sed 's/^/    /' "$1"; return 0; }

section "Scan LAN → $SUBNET"
info "Sortie : $OUTDIR"
echo ""

# Dépendances
for cmd in nmap arp-scan ping; do
    command -v "$cmd" &>/dev/null || warn "Manquant : $cmd (sudo apt install $cmd)"
done

# 1. ARP (root)
if command -v arp-scan &>/dev/null && [[ $EUID -eq 0 ]]; then
    run_task "Scan ARP local" 15 "$OUTDIR/arp_scan.txt" \
      arp-scan --interface=eth0 --localnet || true
fi

# 2. Ping sweep
if command -v nmap &>/dev/null; then
    run_task "Ping sweep ($SUBNET)" 30 "$OUTDIR/ping_sweep.txt" \
      nmap -sn -T4 "$SUBNET" || true

    HOSTS=$(grep -oP '\d+\.\d+\.\d+\.\d+' "$OUTDIR/ping_sweep.txt" 2>/dev/null | sort -u || true)
    if [[ -n "$HOSTS" ]]; then
        echo "$HOSTS" > "$OUTDIR/discovered_hosts.txt"
        ok "Hôtes découverts : $(echo "$HOSTS" | wc -l)"
        [ "$VERBOSE" = true ] && echo "$HOSTS" | sed 's/^/    /'

        # 3. Scan de ports
        run_task "Scan de ports (top 1000)" 120 "$OUTDIR/port_scan.txt" \
          nmap -sV -T4 --top-ports 1000 -iL "$OUTDIR/discovered_hosts.txt" -oX "$OUTDIR/port_scan.xml" \
          || true
    else
        warn "Aucun hôte découvert"
    fi
else
    warn "nmap non disponible — découverte limitée"
fi

# 4. Table ARP locale
{
    arp -a 2>&1 || true
} > "$OUTDIR/arp_table.txt"
ip neigh show > "$OUTDIR/ip_neigh.txt" 2>&1 || true

# 5. Détection d'anomalies
{
    echo "=== Recherche d'anomalies ==="
    echo
    echo "IPs avec plusieurs MACs (possible spoofing):"
    arp -a 2>/dev/null | awk '{print $2, $4}' | sort | uniq -d || echo "  Aucune"
    echo
    echo "Interfaces en mode promiscuous:"
    ip link show | grep -i promisc || echo "  Aucune"
} > "$OUTDIR/anomalies.txt"
info "Anomalies :"
show_v "$OUTDIR/anomalies.txt" || cat "$OUTDIR/anomalies.txt"

# 6. Rapport
{
    echo "=== Rapport de scan LAN ==="
    echo "Date: $(date)"
    echo "Subnet scanné: $SUBNET"
    echo
    echo "Hôtes découverts:"
    [[ -f "$OUTDIR/discovered_hosts.txt" ]] && cat "$OUTDIR/discovered_hosts.txt" || echo "  (aucun / nmap absent)"
    echo
    echo "Fichiers générés:"
    ls -lh "$OUTDIR"
} > "$OUTDIR/REPORT.txt"

ok "Scan terminé — rapport : $OUTDIR/REPORT.txt"
task_footer "$OUTDIR"
