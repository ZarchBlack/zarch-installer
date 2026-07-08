#!/usr/bin/env bash
# ============================================================
# ZarchBlack Installer — lib/disk.sh
# Disk selection, partitioning (auto/manual), LUKS2,
# filesystem formatting, and mounting
# ============================================================

# ── Partitioning mode ────────────────────────────────────────
select_partitioning_mode() {
    show_header
    show_section "💾 Disk Configuration"
    echo ""

    local options=(
        "Auto    │ Wipe entire disk and partition automatically (Recommended)"
        "Manual  │ Choose existing partitions (dual-boot, custom layout)"
    )

    local sel=""
    sel=$(printf '%s\n' "${options[@]}" | gum choose --height 5 \
        --header "Select partitioning mode:") || true

    if [[ "$sel" == "Manual"* ]]; then
        CONFIG[partition_mode]="manual"
        _manual_partitioning
    else
        CONFIG[partition_mode]="auto"
        _select_disk
    fi
}

# ── Auto: disk selection ──────────────────────────────────────
_select_disk() {
    show_header
    show_section "💾 Auto Partitioning — Select Disk"
    echo ""
    gum style --foreground 196 --bold --margin "0 2" \
        "⚠️  WARNING: The selected disk will be COMPLETELY ERASED!"
    echo ""

    local disks=()
    while IFS= read -r line; do
        [[ -n "$line" ]] && disks+=("$line")
    done < <(lsblk -dpno NAME,SIZE,MODEL 2>/dev/null \
        | { grep -E '^/dev/(sd|nvme|vd|mmcblk)' || true; } \
        | sed 's/  */ /g')

    if [[ ${#disks[@]} -eq 0 ]]; then
        show_error "No suitable disks found!"
        exit 1
    fi

    local disk_sel=""
    disk_sel=$(printf '%s\n' "${disks[@]}" | gum choose --height 10 \
        --header "Select target disk:") || true

    [[ -z "$disk_sel" ]] && { show_error "No disk selected."; return; }
    CONFIG[disk]=$(echo "$disk_sel" | awk '{print $1}')
    show_success "Disk: ${CONFIG[disk]}"

    echo ""
    gum style --foreground 245 --margin "0 2" \
        "$(lsblk "${CONFIG[disk]}" 2>/dev/null)"
    echo ""

    _select_filesystem
    _configure_encryption
    sleep 0.4
}

# ── Manual: partition selection ───────────────────────────────
_manual_partitioning() {
    show_header
    show_section "💾 Manual Partitioning"
    echo ""
    gum style --foreground 226 --bold --margin "0 2" \
        "ℹ️  Only the partitions you assign will be formatted."
    echo ""
    gum style --foreground 245 --margin "0 2" \
        "$(lsblk -o NAME,SIZE,FSTYPE,LABEL,TYPE,MOUNTPOINT 2>/dev/null)"
    echo ""

    if confirm_action "Launch cfdisk to create/modify partitions first?"; then
        local disks=()
        while IFS= read -r line; do
            [[ -n "$line" ]] && disks+=("$line")
        done < <(lsblk -dpno NAME,SIZE,MODEL 2>/dev/null \
            | { grep -E '^/dev/(sd|nvme|vd|mmcblk)' || true; } | sed 's/  */ /g')

        if [[ ${#disks[@]} -gt 0 ]]; then
            local d_sel=""
            d_sel=$(printf '%s\n' "${disks[@]}" | gum choose --height 10 \
                --header "Select disk for cfdisk:") || true
            if [[ -n "$d_sel" ]]; then
                cfdisk "$(echo "$d_sel" | awk '{print $1}')" || true
                partprobe "$(echo "$d_sel" | awk '{print $1}')" || true
                udevadm settle
            fi
        fi

        show_header; show_section "💾 Manual Partitioning"
        echo ""
        gum style --foreground 245 --margin "0 2" \
            "$(lsblk -o NAME,SIZE,FSTYPE,LABEL,TYPE,MOUNTPOINT 2>/dev/null)"
        echo ""
    fi

    local parts=()
    while IFS= read -r line; do
        [[ -n "$line" ]] && parts+=("$line")
    done < <(lsblk -lpno NAME,SIZE,FSTYPE,LABEL 2>/dev/null \
        | { grep -E '^/dev/(sd|nvme|vd|mmcblk)[^ ]*[0-9]' || true; } \
        | sed 's/  */ /g')

    [[ ${#parts[@]} -eq 0 ]] && { show_error "No partitions found."; pause; return; }

    # Boot / EFI
    echo ""
    if [[ "${CONFIG[uefi]}" == "yes" ]]; then
        show_info "Select EFI System Partition (ESP)"
    else
        show_info "Select boot partition (or skip)"
    fi
    echo ""

    local boot_opts=("-- Skip (no separate boot partition) --")
    for p in "${parts[@]}"; do boot_opts+=("$p"); done

    local boot_sel=""
    boot_sel=$(printf '%s\n' "${boot_opts[@]}" | gum choose --height 14 \
        --header "Boot / EFI partition:") || true

    if [[ "$boot_sel" == "-- Skip"* ]]; then
        CONFIG[boot_part]=""
        CONFIG[reuse_efi]="no"
    else
        CONFIG[boot_part]=$(echo "$boot_sel" | awk '{print $1}')
        show_success "Boot partition: ${CONFIG[boot_part]}"
        if [[ "${CONFIG[uefi]}" == "yes" ]]; then
            echo ""
            local efi_act=""
            efi_act=$(printf '%s\n' \
                "Format  │ Wipe and format as FAT32 (single OS / new ESP)" \
                "Reuse   │ Mount without formatting  (dual-boot with Windows)" \
                | gum choose --height 4 --header "EFI partition action:") || true
            [[ "$efi_act" == "Reuse"* ]] && CONFIG[reuse_efi]="yes" || CONFIG[reuse_efi]="no"
        fi
    fi

    # Root
    echo ""
    show_info "Select root partition"
    echo ""
    local root_sel=""
    root_sel=$(printf '%s\n' "${parts[@]}" | gum choose --height 14 \
        --header "Root ( / ) partition:") || true
    [[ -z "$root_sel" ]] && { show_error "No root partition selected."; pause; return; }

    CONFIG[root_part]=$(echo "$root_sel" | awk '{print $1}')
    show_success "Root partition: ${CONFIG[root_part]}"

    local parent
    parent=$(lsblk -no PKNAME "${CONFIG[root_part]}" 2>/dev/null | head -1)
    CONFIG[disk]="${parent:+/dev/$parent}"
    CONFIG[disk]="${CONFIG[disk]:-${CONFIG[root_part]}}"

    _select_filesystem
    _configure_encryption_manual
    sleep 0.4
}

# ── Filesystem selection ──────────────────────────────────────
_select_filesystem() {
    echo ""
    show_info "Select filesystem type"
    echo ""

    local opts=(
        "btrfs    │ Modern CoW, snapshots, compression (Recommended)"
        "ext4     │ Traditional reliable filesystem"
        "xfs      │ High-performance filesystem"
    )

    local fs_sel=""
    fs_sel=$(printf '%s\n' "${opts[@]}" | gum choose --height 5 \
        --header "Filesystem:") || true
    [[ -n "$fs_sel" ]] && CONFIG[filesystem]=$(echo "$fs_sel" | awk '{print $1}')
    show_success "Filesystem: ${CONFIG[filesystem]}"
}

# ── Encryption (auto mode) ────────────────────────────────────
_configure_encryption() {
    echo ""
    show_info "Disk Encryption (LUKS2)"
    echo ""

    if confirm_action "Enable full disk encryption?"; then
        CONFIG[encrypt]="yes"
        echo ""
        local p1="" p2=""
        p1=$(gum input --password --placeholder "Encryption password" --width 50) || true
        p2=$(gum input --password --placeholder "Confirm password"    --width 50) || true

        if [[ "$p1" == "$p2" && -n "$p1" ]]; then
            CONFIG[encrypt_password]="$p1"
            show_success "Disk encryption enabled"
            echo ""

            local enc_sel=""
            enc_sel=$(printf '%s\n' \
                "root      │ Encrypt root only  (Recommended, faster boot)" \
                "root+boot │ Encrypt root & boot (More secure, GRUB password prompt)" \
                | gum choose --height 4 --header "Encryption scope:") || true

            if [[ "$enc_sel" == "root+boot"* ]]; then
                CONFIG[encrypt_boot]="yes"
                show_success "Encrypting root + boot"
            else
                CONFIG[encrypt_boot]="no"
                show_success "Encrypting root only"
            fi
        else
            show_error "Passwords don't match. Encryption disabled."
            CONFIG[encrypt]="no"; CONFIG[encrypt_password]=""
        fi
    else
        CONFIG[encrypt]="no"; CONFIG[encrypt_boot]="no"; CONFIG[encrypt_password]=""
        show_info "Encryption disabled"
    fi
}

# ── Encryption (manual mode — root-only) ─────────────────────
_configure_encryption_manual() {
    echo ""
    show_info "Root Partition Encryption (LUKS2)"
    echo ""
    if confirm_action "Enable encryption on the root partition?"; then
        CONFIG[encrypt]="yes"; CONFIG[encrypt_boot]="no"
        echo ""
        local p1="" p2=""
        p1=$(gum input --password --placeholder "Encryption password" --width 50) || true
        p2=$(gum input --password --placeholder "Confirm password"    --width 50) || true
        if [[ "$p1" == "$p2" && -n "$p1" ]]; then
            CONFIG[encrypt_password]="$p1"
            show_success "Root encryption enabled"
        else
            show_error "Passwords don't match. Encryption disabled."
            CONFIG[encrypt]="no"; CONFIG[encrypt_password]=""
        fi
    else
        CONFIG[encrypt]="no"; CONFIG[encrypt_boot]="no"; CONFIG[encrypt_password]=""
        show_info "Encryption disabled"
    fi
}

# ── partition_disk ────────────────────────────────────────────
partition_disk() {
    [[ "${CONFIG[partition_mode]}" == "manual" ]] && return 0

    local disk="${CONFIG[disk]}"
    [[ -n "$disk" ]] || { echo "ERROR: CONFIG[disk] empty"; exit 1; }

    wipefs -af "$disk" &>/dev/null || true
    sgdisk -Z "$disk" &>/dev/null  || true

    if [[ "${CONFIG[uefi]}" == "yes" ]]; then
        parted -s "$disk" mklabel gpt
        parted -s "$disk" mkpart ESP fat32 1MiB 1025MiB
        parted -s "$disk" set 1 esp on
        parted -s "$disk" mkpart primary 1025MiB 100%
    elif [[ "${CONFIG[encrypt]}" == "yes" && "${CONFIG[encrypt_boot]}" == "yes" ]]; then
        parted -s "$disk" mklabel msdos
        parted -s "$disk" mkpart primary 1MiB 100%
    else
        parted -s "$disk" mklabel msdos
        parted -s "$disk" mkpart primary ext4 1MiB 1025MiB
        parted -s "$disk" set 1 boot on
        parted -s "$disk" mkpart primary 1025MiB 100%
    fi

    partprobe "$disk" || true
    udevadm settle
    sleep 1

    local p
    if [[ "$disk" == *"nvme"* || "$disk" == *"mmcblk"* ]]; then
        p="${disk}p"
    else
        p="${disk}"
    fi

    if [[ "${CONFIG[encrypt]}" == "yes" && "${CONFIG[encrypt_boot]}" == "yes" \
          && "${CONFIG[uefi]}" != "yes" ]]; then
        CONFIG[boot_part]=""
        CONFIG[root_part]="${p}1"
    else
        CONFIG[boot_part]="${p}1"
        CONFIG[root_part]="${p}2"
    fi

    # Wait for partitions to appear (udev delay)
    for i in {1..10}; do
        local ready=true
        [[ -n "${CONFIG[boot_part]}" && ! -b "${CONFIG[boot_part]}" ]] && ready=false
        [[ ! -b "${CONFIG[root_part]}" ]] && ready=false
        $ready && break
        sleep 1
    done

    [[ -n "${CONFIG[boot_part]}" && ! -b "${CONFIG[boot_part]}" ]] && {
        echo "ERROR: Boot partition ${CONFIG[boot_part]} not ready"; lsblk "$disk"; exit 1; }
    [[ ! -b "${CONFIG[root_part]}" ]] && {
        echo "ERROR: Root partition ${CONFIG[root_part]} not ready"; lsblk "$disk"; exit 1; }

    return 0
}

# ── setup_encryption ─────────────────────────────────────────
setup_encryption() {
    [[ "${CONFIG[encrypt]}" != "yes" ]] && return 0
    [[ -n "${CONFIG[encrypt_password]}" ]] || { echo "ERROR: No encryption password"; exit 1; }
    [[ -b "${CONFIG[root_part]}" ]] || { echo "ERROR: root_part not a block device"; exit 1; }

    echo -n "${CONFIG[encrypt_password]}" | \
        cryptsetup luksFormat --type luks2 "${CONFIG[root_part]}" - 2>/dev/null
    echo -n "${CONFIG[encrypt_password]}" | \
        cryptsetup open "${CONFIG[root_part]}" cryptroot -

    CONFIG[root_device]="/dev/mapper/cryptroot"
    [[ -b "${CONFIG[root_device]}" ]] || { echo "ERROR: cryptroot mapper not created"; exit 1; }
}

# ── format_partitions ─────────────────────────────────────────
format_partitions() {
    local root_dev="${CONFIG[root_part]}"
    [[ "${CONFIG[encrypt]}" == "yes" ]] && root_dev="${CONFIG[root_device]}"
    [[ -b "$root_dev" ]] || { echo "ERROR: Root device $root_dev not found"; exit 1; }

    # Boot / EFI
    if [[ -n "${CONFIG[boot_part]}" ]]; then
        [[ -b "${CONFIG[boot_part]}" ]] || { echo "ERROR: boot_part not found"; exit 1; }
        if [[ "${CONFIG[reuse_efi]}" == "yes" ]]; then
            echo "  Reusing existing EFI partition — skipping format"
        elif [[ "${CONFIG[uefi]}" == "yes" ]]; then
            wipefs -af "${CONFIG[boot_part]}" &>/dev/null
            mkfs.fat -F32 "${CONFIG[boot_part]}"
        else
            wipefs -af "${CONFIG[boot_part]}" &>/dev/null
            mkfs.ext4 -F "${CONFIG[boot_part]}"
        fi
    fi

    # Root
    wipefs -af "$root_dev" &>/dev/null
    case "${CONFIG[filesystem]}" in
        btrfs) mkfs.btrfs -f  "$root_dev" ;;
        ext4)  mkfs.ext4  -F  "$root_dev" ;;
        xfs)   mkfs.xfs   -f  "$root_dev" ;;
        *) echo "ERROR: Unknown filesystem '${CONFIG[filesystem]}'"; exit 1 ;;
    esac
}

# ── mount_filesystems ────────────────────────────────────────
mount_filesystems() {
    local root_dev="${CONFIG[root_part]}"
    [[ "${CONFIG[encrypt]}" == "yes" ]] && root_dev="${CONFIG[root_device]}"
    [[ -b "$root_dev" ]] || { echo "ERROR: Root device not found"; exit 1; }

    if [[ "${CONFIG[filesystem]}" == "btrfs" ]]; then
        mount "$root_dev" "$MOUNTPOINT"
        btrfs subvolume create "$MOUNTPOINT/@"
        btrfs subvolume create "$MOUNTPOINT/@home"
        btrfs subvolume create "$MOUNTPOINT/@var"
        btrfs subvolume create "$MOUNTPOINT/@tmp"
        umount "$MOUNTPOINT"

        local btrfs_opts="noatime,compress=zstd,space_cache=v2"
        mount -o "${btrfs_opts},subvol=@"     "$root_dev" "$MOUNTPOINT"
        mkdir -p "$MOUNTPOINT"/{home,var,tmp,boot}
        mount -o "${btrfs_opts},subvol=@home" "$root_dev" "$MOUNTPOINT/home"
        mount -o "${btrfs_opts},subvol=@var"  "$root_dev" "$MOUNTPOINT/var"
        mount -o "${btrfs_opts},subvol=@tmp"  "$root_dev" "$MOUNTPOINT/tmp"
    else
        mount "$root_dev" "$MOUNTPOINT"
        mkdir -p "$MOUNTPOINT/boot"
    fi

    # Boot / EFI mount
    if [[ "${CONFIG[uefi]}" == "yes" ]]; then
        if [[ "${CONFIG[encrypt]}" == "yes" && "${CONFIG[encrypt_boot]}" == "no" ]]; then
            mkdir -p "$MOUNTPOINT/boot"
            mount "${CONFIG[boot_part]}" "$MOUNTPOINT/boot"
        else
            mkdir -p "$MOUNTPOINT/boot/efi"
            mount "${CONFIG[boot_part]}" "$MOUNTPOINT/boot/efi"
        fi
    elif [[ -n "${CONFIG[boot_part]}" ]]; then
        mount "${CONFIG[boot_part]}" "$MOUNTPOINT/boot"
    fi
}
