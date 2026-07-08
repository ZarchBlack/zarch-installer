#!/usr/bin/env bash
# ============================================================
# ZarchBlack Installer — lib/base.sh
# pacstrap, fstab, locale, timezone, hostname, network,
# initramfs (with LUKS hooks), and Snapper (BTRFS)
# ============================================================

install_base_system() {
    add_temp_repos

    # ── Critical packages (pacstrap aborts on failure) ───────
    local critical="base base-devel"

    # Kernels — linux-zen is ZarchBlack's default
    critical+=" linux-zen linux-zen-headers linux linux-headers"
    critical+=" linux-firmware mkinitcpio"

    # Microcode auto-detect
    if grep -q "GenuineIntel" /proc/cpuinfo 2>/dev/null; then
        critical+=" intel-ucode"
    elif grep -q "AuthenticAMD" /proc/cpuinfo 2>/dev/null; then
        critical+=" amd-ucode"
    fi

    # Bootloader & filesystems
    critical+=" grub efibootmgr os-prober update-grub grub-hooks"
    critical+=" btrfs-progs dosfstools e2fsprogs xfsprogs gptfdisk"

    # Core utilities
    critical+=" sudo nano vim git wget curl"

    # Networking
    critical+=" networkmanager iw iwd wpa_supplicant ppp dhcpcd openssh"
    critical+=" openvpn dnsmasq dhclient avahi nss-mdns net-tools"
    critical+=" modemmanager wireless-regdb wireless_tools"

    # Bluetooth
    critical+=" bluez bluez-libs bluez-utils bluez-tools"

    # Audio (PipeWire stack)
    critical+=" pipewire wireplumber pipewire-jack pipewire-audio"
    critical+=" lib32-pipewire alsa-utils alsa-plugins alsa-firmware"
    critical+=" pavucontrol-qt libdvdcss"

    # GStreamer
    critical+=" gstreamer gst-libav gst-plugins-bad gst-plugins-base"
    critical+=" gst-plugins-ugly gst-plugins-good gst-plugin-pipewire"

    # Printing & scanning
    critical+=" cups hplip print-manager"

    # Xorg / Wayland base
    critical+=" xorg-apps xorg-xinit xorg-server xorg-xwayland"
    critical+=" libinput xf86-input-libinput"

    # shellcheck disable=SC2086
    pacstrap -K "$MOUNTPOINT" $critical

    # ── Optional packages (non-fatal) ────────────────────────
    local optional=""
    optional+=" fwupd sof-firmware linux-firmware-intel"
    optional+=" orca iio-sensor-proxy game-devices-udev"
    optional+=" xf86-input-evdev xf86-input-synaptics"

    # shellcheck disable=SC2086
    pacstrap -K "$MOUNTPOINT" $optional 2>/dev/null || \
        show_warning "Some optional base packages failed — continuing"

    # BTRFS snapshot packages (defer snap-pac to first boot)
    if [[ "${CONFIG[filesystem]}" == "btrfs" ]]; then
        pacstrap -K "$MOUNTPOINT" snapper grub-btrfs inotify-tools 2>/dev/null || \
            show_warning "Some BTRFS snapshot packages failed — continuing"
    fi

    genfstab -U "$MOUNTPOINT" >> "$MOUNTPOINT/etc/fstab"
}

# ── System configuration (locale, hostname, NM, initramfs) ───
configure_system() {
    # Timezone
    arch-chroot "$MOUNTPOINT" ln -sf \
        "/usr/share/zoneinfo/${CONFIG[timezone]}" /etc/localtime
    arch-chroot "$MOUNTPOINT" hwclock --systohc

    # Locale
    echo "${CONFIG[locale]} UTF-8" >> "$MOUNTPOINT/etc/locale.gen"
    echo "en_US.UTF-8 UTF-8"       >> "$MOUNTPOINT/etc/locale.gen"
    arch-chroot "$MOUNTPOINT" locale-gen
    echo "LANG=${CONFIG[locale]}" > "$MOUNTPOINT/etc/locale.conf"

    # Console keymap
    echo "KEYMAP=${CONFIG[keyboard]}" > "$MOUNTPOINT/etc/vconsole.conf"

    # X11 keyboard (map console → X11 name)
    local xkb_layout="${CONFIG[keyboard]}" xkb_variant=""
    case "${CONFIG[keyboard]}" in
        pt-latin9) xkb_layout="pt" ;;
        br-abnt2)  xkb_layout="br" ;;
        jp106)     xkb_layout="jp" ;;
        dvorak)    xkb_layout="us"; xkb_variant="dvorak" ;;
        colemak)   xkb_layout="us"; xkb_variant="colemak" ;;
    esac

    mkdir -p "$MOUNTPOINT/etc/X11/xorg.conf.d"
    {
        echo 'Section "InputClass"'
        echo '    Identifier "system-keyboard"'
        echo '    MatchIsKeyboard "on"'
        echo "    Option \"XkbLayout\" \"${xkb_layout}\""
        [[ -n "$xkb_variant" ]] && \
            echo "    Option \"XkbVariant\" \"${xkb_variant}\""
        echo 'EndSection'
    } > "$MOUNTPOINT/etc/X11/xorg.conf.d/00-keyboard.conf"

    # Wayland XKB env vars
    {
        echo "XKB_DEFAULT_LAYOUT=${xkb_layout}"
        [[ -n "$xkb_variant" ]] && echo "XKB_DEFAULT_VARIANT=${xkb_variant}"
    } >> "$MOUNTPOINT/etc/environment"

    # Hostname & hosts
    echo "${CONFIG[hostname]}" > "$MOUNTPOINT/etc/hostname"
    cat > "$MOUNTPOINT/etc/hosts" <<EOF
