#!/usr/bin/env bash
# ============================================================
#
#   ██████╗  █████╗ ██████╗  ██████╗██╗  ██╗
#  ╚════██╗██╔══██╗██╔══██╗██╔════╝██║  ██║
#   █████╔╝███████║██████╔╝██║     ███████║
#   ╚═══██╗██╔══██║██╔══██╗██║     ██╔══██║
#  ██████╔╝██║  ██║██║  ██║╚██████╗██║  ██║
#  ╚═════╝ ╚═╝  ╚═╝╚═╝  ╚═╝ ╚═════╝╚═╝  ╚═╝
#
#  ZarchBlack Installer — Phase 1
#  Base System: disk → pacstrap → GRUB → user
#
# ============================================================
#
# Author: ZarchBlack Team
# License: GPL-3.0
# Usage:  bash <(curl -fsSL https://raw.githubusercontent.com/ZarchBlack/zarch-installer/main/install.sh)
#
# ============================================================

set -Eeuo pipefail

# ── Source libraries ─────────────────────────────────────────
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/lib/config.sh"
source "${SCRIPT_DIR}/lib/ui.sh"
source "${SCRIPT_DIR}/lib/checks.sh"
source "${SCRIPT_DIR}/lib/disk.sh"
source "${SCRIPT_DIR}/lib/repos.sh"
source "${SCRIPT_DIR}/lib/base.sh"
source "${SCRIPT_DIR}/lib/bootloader.sh"
source "${SCRIPT_DIR}/lib/graphics.sh"
source "${SCRIPT_DIR}/lib/user.sh"
source "${SCRIPT_DIR}/lib/swap.sh"

trap 'on_err "$LINENO" "$BASH_COMMAND"' ERR

# ════════════════════════════════════════════════════════════
# CONFIGURATION MENUS
# ════════════════════════════════════════════════════════════

select_installer_language() {
    show_header
    show_section "🌐 Installer Language"
    echo ""
    show_info "Select the language for this installer interface"
    echo ""

    local langs=(
        "English" "Deutsch (German)" "Español (Spanish)"
        "Français (French)" "Italiano (Italian)"
        "Português (Portuguese)" "Русский (Russian)"
        "العربية (Arabic)" "中文 (Chinese)"
        "日本語 (Japanese)" "한국어 (Korean)"
    )

    local sel=""
    sel=$(printf '%s\n' "${langs[@]}" | gum choose --height 12 \
        --header "Choose language:") || true
    [[ -n "$sel" ]] && show_success "Language: $sel"
    sleep 0.4
}

select_locales() {
    show_header
    show_section "🗺️  System Locale & Keyboard"
    echo ""
    show_info "Select system locale"
    echo ""

    local locales=(
        "en_US.UTF-8" "en_GB.UTF-8" "de_DE.UTF-8" "fr_FR.UTF-8"
        "es_ES.UTF-8" "it_IT.UTF-8" "pt_BR.UTF-8" "pt_PT.UTF-8"
        "ru_RU.UTF-8" "ar_SA.UTF-8" "ja_JP.UTF-8" "ko_KR.UTF-8"
        "zh_CN.UTF-8" "zh_TW.UTF-8" "pl_PL.UTF-8" "nl_NL.UTF-8"
        "tr_TR.UTF-8" "sv_SE.UTF-8" "da_DK.UTF-8" "fi_FI.UTF-8"
        "el_GR.UTF-8" "he_IL.UTF-8" "uk_UA.UTF-8" "cs_CZ.UTF-8"
        "hu_HU.UTF-8" "ro_RO.UTF-8" "id_ID.UTF-8" "vi_VN.UTF-8"
    )

    local locale_sel=""
    locale_sel=$(printf '%s\n' "${locales[@]}" | \
        gum filter --placeholder "Search locale..." --height 12) || true
    [[ -n "$locale_sel" ]] && CONFIG[locale]="$locale_sel"
    show_success "Locale: ${CONFIG[locale]}"
    echo ""

    show_info "Select keyboard layout"
    echo ""
    local keyboards=(
        "us" "uk" "de" "fr" "es" "it" "pt-latin9" "br-abnt2"
        "ru" "ara" "pl" "cz" "hu" "gr" "il" "tr" "se" "no"
        "dk" "fi" "nl" "be" "ch" "at" "jp106" "kr"
        "dvorak" "colemak" "latam"
    )

    local kb_sel=""
    kb_sel=$(printf '%s\n' "${keyboards[@]}" | \
        gum filter --placeholder "Search layout..." --height 12) || true
    if [[ -n "$kb_sel" ]]; then
        CONFIG[keyboard]="$kb_sel"
        loadkeys "$kb_sel" 2>/dev/null || true
    fi
    show_success "Keyboard: ${CONFIG[keyboard]}"
    sleep 0.4
}

