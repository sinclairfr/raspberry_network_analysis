#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib_common.sh
source "$SCRIPT_DIR/lib_common.sh"

OUTDIR="results/$(date +%Y%m%d_%H%M%S)_sysinfo"

usage(){
  cat <<EOF
Usage: $0 [-o outdir] [-v]
Collecte les informations système et réseau de base.

  -o OUTDIR   Répertoire de sortie
  -v          Mode verbose (affiche chaque section en direct)
  -h          Aide
EOF
}

while getopts ":o:vh" o; do
  case "${o}" in
    o) OUTDIR=${OPTARG} ;;
    v) VERBOSE=true ;;
    h) usage; exit 0 ;;
    *) usage; exit 1 ;;
  esac
done
mkdir -p "$OUTDIR"
LOG="$OUTDIR/system_info.txt"

section "Collecte d'infos système"
info "Sortie : $LOG"
echo ""

# Sections : "Titre|commande"
declare -a SECTIONS=(
  "OS|uname -a; [ -f /etc/os-release ] && cat /etc/os-release"
  "Interfaces|ip addr show; ip -s link; cat /proc/net/dev"
  "Routes|ip route show"
  "Sockets|ss -tunap || true"
  "Disque/Mémoire|df -h; free -h"
  "dmesg (80 dernières)|dmesg 2>/dev/null | tail -n 80 || true"
  "Top 20 processus|ps axo pid,ppid,user,pcpu,pmem,comm --sort=-pcpu | head -n 20"
  "ethtool (liens)|for IF in \$(ls /sys/class/net); do echo \"--- \$IF ---\"; ethtool \$IF 2>/dev/null || true; done"
  "Traceroute gateway|if command -v traceroute >/dev/null 2>&1; then traceroute -n 192.168.10.1 || true; else echo 'traceroute non installé (optionnel)'; fi"
)

{
  echo "# Date: $(date)"
  echo "# Host: $(hostname)"
  echo ""
} > "$LOG"

total=${#SECTIONS[@]}
idx=0
for entry in "${SECTIONS[@]}"; do
  idx=$((idx + 1))
  title="${entry%%|*}"
  cmd="${entry#*|}"
  progress_bar "$idx" "$total" "$title"
  {
    echo "## $title"
    eval "$cmd" 2>&1 || true
    echo ""
  } >> "$LOG"
  if [ "$VERBOSE" = true ]; then
    printf '\n%b── %s ──%b\n' "$C_CYAN" "$title" "$C_NC"
    eval "$cmd" 2>&1 | sed 's/^/  /' || true
  fi
done

task_footer "$OUTDIR"
