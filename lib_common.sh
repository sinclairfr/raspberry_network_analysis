#!/usr/bin/env bash
# lib_common.sh - Bibliothèque partagée pour la suite de tests réseau
#
# Fournit :
#   - Palette de couleurs cohérente (désactivée automatiquement hors terminal)
#   - Helpers d'affichage (section, info, ok, warn, err)
#   - Mode verbose unifié (VERBOSE) avec vlog / vrun
#   - Barre de progression + minuteur/ETA (run_task, progress_bar, spinner)
#
# Utilisation : dans chaque script, faire
#   source "$(dirname "${BASH_SOURCE[0]}")/lib_common.sh"
#
# Variables reconnues :
#   VERBOSE=true|false   Affiche la sortie détaillée des commandes (défaut: false)
#   NO_COLOR=1           Désactive toute coloration

# --------------------------------------------------------------------------
# Couleurs
# --------------------------------------------------------------------------
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
    C_RED='\033[0;31m'
    C_GREEN='\033[0;32m'
    C_YELLOW='\033[1;33m'
    C_BLUE='\033[0;34m'
    C_CYAN='\033[0;36m'
    C_MAGENTA='\033[0;35m'
    C_DIM='\033[2m'
    C_BOLD='\033[1m'
    C_NC='\033[0m'
else
    C_RED='' C_GREEN='' C_YELLOW='' C_BLUE='' C_CYAN='' C_MAGENTA='' C_DIM='' C_BOLD='' C_NC=''
fi

# Compat : anciens noms de variables utilisés par certains scripts
RED="$C_RED"; GREEN="$C_GREEN"; YELLOW="$C_YELLOW"; BLUE="$C_BLUE"
CYAN="$C_CYAN"; MAGENTA="$C_MAGENTA"; NC="$C_NC"

# VERBOSE par défaut à false s'il n'est pas déjà défini
: "${VERBOSE:=false}"

# --------------------------------------------------------------------------
# Affichage
# --------------------------------------------------------------------------
section() {
    printf '%b\n' "${C_BLUE}═══════════════════════════════════════════════════════${C_NC}"
    printf '%b\n' "${C_BLUE}    $*${C_NC}"
    printf '%b\n' "${C_BLUE}═══════════════════════════════════════════════════════${C_NC}"
}

info() { printf '%b\n' "${C_CYAN}•${C_NC} $*"; }
ok()   { printf '%b\n' "${C_GREEN}✓${C_NC} $*"; }
warn() { printf '%b\n' "${C_YELLOW}⚠${C_NC} $*"; }
err()  { printf '%b\n' "${C_RED}✗${C_NC} $*" >&2; }

# Affiche un message uniquement en mode verbose
vlog() {
    [ "$VERBOSE" = true ] && printf '%b\n' "${C_DIM}  $*${C_NC}"
    return 0
}

# --------------------------------------------------------------------------
# Barre de progression discrète (boucles à cardinal connu)
#   progress_bar <courant> <total> [libellé]
# --------------------------------------------------------------------------
progress_bar() {
    local cur="$1" total="$2" label="${3:-}"
    local width=28 pct filled empty bar
    [ "$total" -le 0 ] && total=1
    pct=$(( cur * 100 / total ))
    [ "$pct" -gt 100 ] && pct=100
    filled=$(( pct * width / 100 ))
    empty=$(( width - filled ))
    bar="$(printf '%*s' "$filled" '' | tr ' ' '█')$(printf '%*s' "$empty" '' | tr ' ' '░')"
    if [ -t 1 ]; then
        printf '\r  %b[%s]%b %3d%% (%d/%d) %s   ' "$C_CYAN" "$bar" "$C_NC" "$pct" "$cur" "$total" "$label"
        [ "$cur" -ge "$total" ] && printf '\n'
    fi
}

