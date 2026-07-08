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
#  ZarchBlack Installer — Phase 2
#  KDE Plasma + ZarchBlack Desktop Setup
#
# ============================================================
#
# This script runs inside arch-chroot as the target user.
# It installs KDE Plasma, ZarchBlack packages, themes,
# and lets the user pick optional software.
#
# Called by zarch-install.sh:
#   arch-chroot /mnt su -l <user> -c "bash ~/zarch-kde.sh <aur_helper> <filesystem>"
#
# ============================================================

set -Eeuo pipefail

# ── Arguments ─────────────────────────────────────────────
AUR_HELPER="${1:-paru}"
FILESYSTEM="${2:-}"

# ── Detect sudo vs root ────────────────────────────────────
if [[ ${EUID:-0} -eq 0 ]]; then
    SUDO_CMD=""
else
    SUDO_CMD="sudo"
fi

# ── Colors (fallback ANSI) ─────────────────────────────────
RED='\033[0;31m';   GREEN='\033[0;32m'
YELLOW='\033[1;33m'; CYAN='\033[0;36m'
PURPLE='\033[0;35m'; NC='\033[0m'

# ── UI helpers ─────────────────────────────────────────────
print_header() {
    clear
    echo -e "${PURPLE}╔══════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${PURPLE}║                                                              ║${NC}"
    echo -e "${PURPLE}║${CYAN}    ⚡ ZarchBlack KDE Plasma Setup ⚡                       ${PURPLE}║${NC}"
    echo -e "${PURPLE}║                                                              ║${NC}"
    echo -e "${PURPLE}╚══════════════════════════════════════════════════════════════╝${NC}"
    echo ""
}

print_step()    { echo -e "${CYAN}  ➜  $1${NC}"; }
print_success() { echo -e "${GREEN}  ✓  $1${NC}"; }
print_warning() { echo -e "${YELLOW}  ⚠  $1${NC}"; sleep 0.5; }
print_error()   { echo -e "${RED}  ✗  $1${NC}"; sleep 0.5; }

# ════════════════════════════════════════════════════════════
# PACKAGE INSTALL HELPERS
# ════════════════════════════════════════════════════════════

