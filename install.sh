#!/usr/bin/env bash
# ============================================================
# ZarchBlack Installer — install.sh
# Entry point: install dependencies then launch zarch-install.sh
# Usage: bash <(curl -fsSL https://raw.githubusercontent.com/ZarchBlack/zarch-installer/main/install.sh)
# ============================================================

set -Eeuo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'
CYAN='\033[0;36m'; PURPLE='\033[0;35m'; NC='\033[0m'

REPO_BASE="https://raw.githubusercontent.com/ZarchBlack/zarch-installer/main"

# ── Root check ─────────────────────────────────────────────
if [[ ${EUID:-0} -ne 0 ]]; then
    echo -e "${RED}Error: run as root.${NC}"
    echo "  sudo bash <(curl -fsSL ${REPO_BASE}/install.sh)"
    exit 1
fi

# ── Detect Arch Linux live environment ─────────────────────
if [[ ! -f /etc/arch-release ]]; then
    echo -e "${RED}Error: This must be run from an Arch Linux live environment.${NC}"
    exit 1
fi

# ── Welcome splash ─────────────────────────────────────────
clear
echo -e "${PURPLE}"
echo "  ██████╗  █████╗ ██████╗  ██████╗██╗  ██╗"
echo " ╚════██╗██╔══██╗██╔══██╗██╔════╝██║  ██║"
echo "  █████╔╝███████║██████╔╝██║     ███████║"
echo "  ╚═══██╗██╔══██║██╔══██╗██║     ██╔══██║"
echo " ██████╔╝██║  ██║██║  ██║╚██████╗██║  ██║"
echo " ╚═════╝ ╚═╝  ╚═╝╚═╝  ╚═╝ ╚═════╝╚═╝  ╚═╝"
echo -e "${NC}"
echo -e "${CYAN}  ZarchBlack Installer — https://github.com/ZarchBlack/zarch-installer${NC}"
echo ""
echo -e "${GREEN}  Checking dependencies...${NC}"
echo ""

# ── Install required tools ─────────────────────────────────
DEPS=(gum parted arch-install-scripts gptfdisk btrfs-progs
      dosfstools e2fsprogs xfsprogs cryptsetup curl)

need=()
for dep in "${DEPS[@]}"; do
    command -v "$dep" &>/dev/null || need+=("$dep")
done

# arch-chroot lives in arch-install-scripts
command -v arch-chroot &>/dev/null || need+=(arch-install-scripts)

if [[ ${#need[@]} -gt 0 ]]; then
    echo -e "${CYAN}  Installing: ${need[*]}${NC}"
    pacman -Sy --noconfirm "${need[@]}" &>/dev/null \
        || { echo -e "${RED}  Failed to install dependencies.${NC}"; exit 1; }
fi

echo -e "${GREEN}  All dependencies ready ✓${NC}"
echo ""

# ── Resolve the directory containing THIS script ───────────
# Handles three run modes:
#   1. Local:      bash /path/to/install.sh        → BASH_SOURCE = real path
#   2. curl|bash:  bash <(curl -fsSL ...)          → BASH_SOURCE = /dev/fd/N
#   3. Pipe:       curl ... | bash                 → BASH_SOURCE = empty
_is_running_from_curl() {
    local src="${BASH_SOURCE[0]:-}"
    # Virtual fd paths = we are running from process substitution or pipe
    if [[ -z "$src" || "$src" == /dev/fd/* || \
          "$src" == /proc/self/fd/* || "$src" == /dev/stdin ]]; then
        return 0  # yes, curl|bash mode
    fi
    return 1  # no, local file mode
}

if _is_running_from_curl; then
    SCRIPT_DIR=""  # force download
else
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd)" || SCRIPT_DIR=""
fi

# ── Download if not running from a local checkout ──────────
if [[ -z "$SCRIPT_DIR" || ! -f "${SCRIPT_DIR}/zarch-install.sh" ]]; then
    echo -e "${CYAN}  Downloading ZarchBlack installer files...${NC}"
    rm -rf /tmp/zarch-installer
    mkdir -p /tmp/zarch-installer/lib /tmp/zarch-installer/packages

    _download() {
        local remote="$1" local_path="$2"
        if ! curl -fsSL --retry 3 --retry-delay 2 \
                "${REPO_BASE}/${remote}?t=$RANDOM" -o "$local_path"; then
            echo -e "${RED}  Failed to download: ${remote}${NC}"
            exit 1
        fi
    }

    echo -e "${CYAN}  Fetching main scripts...${NC}"
    _download "zarch-install.sh"  "/tmp/zarch-installer/zarch-install.sh"
    _download "zarch-kde.sh"      "/tmp/zarch-installer/zarch-kde.sh"

    echo -e "${CYAN}  Fetching library modules...${NC}"
    for f in config.sh ui.sh checks.sh disk.sh repos.sh \
              base.sh bootloader.sh graphics.sh user.sh swap.sh; do
        _download "lib/${f}" "/tmp/zarch-installer/lib/${f}"
    done

    chmod +x /tmp/zarch-installer/zarch-install.sh \
              /tmp/zarch-installer/zarch-kde.sh \
              /tmp/zarch-installer/lib/*.sh

    SCRIPT_DIR="/tmp/zarch-installer"
    echo -e "${GREEN}  Download complete ✓${NC}"
    echo ""
fi

# ── Launch Phase 1 ─────────────────────────────────────────
exec bash "${SCRIPT_DIR}/zarch-install.sh" "$@"