select_timezone() {
    show_header
    show_section "🕐 Timezone"
    echo ""
    show_info "Select your timezone"
    echo ""

    local regions=""
    regions=$(find /usr/share/zoneinfo -maxdepth 1 -type d -printf '%f\n' 2>/dev/null \
        | grep -vE '^(\+|posix|right|zoneinfo)$' | sort) || true

    local region=""
    region=$(echo "$regions" | \
        gum filter --placeholder "Search region..." --height 12 \
        --header "Select region:") || true

    if [[ -n "$region" ]]; then
        local cities=""
        cities=$(find "/usr/share/zoneinfo/$region" -type f -printf '%f\n' \
            2>/dev/null | sort) || true
        if [[ -n "$cities" ]]; then
            echo ""
            local city=""
            city=$(echo "$cities" | \
                gum filter --placeholder "Search city..." --height 12 \
                --header "Select city:") || true
            [[ -n "$city" ]] && CONFIG[timezone]="$region/$city" || \
                CONFIG[timezone]="$region"
        else
            CONFIG[timezone]="$region"
        fi
        show_success "Timezone: ${CONFIG[timezone]}"
    fi
    sleep 0.4
}

configure_hostname() {
    show_header
    show_section "💻 Hostname"
    echo ""
    show_info "Enter a hostname for your system (lowercase, hyphens allowed)"
    echo ""

    local hostname=""
    hostname=$(gum input --placeholder "zarchblack" \
        --value "${CONFIG[hostname]}" --width 40 \
        --header "Hostname:") || true

    if [[ "$hostname" =~ ^[a-z][a-z0-9-]*$ && ${#hostname} -le 63 ]]; then
        CONFIG[hostname]="$hostname"
        show_success "Hostname: ${CONFIG[hostname]}"
    else
        show_warning "Invalid hostname — using default: zarchblack"
        CONFIG[hostname]="zarchblack"
    fi
    sleep 0.4
}

configure_authentication() {
    show_header
    show_section "👤 User Account"
    echo ""
    show_info "Create your user account"
    echo ""

    local username=""
    username=$(gum input --placeholder "username" --width 40 \
        --header "Username (lowercase):") || true

    if [[ ! "$username" =~ ^[a-z_][a-z0-9_-]*$ || \
          ${#username} -gt 32 || -z "$username" ]]; then
        show_warning "Invalid username — using 'user'"
        username="user"
    fi
    CONFIG[username]="$username"
    show_success "Username: ${CONFIG[username]}"
    echo ""

    local p1="" p2=""
    p1=$(gum input --password --placeholder "Password for $username" --width 50) || true
    p2=$(gum input --password --placeholder "Confirm password" --width 50)       || true

    if [[ "$p1" == "$p2" && ${#p1} -ge 1 ]]; then
        CONFIG[user_password]="$p1"
        show_success "User password set"
    else
        show_error "Passwords don't match — please try again"
        sleep 1
        configure_authentication
        return
    fi

    echo ""
    show_section "🔐 Root Password"
    echo ""

    if confirm_action "Use same password for root?"; then
        CONFIG[root_password]="${CONFIG[user_password]}"
        show_success "Root password set (same as user)"
    else
        local r1="" r2=""
        r1=$(gum input --password --placeholder "Root password" --width 50) || true
        r2=$(gum input --password --placeholder "Confirm root password" --width 50) || true

        if [[ "$r1" == "$r2" && -n "$r1" ]]; then
            CONFIG[root_password]="$r1"
            show_success "Root password set"
        else
            show_warning "Passwords don't match — using user password for root"
            CONFIG[root_password]="${CONFIG[user_password]}"
        fi
    fi
    sleep 0.4
}

configure_parallel_downloads() {
    show_header
    show_section "⚡ Parallel Downloads"
    echo ""
    show_info "Faster downloads speed up installation"
    echo ""

    local opts=(
        "3   │ Conservative (slow connection)"
        "5   │ Default"
        "10  │ Fast (recommended)"
        "15  │ Maximum (excellent connection)"
    )

    local sel=""
    sel=$(printf '%s\n' "${opts[@]}" | gum choose --height 6 \
        --header "Parallel downloads:") || true
    [[ -n "$sel" ]] && CONFIG[parallel_downloads]=$(echo "$sel" | awk '{print $1}')
    show_success "Parallel downloads: ${CONFIG[parallel_downloads]}"
    sleep 0.4
}

select_aur_helper() {
    show_header
    show_section "📦 AUR Helper"
    echo ""

    local helpers=(
        "paru  │ Rust-based, feature-rich (Recommended)"
        "yay   │ Go-based, very popular"
    )

    local sel=""
    sel=$(printf '%s\n' "${helpers[@]}" | gum choose --height 4 \
        --header "AUR Helper:") || true
    [[ -n "$sel" ]] && CONFIG[aur_helper]=$(echo "$sel" | awk '{print $1}')
    show_success "AUR helper: ${CONFIG[aur_helper]}"
    sleep 0.4
}

# ════════════════════════════════════════════════════════════
# MAIN MENU
# ════════════════════════════════════════════════════════════

_validate_config() {
    local errs=()

    if [[ "${CONFIG[partition_mode]}" == "manual" ]]; then
        [[ -z "${CONFIG[root_part]}" ]] && errs+=("Root partition not configured")
        [[ -n "${CONFIG[root_part]}" && ! -b "${CONFIG[root_part]}" ]] && \
            errs+=("Root partition '${CONFIG[root_part]}' is not a block device")
    else
        [[ -z "${CONFIG[disk]}" ]] && errs+=("Disk not configured")
    fi

    [[ -z "${CONFIG[username]}" ]]      && errs+=("User account not configured")
    [[ -z "${CONFIG[user_password]}" ]] && errs+=("User password not set")
    [[ -z "${CONFIG[root_password]}" ]] && errs+=("Root password not set")

    if [[ ${#errs[@]} -gt 0 ]]; then
        show_header
        gum style --foreground 196 --bold --margin "1 2" "❌ Configuration Incomplete"
        echo ""
        for e in "${errs[@]}"; do show_error "$e"; done
        echo ""
        pause
        return 1
    fi
    return 0
}

_show_summary() {
    show_header
    show_section "📋 Installation Summary"
    echo ""

    local enc_status="No"
    [[ "${CONFIG[encrypt]}" == "yes" && "${CONFIG[encrypt_boot]}" == "yes" ]] && \
        enc_status="Yes (LUKS2, root + boot)"
    [[ "${CONFIG[encrypt]}" == "yes" && "${CONFIG[encrypt_boot]}" == "no"  ]] && \
        enc_status="Yes (LUKS2, root only)"

    local boot_mode="BIOS/Legacy"
    [[ "${CONFIG[uefi]}" == "yes" ]] && boot_mode="UEFI"

    local disk_info="${CONFIG[disk]:-Manual: ${CONFIG[root_part]}}"

    gum style --border rounded --border-foreground 212 --padding "1 2" --margin "0 2" \
        "Locale:           ${CONFIG[locale]}" \
        "Keyboard:         ${CONFIG[keyboard]}" \
        "Timezone:         ${CONFIG[timezone]}" \
        "Hostname:         ${CONFIG[hostname]}" \
        "" \
        "Username:         ${CONFIG[username]}" \
        "" \
        "Disk:             ${disk_info}" \
        "Filesystem:       ${CONFIG[filesystem]}" \
        "Encryption:       ${enc_status}" \
        "Swap:             ${CONFIG[swap]}" \
        "" \
        "Desktop:          KDE Plasma (ZarchBlack edition)" \
        "Kernel:           linux-zen (+ linux fallback)" \
        "AUR Helper:       ${CONFIG[aur_helper]}" \
        "Graphics:         ${CONFIG[gfx_driver]}" \
        "Boot Mode:        ${boot_mode}" \
        "Bootloader:       GRUB (ZarchBlack)"

    echo ""
    if [[ "${CONFIG[partition_mode]}" == "auto" ]]; then
        gum style --foreground 196 --bold --margin "0 2" \
            "⚠️  ALL DATA ON ${CONFIG[disk]} WILL BE PERMANENTLY ERASED!"
    else
        gum style --foreground 196 --bold --margin "0 2" \
            "⚠️  ${CONFIG[root_part]} will be formatted as root partition!"
    fi
    echo ""
}

show_main_menu() {
    while true; do
        show_header

        local boot_mode="BIOS"
        [[ "${CONFIG[uefi]}" == "yes" ]] && boot_mode="UEFI"

        local disk_info=""
        if [[ "${CONFIG[partition_mode]}" == "manual" ]]; then
            disk_info="Manual: ${CONFIG[root_part]:-Not configured}"
        else
            disk_info="${CONFIG[disk]:-Not configured}"
        fi
        [[ -n "${CONFIG[disk]}" || -n "${CONFIG[root_part]}" ]] && \
            disk_info+=" (${CONFIG[filesystem]}"
        [[ "${CONFIG[encrypt]}" == "yes" ]] && disk_info+=", encrypted"
        [[ -n "${CONFIG[disk]}" || -n "${CONFIG[root_part]}" ]] && disk_info+=")"

        gum style --foreground 245 --margin "0 2" "Boot Mode: ${boot_mode}"
        echo ""

        local menu_items=(
            ""
            "1.  Language              │ (installer UI language)"
            "2.  Locale & Keyboard     │ ${CONFIG[locale]} / ${CONFIG[keyboard]}"
            "3.  Timezone              │ ${CONFIG[timezone]}"
            "4.  Hostname              │ ${CONFIG[hostname]}"
            "5.  Disk & Partitioning   │ ${disk_info}"
            "6.  Swap                  │ ${CONFIG[swap]}"
            "7.  Graphics Driver       │ ${CONFIG[gfx_driver]}"
            "8.  User Account          │ ${CONFIG[username]:-Not configured}"
            "9.  Parallel Downloads    │ ${CONFIG[parallel_downloads]}"
            "10. AUR Helper            │ ${CONFIG[aur_helper]}"
            "──────────────────────────────────────────────────────"
            "11. ▶ Start Installation"
            "0.  Exit"
        )

        local sel=""
        sel=$(printf '%s\n' "${menu_items[@]}" | \
            gum choose --height 20 \
            --header $'⚡ Configure your ZarchBlack installation:\n') || true

        case "$sel" in
            "1."*)  select_installer_language ;;
            "2."*)  select_locales ;;
            "3."*)  select_timezone ;;
            "4."*)  configure_hostname ;;
            "5."*)  select_partitioning_mode ;;
            "6."*)  configure_swap_menu ;;
            "7."*)  select_graphics_driver ;;
            "8."*)  configure_authentication ;;
            "9."*)  configure_parallel_downloads ;;
            "10."*) select_aur_helper ;;
            "11."*)
                if _validate_config; then
                    _show_summary
                    local confirm_msg="THIS WILL ERASE ${CONFIG[disk]:-${CONFIG[root_part]}} — Start installation?"
                    if confirm_action "$confirm_msg"; then
                        perform_installation
                        break
                    fi
                fi
                ;;
            "0."*)
                confirm_action "Exit the installer?" && { echo "Cancelled."; exit 0; }
                ;;
        esac
    done
}