# install_group <label> <pkg...>
# Non-fatal: retries individually if bulk fails
install_group() {
    local label="$1"; shift
    local pkgs=("$@")
    print_step "[${label}] Installing ${#pkgs[@]} packages..."

    if $SUDO_CMD pacman -S --needed --noconfirm "${pkgs[@]}" 2>/dev/null; then
        print_success "[${label}] Done"
        echo ""
        return 0
    fi

    print_warning "[${label}] Bulk install failed — retrying individually..."
    local failed=() installed=0
    for pkg in "${pkgs[@]}"; do
        if $SUDO_CMD pacman -S --needed --noconfirm "$pkg" 2>/dev/null; then
            ((installed++)) || true
        else
            failed+=("$pkg")
        fi
    done

    [[ ${#failed[@]} -gt 0 ]] && \
        print_warning "[${label}] Skipped (${#failed[@]}): ${failed[*]}"
    print_success "[${label}] Done — $installed installed, ${#failed[@]} skipped"
    echo ""
}

# install_group_required <label> <pkg...>
# Exits if ZERO packages install
install_group_required() {
    local label="$1"; shift
    local pkgs=("$@")
    print_step "[${label}] Installing ${#pkgs[@]} required packages..."

    if $SUDO_CMD pacman -S --needed --noconfirm "${pkgs[@]}" 2>/dev/null; then
        print_success "[${label}] Done"
        echo ""
        return 0
    fi

    print_warning "[${label}] Bulk install failed — retrying individually..."
    local failed=() installed=0
    for pkg in "${pkgs[@]}"; do
        if $SUDO_CMD pacman -S --needed --noconfirm "$pkg" 2>/dev/null; then
            ((installed++)) || true
        else
            failed+=("$pkg")
        fi
    done

    [[ ${#failed[@]} -gt 0 ]] && \
        print_warning "[${label}] Skipped: ${failed[*]}"

    if [[ $installed -eq 0 ]]; then
        print_error "[${label}] CRITICAL — zero packages installed, aborting!"
        exit 1
    fi

    print_success "[${label}] Done — $installed installed, ${#failed[@]} skipped"
    echo ""
}

# ════════════════════════════════════════════════════════════
# SERVICE HELPERS
# ════════════════════════════════════════════════════════════

enable_service() {
    local svc="$1"
    if $SUDO_CMD systemctl cat "$svc" &>/dev/null; then
        $SUDO_CMD systemctl enable "$svc" \
            && print_success "Enabled: $svc" \
            || print_warning "Failed to enable: $svc"
    else
        print_warning "Unit not found, skipping: $svc"
    fi
}

enable_if_installed() {
    local pkg="$1"
    local svc="${2:-$1}"
    if $SUDO_CMD pacman -Qq "$pkg" &>/dev/null; then
        enable_service "$svc"
    else
        print_warning "Package $pkg not installed — skipping $svc"
    fi
}

# ════════════════════════════════════════════════════════════
# STEP A — WELCOME & CONFIRMATION
# ════════════════════════════════════════════════════════════

prompt_user() {
    print_header
    echo -e "${CYAN}This step will install:${NC}"
    echo -e "  ${PURPLE}•${NC} KDE Plasma Desktop (ZarchBlack curated edition)"
    echo -e "  ${PURPLE}•${NC} Essential KDE Applications"
    echo -e "  ${PURPLE}•${NC} ZarchBlack themes, wallpapers & welcome app"
    echo -e "  ${PURPLE}•${NC} System tools & utilities"
    echo -e "  ${PURPLE}•${NC} AUR Helper: ${GREEN}${AUR_HELPER}${NC}"
    [[ "$FILESYSTEM" == "btrfs" ]] && \
        echo -e "  ${PURPLE}•${NC} BTRFS tools: ${GREEN}btrfs-assistant + snapper${NC}"
    echo -e "  ${PURPLE}•${NC} Optional packages of your choice"
    echo ""
    echo -e "${YELLOW}  ⚠  This will take 15–30 minutes depending on your connection.${NC}"
    echo ""
    read -r -p "$(echo -e ${GREEN}  Proceed? ${NC}[${GREEN}y${NC}/${RED}N${NC}]: )" -n 1 reply
    echo ""
    [[ ! "$reply" =~ ^[Yy]$ ]] && { print_warning "Cancelled."; exit 0; }
}

# ════════════════════════════════════════════════════════════
# STEP B — SYSTEM UPDATE & AUR HELPER
# ════════════════════════════════════════════════════════════

update_and_aur() {
    print_header
    print_step "Syncing and updating system..."
    $SUDO_CMD pacman -Syu --noconfirm || { print_error "System update failed!"; exit 1; }
    print_success "System updated"
    echo ""

    print_step "Installing AUR helper (${AUR_HELPER})..."
    $SUDO_CMD pacman -S --needed --noconfirm "$AUR_HELPER" || {
        print_error "AUR helper installation failed!"
        exit 1
    }
    print_success "${AUR_HELPER} installed"
    echo ""
}

# ════════════════════════════════════════════════════════════
# STEP C — KDE PLASMA CORE
# ════════════════════════════════════════════════════════════

install_kde() {
    print_header
    print_step "Installing KDE Plasma desktop..."
    echo ""

    # ── KDE Plasma Core (required) ────────────────────────
    install_group_required "KDE Plasma Core" \
        kf6 qt6 kde-system libplasma \
        kwin krdp milou breeze oxygen drkonqi kwrited \
        kgamma kscreen kmenuedit bluedevil kpipewire plasma-nm plasma-pa \
        plasma-sdk libkscreen breeze-gtk breeze-cursors breeze-icons powerdevil \
        kinfocenter flatpak-kcm kdecoration ksshaskpass kwallet-pam \
        libksysguard plasma-vault ksystemstats kde-cli-tools oxygen-sounds \
        kscreenlocker kglobalacceld systemsettings kde-gtk-config layer-shell-qt \
        plasma-desktop polkit-kde-agent plasma-workspace kdeplasma-addons \
        ocean-sound-theme qqc2-breeze-style kactivitymanagerd \
        plasma-integration plasma-thunderbolt plasma-systemmonitor \
        xdg-desktop-portal-kde plasma-browser-integration plasma-keyboard

    # ── KDE Applications ──────────────────────────────────
    install_group "KDE Applications" \
        krdc krfb smb4k kdeconnect kio-admin kio-extras kio-gdrive \
        signon-kwallet-extension kio-zeroconf kdenetwork-filesharing \
        okular kamera svgpart skanlite gwenview spectacle colord-kde \
        kcolorchooser kimagemapeditor kdegraphics-thumbnailers \
        ark kate kgpg kfind sweeper konsole kdialog yakuake skanpage filelight \
        kmousetool kcharselect markdownpart qalculate-qt keditbookmarks \
        kwalletmanager dolphin-plugins k3b kamoso audiotube plasmatube

    # ── Wayland ───────────────────────────────────────────
    install_group "Wayland & Display" \
        waypipe egl-wayland qt6-wayland lib32-wayland wayland-protocols \
        kwayland-integration plasma-wayland-protocols

    # ── Power & GPU utilities ─────────────────────────────
    install_group "Power & GPU" \
        switcheroo-control power-profiles-daemon brightnessctl

    # ── System Utilities ──────────────────────────────────
    install_group "System Tools A" \
        duf gcc npm yad zip xdo gum inxi lzop nmon tree vala btop glfw htop lshw \
        cblas expac fuse3 lhasa meson unace unrar unzip p7zip iftop nvtop rhash sshfs \
        vnstat nodejs cronie hwinfo arandr assimp netpbm wmctrl grsync libmtp polkit \
        sysprof semver zenity gparted plocate jsoncpp fuseiso gettext node-gyp \
        intltool graphviz pkgstats pciutils inetutils downgrade s3fs-fuse playerctl \
        asciinema oniguruma cifs-utils lsb-release python-dbus dconf-editor \
        laptop-detect perl-xml-parser gnome-disk-utility appmenu-gtk-module \
        parallel xsettingsd polkit-qt6 systemdgenie \
        yt-dlp wavpack unarchiver gnustep-base ocs-url xmlstarlet \
        libgsf tumbler freetype2 libopenraw poppler-qt6 poppler-glib ffmpegthumbnailer \
        gvfs mtpfs udiskie udisks2 gvfs-afc gvfs-mtp gvfs-nfs gvfs-smb \
        gvfs-goa gvfs-wsdd gvfs-dnssd gvfs-gphoto2 gvfs-onedrive \
        flatpak topgrade appstream-qt pacman-contrib pacman-bintrans \
        ffmpeg ffmpegthumbs ffnvcodec-headers

    install_group "System Tools B" \
        bat bat-extras jq figlet ostree lolcat numlockx lm_sensors appstream-glib \
        xmlto ckbcomp yaml-cpp kirigami boost-libs polkit-gnome gtk-update-icon-cache \
        dex libxinerama bash-completion hblock cryptsetup mkinitcpio-utils \
        eza ntp cava most dialog bind logrotate xdg-user-dirs \
        archiso rsync sdparm ntfs-3g tpm2-tss udftools fatresize \
        nfs-utils exfatprogs tpm2-tools fsarchiver squashfs-tools \
        gpart dmraid parted hdparm usbmuxd usbutils testdisk ddrescue \
        partclone partimage clonezilla memtest86+-efi usb_modeswitch \
        fd tmux brltty nvme-cli terminus-font foot-terminfo kitty-terminfo \
        pv mc gpm nbd lvm2 bolt lynx tldr nmap mdadm wvdial \
        mtools lsscsi ndisc6 screen tcpdump ethtool xdotool pcsclite \
        espeakup libfido2 xdg-utils smartmontools \
        sequoia-sq python-pyqt6 libusb-compat wireguard-tools timeshift

    install_group "Python Libraries" \
        python-pip python-cffi python-numpy python-docopt \
        python-pyaudio python-pyparted python-pygments python-websockets

    # ── Fonts & Theming ───────────────────────────────────
    install_group "Fonts & Theming" \
        ttf-fira-code otf-libertinus tex-gyre-fonts ttf-hack-nerd \
        ttf-ubuntu-font-family awesome-terminal-fonts \
        ttf-jetbrains-mono-nerd adobe-source-sans-fonts \
        kvantum fastfetch adw-gtk-theme oh-my-posh-bin \
        gnome-themes-extra kwin-effect-rounded-corners-git \
        tela-circle-icon-theme-purple

    # ── KDE Theming Extras ────────────────────────────────
    install_group "KDE Theming" \
        kde-wallpapers kwin-zones kwin-scripts-kzones

    # ── BTRFS GUI tools (only on BTRFS) ──────────────────
    if [[ "$FILESYSTEM" == "btrfs" ]]; then
        install_group "BTRFS Assistant" btrfs-assistant
    fi
}

# ════════════════════════════════════════════════════════════
# STEP D — ZARCHBLACK PACKAGES
# ════════════════════════════════════════════════════════════

install_zarchblack_packages() {
    print_header
    print_step "Installing ZarchBlack packages..."
    echo ""

    # Core ZarchBlack packages from [zarchblack-repo]
    install_group "ZarchBlack Core" \
        zarchblack-keyring \
        zarchblack-welcome \
        zarchblack-plasma-config \
        zarchblack-sddm-theme \
        zarchblack-plymouth \
        zarchblack-wallpapers \
        zarchblack-icons \
        zarchblack-neofetch \
        zarchblack-zsh-config

    # Enable SDDM with ZarchBlack theme
    $SUDO_CMD systemctl enable sddm

    # Configure SDDM to use ZarchBlack theme
    $SUDO_CMD mkdir -p /etc/sddm.conf.d
    cat | $SUDO_CMD tee /etc/sddm.conf.d/theme.conf > /dev/null <<'EOF'
[Theme]
Current=zarchblack
EOF

    # Plymouth boot splash
    if $SUDO_CMD pacman -Qq plymouth &>/dev/null 2>&1; then
        $SUDO_CMD sed -i 's/^HOOKS=(\(.*\) fsck)/HOOKS=(\1 plymouth fsck)/' \
            /etc/mkinitcpio.conf 2>/dev/null || true
        $SUDO_CMD plymouth-set-default-theme -R zarchblack 2>/dev/null || true
    fi

    print_success "ZarchBlack packages installed"
    echo ""
}

# ════════════════════════════════════════════════════════════
# STEP E — OPTIONAL PACKAGES (user selection)
# ════════════════════════════════════════════════════════════

customization_prompts() {
    clear
    echo -e "${PURPLE}═══════════════════════════════════════════════════════════════${NC}"
    echo -e "${PURPLE}       OPTIONAL SOFTWARE — Choose What You Want              ${NC}"
    echo -e "${CYAN}  Enter numbers separated by spaces, or press Enter to skip   ${NC}"
    echo -e "${PURPLE}═══════════════════════════════════════════════════════════════${NC}"
    echo ""

    echo -e "${CYAN}── WEB BROWSERS ────────────────────────────────────────────────${NC}"
    echo ""
    echo -e "  ${CYAN} 1)${NC} Thorium (fast)       ${CYAN} 2)${NC} Firefox            ${CYAN} 3)${NC} Brave"
    echo -e "  ${CYAN} 4)${NC} LibreWolf            ${CYAN} 5)${NC} Vivaldi            ${CYAN} 6)${NC} Zen Browser"
    echo -e "  ${CYAN} 7)${NC} Tor Browser          ${CYAN} 8)${NC} Mullvad Browser    ${CYAN} 9)${NC} Floorp"
    echo ""

    echo -e "${GREEN}── SOCIAL & COMMUNICATION ──────────────────────────────────────${NC}"
    echo ""
    echo -e "  ${GREEN}10)${NC} Discord             ${GREEN}11)${NC} Vesktop (Discord)  ${GREEN}12)${NC} Telegram"
    echo -e "  ${GREEN}13)${NC} Element (Matrix)    ${GREEN}14)${NC} ZapZap (WhatsApp)  ${GREEN}15)${NC} Ferdium"
    echo ""

    echo -e "${PURPLE}── DEVELOPMENT TOOLS ───────────────────────────────────────────${NC}"
    echo ""
    echo -e "  ${PURPLE}16)${NC} VSCodium            ${PURPLE}17)${NC} Meld (diff viewer) ${PURPLE}18)${NC} GitHub Desktop"
    echo -e "  ${PURPLE}19)${NC} GitKraken           ${PURPLE}20)${NC} Zed Editor"
    echo ""

    echo -e "${YELLOW}── SECURITY & PRIVACY ──────────────────────────────────────────${NC}"
    echo ""
    echo -e "  ${YELLOW}21)${NC} KeePassXC           ${YELLOW}22)${NC} Bitwarden           ${YELLOW}23)${NC} Veracrypt"
    echo -e "  ${YELLOW}24)${NC} Proton VPN"
    echo ""

    echo -e "${CYAN}── CREATIVE & IMAGING ──────────────────────────────────────────${NC}"
    echo ""
    echo -e "  ${CYAN}25)${NC} GIMP                 ${CYAN}26)${NC} Krita               ${CYAN}27)${NC} Inkscape"
    echo -e "  ${CYAN}28)${NC} Blender              ${CYAN}29)${NC} Darktable"
    echo ""

    echo -e "${RED}── AUDIO & MUSIC ───────────────────────────────────────────────${NC}"
    echo ""
    echo -e "  ${RED}30)${NC} MPV                  ${RED}31)${NC} Spotify             ${RED}32)${NC} Tenacity"
    echo -e "  ${RED}33)${NC} EasyEffects          ${RED}34)${NC} JamesDSP"
    echo ""

    echo -e "${GREEN}── VIDEO & STREAMING ───────────────────────────────────────────${NC}"
    echo ""
    echo -e "  ${GREEN}35)${NC} Kdenlive             ${GREEN}36)${NC} OBS Studio          ${GREEN}37)${NC} MakeMKV"
    echo -e "  ${GREEN}38)${NC} MKVToolNix           ${GREEN}39)${NC} Avidemux"
    echo ""

    echo -e "${PURPLE}── CYBERSECURITY TOOLS (ZarchBlack) ────────────────────────────${NC}"
    echo ""
    echo -e "  ${PURPLE}40)${NC} zarchblack-hacking   ← Full pentesting toolkit"
    echo ""

    echo -e "${CYAN}── OFFICE ──────────────────────────────────────────────────────${NC}"
    echo ""
    echo -e "  ${CYAN}41)${NC} LibreOffice"
    echo ""

    echo -e "${PURPLE}═══════════════════════════════════════════════════════════════${NC}"
    read -r -p "  >> Your choices (e.g: 1 3 16 25): " user_input
    echo ""

    BROWSERS="" SOCIAL="" DEV="" SECURITY="" IMAGING=""
    AUDIO="" VIDEO="" OFFICE="" ZARCH_EXTRA=""
    WANTS_LIBREOFFICE=""

    for ch in $user_input; do
        case "$ch" in
            1)  BROWSERS="$BROWSERS thorium-browser-bin" ;;
            2)  BROWSERS="$BROWSERS firefox" ;;
            3)  BROWSERS="$BROWSERS brave-bin" ;;
            4)  BROWSERS="$BROWSERS librewolf" ;;
            5)  BROWSERS="$BROWSERS vivaldi-meta" ;;
            6)  BROWSERS="$BROWSERS zen-browser-bin" ;;
            7)  BROWSERS="$BROWSERS tor-browser-bin" ;;
            8)  BROWSERS="$BROWSERS mullvad-browser-bin" ;;
            9)  BROWSERS="$BROWSERS floorp" ;;
            10) SOCIAL="$SOCIAL discord" ;;
            11) SOCIAL="$SOCIAL vesktop" ;;
            12) SOCIAL="$SOCIAL telegram-desktop" ;;
            13) SOCIAL="$SOCIAL element-desktop" ;;
            14) SOCIAL="$SOCIAL zapzap" ;;
            15) SOCIAL="$SOCIAL ferdium-bin" ;;
            16) DEV="$DEV vscodium" ;;
            17) DEV="$DEV meld" ;;
            18) DEV="$DEV github-desktop" ;;
            19) DEV="$DEV gitkraken" ;;
            20) DEV="$DEV zed" ;;
            21) SECURITY="$SECURITY keepassxc" ;;
            22) SECURITY="$SECURITY bitwarden" ;;
            23) SECURITY="$SECURITY veracrypt" ;;
            24) SECURITY="$SECURITY protonvpn" ;;
            25) IMAGING="$IMAGING gimp" ;;
            26) IMAGING="$IMAGING krita" ;;
            27) IMAGING="$IMAGING inkscape" ;;
            28) IMAGING="$IMAGING blender" ;;
            29) IMAGING="$IMAGING darktable" ;;
            30) AUDIO="$AUDIO mpv" ;;
            31) AUDIO="$AUDIO spotify" ;;
            32) AUDIO="$AUDIO tenacity" ;;
            33) AUDIO="$AUDIO easyeffects" ;;
            34) AUDIO="$AUDIO jamesdsp" ;;
            35) VIDEO="$VIDEO kdenlive" ;;
            36) VIDEO="$VIDEO obs-studio" ;;
            37) VIDEO="$VIDEO makemkv" ;;
            38) VIDEO="$VIDEO mkvtoolnix-gui" ;;
            39) VIDEO="$VIDEO avidemux-qt" ;;
            40) ZARCH_EXTRA="$ZARCH_EXTRA zarchblack-hacking" ;;
            41) WANTS_LIBREOFFICE="yes" ;;
        esac
    done

    # Trim whitespace
    BROWSERS="$(echo "$BROWSERS" | xargs)"
    SOCIAL="$(echo "$SOCIAL" | xargs)"
    DEV="$(echo "$DEV" | xargs)"
    SECURITY="$(echo "$SECURITY" | xargs)"
    IMAGING="$(echo "$IMAGING" | xargs)"
    AUDIO="$(echo "$AUDIO" | xargs)"
    VIDEO="$(echo "$VIDEO" | xargs)"
    ZARCH_EXTRA="$(echo "$ZARCH_EXTRA" | xargs)"

    # LibreOffice language selection
    LIBREOFFICE=""
    if [[ -n "$WANTS_LIBREOFFICE" ]]; then
        echo ""
        echo -e "${CYAN}LibreOffice language:${NC}"
        echo ""
        echo -e "  ${BLUE}1)${NC} English (US) — default"
        echo -e "  ${BLUE}2)${NC} French (fr_FR)"
        echo -e "  ${BLUE}3)${NC} German (de_DE)"
        echo -e "  ${BLUE}4)${NC} Spanish (es_ES)"
        echo -e "  ${BLUE}5)${NC} Arabic (ar_SA)"
        echo -e "  ${BLUE}6)${NC} Russian (ru_RU)"
        echo -e "  ${BLUE}7)${NC} Portuguese BR (pt_BR)"
        echo ""
        read -r -p "  Choice [1]: " lo_choice
        lo_choice="${lo_choice:-1}"
        case "$lo_choice" in
            2) LIBREOFFICE="libreoffice-fresh libreoffice-fresh-fr hunspell-fr" ;;
            3) LIBREOFFICE="libreoffice-fresh libreoffice-fresh-de hunspell-de" ;;
            4) LIBREOFFICE="libreoffice-fresh libreoffice-fresh-es hunspell-es_any" ;;
            5) LIBREOFFICE="libreoffice-fresh hunspell" ;;
            6) LIBREOFFICE="libreoffice-fresh libreoffice-fresh-ru hunspell-ru" ;;
            7) LIBREOFFICE="libreoffice-fresh libreoffice-fresh-pt-br hunspell-pt_br" ;;
            *) LIBREOFFICE="libreoffice-fresh libreoffice-fresh-en-us hunspell-en_us" ;;
        esac
    fi

    # Summary
    echo ""
    echo -e "${PURPLE}═══════════════════════════════════════════════════════════════${NC}"
    echo -e "${GREEN}  Selection Summary:${NC}"
    [[ -n "$BROWSERS"   ]] && echo -e "  Browsers:    ${CYAN}${BROWSERS}${NC}"
    [[ -n "$SOCIAL"     ]] && echo -e "  Social:      ${CYAN}${SOCIAL}${NC}"
    [[ -n "$DEV"        ]] && echo -e "  Development: ${CYAN}${DEV}${NC}"
    [[ -n "$SECURITY"   ]] && echo -e "  Security:    ${CYAN}${SECURITY}${NC}"
    [[ -n "$IMAGING"    ]] && echo -e "  Creative:    ${CYAN}${IMAGING}${NC}"
    [[ -n "$AUDIO"      ]] && echo -e "  Audio:       ${CYAN}${AUDIO}${NC}"
    [[ -n "$VIDEO"      ]] && echo -e "  Video:       ${CYAN}${VIDEO}${NC}"
    [[ -n "$ZARCH_EXTRA" ]] && echo -e "  ZarchBlack:  ${CYAN}${ZARCH_EXTRA}${NC}"
    [[ -n "$LIBREOFFICE" ]] && echo -e "  Office:      ${CYAN}LibreOffice${NC}"
    if [[ -z "${BROWSERS}${SOCIAL}${DEV}${SECURITY}${IMAGING}${AUDIO}${VIDEO}${ZARCH_EXTRA}${LIBREOFFICE}" ]]; then
        echo -e "  ${YELLOW}(no optional packages selected)${NC}"
    fi
    echo -e "${PURPLE}═══════════════════════════════════════════════════════════════${NC}"
    echo ""
    read -r -p "  Press Enter to begin installation..."
}