127.0.0.1   localhost
::1         localhost
127.0.1.1   ${CONFIG[hostname]}.localdomain ${CONFIG[hostname]}
EOF

    # NetworkManager
    arch-chroot "$MOUNTPOINT" systemctl enable NetworkManager

    mkdir -p "$MOUNTPOINT/etc/NetworkManager/conf.d"
    cat > "$MOUNTPOINT/etc/NetworkManager/conf.d/wifi-backend.conf" <<'EOF'
[device]
wifi.backend=wpa_supplicant
EOF

    # mkinitcpio — add LUKS hooks if encryption is enabled
    if [[ "${CONFIG[encrypt]}" == "yes" ]]; then
        sed -i \
            's/^HOOKS=.*/HOOKS=(base systemd autodetect microcode modconf kms keyboard sd-vconsole block sd-encrypt filesystems fsck)/' \
            "$MOUNTPOINT/etc/mkinitcpio.conf"
        arch-chroot "$MOUNTPOINT" mkinitcpio -P
    fi
}

# ── BTRFS: Snapper setup ─────────────────────────────────────
setup_snapper() {
    [[ "${CONFIG[filesystem]}" != "btrfs" ]] && return 0

    mkdir -p "$MOUNTPOINT/etc/snapper/configs"
    cat > "$MOUNTPOINT/etc/snapper/configs/root" <<'SNAPCFG'
SUBVOLUME="/"
FSTYPE="btrfs"
QGROUP=""
SPACE_LIMIT="0.5"
FREE_LIMIT="0.2"
ALLOW_USERS=""
ALLOW_GROUPS=""
SYNC_ACL="no"
BACKGROUND_COMPARISON="yes"
NUMBER_CLEANUP="yes"
NUMBER_MIN_AGE="1800"
NUMBER_LIMIT="50"
NUMBER_LIMIT_IMPORTANT="10"
TIMELINE_CREATE="yes"
TIMELINE_CLEANUP="yes"
TIMELINE_MIN_AGE="1800"
TIMELINE_LIMIT_HOURLY="5"
TIMELINE_LIMIT_DAILY="7"
TIMELINE_LIMIT_WEEKLY="0"
TIMELINE_LIMIT_MONTHLY="0"
TIMELINE_LIMIT_QUARTERLY="0"
TIMELINE_LIMIT_YEARLY="0"
EMPTY_PRE_POST_CLEANUP="yes"
EMPTY_PRE_POST_MIN_AGE="1800"
SNAPCFG

    mkdir -p "$MOUNTPOINT/etc/conf.d"
    if [[ -f "$MOUNTPOINT/etc/conf.d/snapper" ]]; then
        sed -i 's/^SNAPPER_CONFIGS=.*/SNAPPER_CONFIGS="root"/' \
            "$MOUNTPOINT/etc/conf.d/snapper"
    else
        echo 'SNAPPER_CONFIGS="root"' > "$MOUNTPOINT/etc/conf.d/snapper"
    fi

    btrfs subvolume create "$MOUNTPOINT/.snapshots" 2>/dev/null || \
        { show_warning "Could not create .snapshots subvolume"; return 0; }
    chmod 750 "$MOUNTPOINT/.snapshots"

    # fstab entry for /.snapshots
    local root_uuid=""
    if [[ "${CONFIG[encrypt]}" == "yes" ]]; then
        root_uuid=$(blkid -s UUID -o value /dev/mapper/cryptroot 2>/dev/null)
    else
        root_uuid=$(blkid -s UUID -o value "${CONFIG[root_part]}" 2>/dev/null)
    fi
    [[ -n "$root_uuid" ]] && \
        echo "UUID=${root_uuid}  /.snapshots  btrfs  noatime,compress=zstd,subvol=@/.snapshots  0  0" \
            >> "$MOUNTPOINT/etc/fstab"

    # Defer snapper timers to first login via oneshot systemd service
    mkdir -p "$MOUNTPOINT/usr/local/bin"
    cat > "$MOUNTPOINT/usr/local/bin/zarch-snapper-init" <<'SNAPINIT'
#!/bin/bash
pacman -S --needed --noconfirm snap-pac
systemctl enable --now snapper-timeline.timer
systemctl enable --now snapper-cleanup.timer
systemctl enable --now grub-btrfsd
touch /var/lib/zarch-snapper-initialized
systemctl disable zarch-snapper-init.service
SNAPINIT
    chmod +x "$MOUNTPOINT/usr/local/bin/zarch-snapper-init"

    cat > "$MOUNTPOINT/etc/systemd/system/zarch-snapper-init.service" <<'SVCEOF'
[Unit]
Description=Initialize Snapper timers on first boot (ZarchBlack)
ConditionPathExists=!/var/lib/zarch-snapper-initialized
After=sysinit.target local-fs.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/bin/zarch-snapper-init

[Install]
WantedBy=multi-user.target
SVCEOF

    arch-chroot "$MOUNTPOINT" systemctl enable zarch-snapper-init.service \
        2>/dev/null || true
    show_success "Snapper configured — timers activate on first boot"
}