# ════════════════════════════════════════════════════════════
# PERFORM INSTALLATION
# ════════════════════════════════════════════════════════════

perform_installation() {
    show_header
    gum style --foreground 212 --bold --margin "1 2" \
        "🚀 Starting ZarchBlack Installation..."
    echo ""

    run_step "Partitioning disk..."               partition_disk
    [[ "${CONFIG[encrypt]}" == "yes" ]] && \
        run_step "Setting up LUKS2 encryption..."  setup_encryption
    run_step "Formatting partitions..."            format_partitions
    run_step "Mounting filesystems..."             mount_filesystems

    show_info "Installing base system — this will take several minutes..."
    install_base_system
    show_success "Base system installed"

    show_info "Adding ZarchBlack & Chaotic-AUR repositories..."
    add_system_repos
    show_success "Repositories configured"

    run_step "Configuring system (locale, hostname, network)..." configure_system
    run_step "Installing GRUB bootloader..."                     install_bootloader
    run_step "Configuring BTRFS snapshots (Snapper)..."          setup_snapper
    run_step "Installing GPU drivers..."                         install_graphics
    run_step "Creating user account..."                          create_user
    run_step "Configuring swap..."                               setup_swap_system

    show_info "Preparing ZarchBlack KDE setup script..."
    _prepare_kde_installer
    show_success "KDE setup ready"

    echo ""
    gum style --foreground 82 --bold --border double --border-foreground 82 \
        --align center --width 64 --margin "1 2" --padding "1 2" \
        "🎉 Base Installation Complete! 🎉" \
        "" \
        "The system will now chroot into your new installation" \
        "to install KDE Plasma and ZarchBlack configurations."
    echo ""
    pause "Press Enter to continue to KDE setup..."

    _run_kde_installer

    show_header
    gum style --foreground 82 --bold --border double --border-foreground 82 \
        --align center --width 64 --margin "1 2" --padding "1 2" \
        "✨ ZarchBlack Installation Complete! ✨" \
        "" \
        "Your ZarchBlack system is ready!" \
        "" \
        "Remove the installation media and reboot:" \
        "  reboot"
    echo ""
}