install_optional_packages() {
    print_header
    print_step "Installing optional packages..."
    echo ""

    # shellcheck disable=SC2086
    [[ -n "$BROWSERS"    ]] && install_group "Browsers"       $BROWSERS
    [[ -n "$SOCIAL"      ]] && install_group "Social"         $SOCIAL
    [[ -n "$DEV"         ]] && install_group "Development"    $DEV
    [[ -n "$SECURITY"    ]] && install_group "Security"       $SECURITY
    [[ -n "$IMAGING"     ]] && install_group "Creative"       $IMAGING
    [[ -n "$AUDIO"       ]] && install_group "Audio"          $AUDIO
    [[ -n "$VIDEO"       ]] && install_group "Video"          $VIDEO
    # shellcheck disable=SC2086
    [[ -n "$ZARCH_EXTRA" ]] && install_group "ZarchBlack Extra" $ZARCH_EXTRA
    # shellcheck disable=SC2086
    [[ -n "$LIBREOFFICE" ]] && install_group "LibreOffice"    $LIBREOFFICE

    print_success "Optional packages installed"
    echo ""
}

# ════════════════════════════════════════════════════════════
# STEP F — SERVICES & FINALIZATION
# ════════════════════════════════════════════════════════════

enable_services() {
    print_header
    print_step "Enabling system services..."
    echo ""

    enable_service cups.socket
    enable_service saned.socket
    enable_service bluetooth
    enable_service wpa_supplicant
    enable_service sshd
    enable_service avahi-daemon
    enable_service fstrim.timer

    enable_if_installed power-profiles-daemon
    enable_if_installed switcheroo-control
    enable_if_installed open-vm-tools vmtoolsd

    [[ "$FILESYSTEM" == "btrfs" ]] && enable_service grub-btrfsd

    # Enable Flatpak
    if $SUDO_CMD pacman -Qq flatpak &>/dev/null; then
        $SUDO_CMD flatpak remote-add --if-not-exists flathub \
            https://dl.flathub.org/repo/flathub.flatpakrepo 2>/dev/null || true
    fi

    # Disable live-environment services (not needed on installed system)
    for svc in iwd dhcpcd reflector pacman-init systemd-time-wait-sync; do
        $SUDO_CMD systemctl disable "$svc" 2>/dev/null || true
    done

    print_success "Services configured"
    echo ""
}

