#!/usr/bin/env bash
# ============================================================
# ZarchBlack Installer — install.sh
# Entry point: install dependencies then launch zarch-install.sh
# Usage: bash <(curl -fsSL https://raw.githubusercontent.com/ZarchBlack/zarch-installer/main/install.sh)
# ============================================================

set -Eeuo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'
CYAN='\033[0;36m'; PURPLE='\033[0;35m'; NC='\033[0m'

# ── Root check ─────────────────────────────────────────────
if [[ ${EUID:-0} -ne 0 ]]; then
    echo -e "${RED}Error: run as root.${NC}"
    echo "  sudo bash <(curl -fsSL https://raw.githubusercontent.com/ZarchBlack/zarch-installer/main/install.sh)"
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

# Special check: arch-chroot is in arch-install-scripts
command -v arch-chroot &>/dev/null || need+=(arch-install-scripts)

if [[ ${#need[@]} -gt 0 ]]; then
    echo -e "${CYAN}  Installing: ${need[*]}${NC}"
    pacman -Sy --noconfirm "${need[@]}" &>/dev/null \
        || { echo -e "${RED}  Failed to install dependencies.${NC}"; exit 1; }
fi

echo -e "${GREEN}  All dependencies ready ✓${NC}"
echo ""

# ── Determine script directory ─────────────────────────────
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ── If running via curl|bash, download to /tmp/zarch-installer ─
if [[ "$SCRIPT_DIR" == "/" || "$SCRIPT_DIR" == "/root" ]]; then
    echo -e "${CYAN}  Downloading ZarchBlack installer...${NC}"
    rm -rf /tmp/zarch-installer
    BASE_URL="https://raw.githubusercontent.com/ZarchBlack/zarch-installer/main"

    mkdir -p /tmp/zarch-installer/lib /tmp/zarch-installer/packages
    for f in zarch-install.sh zarch-kde.sh; do
        curl -fsSL "$BASE_URL/$f" -o "/tmp/zarch-installer/$f"
    done
    for f in config.sh ui.sh checks.sh disk.sh repos.sh base.sh \
              bootloader.sh graphics.sh user.sh swap.sh; do
        curl -fsSL "$BASE_URL/lib/$f" -o "/tmp/zarch-installer/lib/$f"
    done
    chmod +x /tmp/zarch-installer/zarch-install.sh \
              /tmp/zarch-installer/zarch-kde.sh
    SCRIPT_DIR="/tmp/zarch-installer"
fi

# ── Launch Phase 1 ─────────────────────────────────────────
exec bash "${SCRIPT_DIR}/zarch-install.sh" "$@"