# --------------------------------------------------------------------------
# Surveillance animée d'un PID avec minuteur + ETA
#   _watch_pid <pid> <start_epoch> <expected_sec> <label>
# --------------------------------------------------------------------------
_watch_pid() {
    local pid="$1" start="$2" expected="$3" label="$4"
    local width=28
    local frames='⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏'
    local fi=0

    # Hors terminal (log, pipe) : pas d'animation, on laisse l'appelant attendre
    if [ ! -t 1 ]; then
        return 0
    fi

    while kill -0 "$pid" 2>/dev/null; do
        local now elapsed pct filled empty bar fr eta
        now=$(date +%s)
        elapsed=$(( now - start ))
        if [ "$expected" -gt 0 ]; then
            pct=$(( elapsed * 100 / expected ))
            [ "$pct" -gt 99 ] && pct=99
            eta=$(( expected - elapsed ))
            [ "$eta" -lt 0 ] && eta=0
        else
            pct=0
            eta="?"
        fi
        filled=$(( pct * width / 100 ))
        empty=$(( width - filled ))
        bar="$(printf '%*s' "$filled" '' | tr ' ' '█')$(printf '%*s' "$empty" '' | tr ' ' '░')"
        fr="${frames:fi++%${#frames}:1}"
        printf '\r  %b%s%b [%s] %3d%%  %ss écoulées · ~%ss restantes  %b%s%b   ' \
            "$C_CYAN" "$fr" "$C_NC" "$bar" "$pct" "$elapsed" "$eta" "$C_DIM" "$label" "$C_NC"
        sleep 0.5
    done
    # Efface la ligne de progression
    printf '\r%*s\r' 90 ''
}

# --------------------------------------------------------------------------
# Exécute une commande en affichant progression + minuteur, puis un statut.
#   run_task <label> <expected_sec> <logfile> -- <cmd> [args...]
#
# - Mode verbose : diffuse la sortie en direct (tee vers le log).
# - Mode normal  : barre de progression animée + ETA, sortie -> log.
# La sortie est TOUJOURS ajoutée (append) au logfile.
# Renvoie le code de sortie de la commande (0 si succès).
# --------------------------------------------------------------------------
run_task() {
    local label="$1" expected="$2" logfile="$3"
    shift 3
    [ "${1:-}" = "--" ] && shift

    local start status now elapsed
    start=$(date +%s)

    printf '%b▶ %s%b %b(durée estimée ~%ss)%b\n' \
        "$C_CYAN" "$label" "$C_NC" "$C_DIM" "$expected" "$C_NC"

    if [ "$VERBOSE" = true ]; then
        set +e
        "$@" 2>&1 | tee -a "$logfile"
        status=${PIPESTATUS[0]}
        set -e
    else
        "$@" >>"$logfile" 2>&1 &
        local pid=$!
        if [ ! -t 1 ]; then
            printf '  %b… en cours (~%ss attendues)…%b\n' "$C_DIM" "$expected" "$C_NC"
        fi
        _watch_pid "$pid" "$start" "$expected" "$label"
        set +e
        wait "$pid"
        status=$?
        set -e
    fi

    now=$(date +%s)
    elapsed=$(( now - start ))
    if [ "$status" -eq 0 ]; then
        printf '  %b✓ %s%b %b(%ss)%b\n' "$C_GREEN" "$label" "$C_NC" "$C_DIM" "$elapsed" "$C_NC"
    else
        printf '  %b✗ %s%b %b(code %s, %ss)%b\n' "$C_RED" "$label" "$C_NC" "$C_DIM" "$status" "$elapsed" "$C_NC"
    fi
    return "$status"
}

# Options iperf3 supplémentaires en mode verbose :
#   --verbose : détails iperf3 (infos hôte, CPU, récap par flux)
#   -i 1      : rapport d'intervalle chaque seconde (progression en direct)
# S'utilise NON quoté pour être découpé en arguments :
#   iperf3 -c "$T" -t "$D" $(iperf_verbose_opts)
iperf_verbose_opts() {
    if [ "$VERBOSE" = true ]; then
        printf -- '--verbose -i 1'
    fi
}

# Petit résumé de fin d'un script individuel
task_footer() {
    local outdir="$1"
    printf '\n'
    ok "Terminé. Résultats : ${C_BOLD}${outdir}${C_NC}"
    if [ "$VERBOSE" != true ]; then
        printf '%b\n' "${C_DIM}  Astuce : relancez avec -v (--verbose) pour voir le détail en direct.${C_NC}"
    fi
}