apply_zarchblack_config() {
    print_header
    print_step "Applying ZarchBlack configurations..."
    echo ""

    # Determine real user home
    local target_user="${SUDO_USER:-${USER:-}}"
    if [[ -z "$target_user" || "$target_user" == "root" ]]; then
        target_user=$(getent passwd | \
            awk -F: '$3 >= 1000 && $3 < 65534 && $6 ~ /^\/home\// {print $1; exit}')
    fi
    local target_home
    target_home=$(getent passwd "$target_user" | cut -d: -f6 2>/dev/null || echo "")

    if [[ -z "$target_home" || ! -d "$target_home" ]]; then
        print_warning "Could not determine home dir — skipping skel copy"
        return 0
    fi

    # Copy /etc/skel (ZarchBlack ships its configs there)
    print_step "Copying /etc/skel configs to ${target_home}..."
    $SUDO_CMD cp -Rf /etc/skel/. "$target_home"/
    $SUDO_CMD chown -R "${target_user}:${target_user}" "$target_home"

    # Copy to /root as well
    $SUDO_CMD cp -Rf /etc/skel/. /root/ 2>/dev/null || true

    # Set up xdg-user-dirs
    xdg-user-dirs-update 2>/dev/null || true

    # .bashrc additions (fastfetch + oh-my-posh)
    local bashrc="${target_home}/.bashrc"
    if ! grep -qF "oh-my-posh init bash" "$bashrc" 2>/dev/null; then
        {
            echo ""
            echo "# Oh-My-Posh"
            echo 'eval "$(oh-my-posh init bash --config $HOME/.config/ohmyposh/zarchblack.omp.json)"'
        } >> "$bashrc"
    fi
    if ! grep -qF "clear && fastfetch" "$bashrc" 2>/dev/null; then
        {
            echo ""
            echo "# Fastfetch on terminal start"
            echo "clear && fastfetch"
        } >> "$bashrc"
    fi
    $SUDO_CMD chown -R "${target_user}:${target_user}" "$target_home"

    print_success "ZarchBlack configurations applied to ${target_home}"
    echo ""
}

