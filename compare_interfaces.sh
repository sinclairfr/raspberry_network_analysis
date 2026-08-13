#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib_common.sh
source "$SCRIPT_DIR/lib_common.sh"

# Compare les interfaces en liant le client iperf3 à une IP source locale
TARGET="192.168.10.1"
IFACES=(eth0 wlan0)
IPERF_TIME=30
OUTDIR="results/$(date +%Y%m%d_%H%M%S)_ifaces"

usage(){
  cat <<EOF
Usage: $0 [-t target] [-i iface1,iface2] [-T iperf_time] [-o outdir] [-v]
Compare les performances entre interfaces (iperf3 lié à chaque IP source).

  -t TARGET      Serveur iperf3 cible (défaut: $TARGET)
  -i IFACES      Interfaces séparées par des virgules (défaut: ${IFACES[*]})
  -T IPERF_TIME  Durée iperf3 par interface (défaut: $IPERF_TIME)
  -o OUTDIR      Répertoire de sortie
  -v             Mode verbose (sortie détaillée en direct)
  -h             Aide
Note : un serveur iperf3 doit écouter sur la cible.
EOF
}

while getopts ":t:i:T:o:vh" o; do
  case "${o}" in
    t) TARGET=${OPTARG} ;;
    i) IFS=',' read -r -a IFACES <<< "${OPTARG}" ;;
    T) IPERF_TIME=${OPTARG} ;;
    o) OUTDIR=${OPTARG} ;;
    v) VERBOSE=true ;;
    h) usage; exit 0 ;;
    *) usage; exit 1 ;;
  esac
done
mkdir -p "$OUTDIR"

section "Comparaison d'interfaces → $TARGET"
info "Interfaces : ${IFACES[*]}"
info "Sortie : $OUTDIR"
echo ""

for IF in "${IFACES[@]}"; do
  LOCAL_IP=$(ip -4 addr show dev "$IF" 2>/dev/null | grep -oP '(?<=inet\s)\d+(?:\.\d+){3}' | head -n1 || true)
  {
    echo "=== Interface: $IF ==="
    echo "Local IP: ${LOCAL_IP:-(aucune)}"
    ethtool "$IF" 2>&1 || true
  } > "$OUTDIR/$IF.txt"

  if [[ -n "$LOCAL_IP" ]] && command -v iperf3 >/dev/null 2>&1; then
    run_task "iperf3 via $IF ($LOCAL_IP)" "$((IPERF_TIME + 10))" "$OUTDIR/$IF.txt" \
      iperf3 -c "$TARGET" -B "$LOCAL_IP" -t "$IPERF_TIME" $(iperf_verbose_opts) \
      || warn "iperf3 a échoué pour $IF (voir $IF.txt)"
  else
    warn "$IF : pas d'IP liée ou iperf3 manquant — iperf3 ignoré"
    echo "Skipping iperf3 (no IP bound to $IF or iperf3 manquant)" >> "$OUTDIR/$IF.txt"
  fi
done

task_footer "$OUTDIR"
