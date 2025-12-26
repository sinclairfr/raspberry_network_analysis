#!/usr/bin/env bash
set -euo pipefail

OUTDIR="results/$(date +%Y%m%d_%H%M%S)"
mkdir -p "$OUTDIR"
LOG="$OUTDIR/system_info.txt"

echo "Collecte d'infos système -> $LOG"
{
  echo "# Date: $(date)"
  echo "# Host: $(hostname)"
  echo
  echo "## OS"
  uname -a
  [ -f /etc/os-release ] && cat /etc/os-release
  echo
  echo "## Interfaces"
  ip addr show
  ip -s link
  cat /proc/net/dev
  echo
  echo "## Routes"
  ip route show
  echo
  echo "## Sockets"
  ss -tunap || true
  echo
  echo "## Disque/Mémoire"
  df -h
  free -h
  echo
  echo "## Modules récents / dmesg"
  dmesg | tail -n 80 || true
  echo
  echo "## Top 20 processes (CPU/RSS)"
  ps axo pid,ppid,user,pcpu,pmem,comm --sort=-pcpu | head -n 20
  echo
  echo "## ethtool (links)"
  for IF in $(ls /sys/class/net); do
    echo "--- $IF ---"
    ethtool $IF 2>/dev/null || true
  done
  echo
  echo "## Traceroute to default gateway"
  if command -v traceroute &> /dev/null; then
    traceroute -n 192.168.10.1 || true
  else
    echo "traceroute non installé (optionnel)"
  fi
} > "$LOG"

echo "Terminé. Résultats: $OUTDIR"