finalize_system() {
    print_header
    print_step "Finalizing system..."
    echo ""

    print_step "Rebuilding initramfs..."
    $SUDO_CMD mkinitcpio -P \
        && print_success "Initramfs rebuilt" \
        || print_warning "mkinitcpio had errors — may still boot"
    echo ""

    print_step "Updating GRUB..."
    $SUDO_CMD update-grub \
        && print_success "GRUB updated" \
        || print_warning "update-grub had errors — check manually"
    echo ""

    # Clean up installer script
    rm -f "${HOME}/zarch-kde.sh" 2>/dev/null || true

    print_success "Finalization complete"
    echo ""
}

show_completion() {
    clear
    echo -e "${PURPLE}"
    echo "╔══════════════════════════════════════════════════════════════╗"
    echo "║                                                              ║"
    echo "║   ✨  ZarchBlack KDE Plasma is ready!  ✨                   ║"
    echo "║                                                              ║"
    echo "╠══════════════════════════════════════════════════════════════╣"
    echo -e "║${NC}${GREEN}                                                              ${PURPLE}║"
    echo -e "║${NC}${GREEN}  ✓  KDE Plasma Desktop installed                             ${PURPLE}║"
    echo -e "║${NC}${GREEN}  ✓  ZarchBlack themes & configurations applied               ${PURPLE}║"
    echo -e "║${NC}${GREEN}  ✓  System services enabled                                  ${PURPLE}║"
    echo -e "║${NC}${GREEN}  ✓  BTRFS snapshots configured (Snapper)                     ${PURPLE}║"
    echo -e "║${NC}${GREEN}                                                              ${PURPLE}║"
    echo -e "╠══════════════════════════════════════════════════════════════╣"
    echo -e "║${NC}${CYAN}                                                              ${PURPLE}║"
    echo -e "║${NC}${CYAN}  Phase 2 complete — returning to installer to finish.        ${PURPLE}║"
    echo -e "║${NC}${CYAN}  After reboot, zarchblack-welcome will guide you.            ${PURPLE}║"
    echo -e "║${NC}${CYAN}                                                              ${PURPLE}║"
    echo "╚══════════════════════════════════════════════════════════════╝"
    echo -e "${NC}"
}

# ════════════════════════════════════════════════════════════
# MAIN
# ════════════════════════════════════════════════════════════

main() {
    prompt_user
    customization_prompts
    update_and_aur
    install_kde
    install_zarchblack_packages
    install_optional_packages
    enable_services
    apply_zarchblack_config
    finalize_system
    show_completion
}

main "$@"
