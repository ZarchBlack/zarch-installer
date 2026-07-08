#!/usr/bin/env bash
# ============================================================
# ZarchBlack Installer — lib/checks.sh
# Preflight checks: root, UEFI, internet, dependencies
# ============================================================

check_root() {
    if [[ ${EUID:-0} -ne 0 ]]; then
        echo -e "${RED}Error: This script must be run as root.${NC}"
        echo ""
        echo "  sudo bash <(curl -fsSL https://raw.githubusercontent.com/ZarchBlack/zarch-installer/main/install.sh)"
        exit 1
    fi
}

check_uefi() {
    if [[ -d /sys/firmware/efi/efivars ]]; then
        CONFIG[uefi]="yes"
    else
        CONFIG[uefi]="no"
    fi
}

check_arch_iso() {
    if [[ ! -f /etc/arch-release ]]; then
        show_error "This script must be run from an Arch Linux live environment."
        exit 1
    fi
}

check_internet() {
    [[ "$INTERNET_OK" == "yes" ]] && return 0
    show_info "Checking internet connection..."
    if ping -c 1 -W 5 archlinux.org &>/dev/null; then
        INTERNET_OK="yes"
        show_success "Internet connection OK"
        return 0
    fi
    show_error "No internet connection. Please connect and try again."
    show_info "For WiFi: iwctl"
    exit 1
}

ensure_deps() {
    local need=()

    command -v gum       &>/dev/null || need+=("gum")
    command -v parted    &>/dev/null || need+=("parted")
    command -v arch-chroot &>/dev/null || need+=("arch-install-scripts")
    command -v sgdisk    &>/dev/null || need+=("gptfdisk")
    command -v mkfs.btrfs &>/dev/null || need+=("btrfs-progs")
    command -v mkfs.fat  &>/dev/null || need+=("dosfstools")
    command -v mkfs.ext4 &>/dev/null || need+=("e2fsprogs")
    command -v mkfs.xfs  &>/dev/null || need+=("xfsprogs")
    command -v cryptsetup &>/dev/null || need+=("cryptsetup")
    command -v curl      &>/dev/null || need+=("curl")

    if [[ ${#need[@]} -gt 0 ]]; then
        show_info "Installing required tools: ${need[*]}"
        pacman -Sy --noconfirm "${need[@]}" &>/dev/null \
            || { show_error "Failed to install dependencies."; exit 1; }
        show_success "Dependencies ready"
    fi
}