# ── Copy zarch-kde.sh into new system & run via arch-chroot ──
_prepare_kde_installer() {
    local user="${CONFIG[username]}"
    local user_home="$MOUNTPOINT/home/${user}"

    mkdir -p "$user_home"

    if [[ -f "${SCRIPT_DIR}/zarch-kde.sh" ]]; then
        cp "${SCRIPT_DIR}/zarch-kde.sh" "${user_home}/zarch-kde.sh"
    else
        curl -fsSL "https://raw.githubusercontent.com/ZarchBlack/zarch-installer/main/zarch-kde.sh" \
            -o "${user_home}/zarch-kde.sh" || {
                show_error "Could not download zarch-kde.sh!"
                exit 1
            }
    fi
    chmod +x "${user_home}/zarch-kde.sh"
    arch-chroot "$MOUNTPOINT" chown "${user}:${user}" "/home/${user}/zarch-kde.sh"
}

_run_kde_installer() {
    local user="${CONFIG[username]}"
    local user_home="/home/${user}"

    show_header
    gum style --foreground 212 --bold --margin "1 2" \
        "🎨 Running ZarchBlack KDE Setup (as ${user})..."
    echo ""

    [[ ! -f "$MOUNTPOINT${user_home}/zarch-kde.sh" ]] && {
        show_error "KDE installer not found!"
        return 1
    }

    arch-chroot "$MOUNTPOINT" chown -R "${user}:${user}" "$user_home"

    # Grant temporary passwordless sudo for the setup phase
    echo "${user} ALL=(ALL:ALL) NOPASSWD: ALL" \
        > "$MOUNTPOINT/etc/sudoers.d/99-zarch-installer"
    chmod 0440 "$MOUNTPOINT/etc/sudoers.d/99-zarch-installer"

    arch-chroot "$MOUNTPOINT" su -l "$user" -c \
        "bash '${user_home}/zarch-kde.sh' '${CONFIG[aur_helper]}' '${CONFIG[filesystem]}'"

    # Remove temporary sudo rule
    rm -f "$MOUNTPOINT/etc/sudoers.d/99-zarch-installer"
}

# ════════════════════════════════════════════════════════════
# MAIN ENTRY POINT
# ════════════════════════════════════════════════════════════

main() {
    check_root
    check_uefi
    check_arch_iso

    if ! command -v gum &>/dev/null; then
        check_internet
        ensure_deps
    fi

    trap 'on_err "$LINENO" "$BASH_COMMAND"' ERR

    show_main_menu
}

main "$@"
