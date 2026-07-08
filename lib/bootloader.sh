#!/usr/bin/env bash
# ============================================================
# ZarchBlack Installer — lib/bootloader.sh
# GRUB installation for UEFI and BIOS, with LUKS2 support
# ============================================================

install_bootloader() {
    local efi_dir="/boot/efi"

    if [[ "${CONFIG[uefi]}" == "yes" ]]; then
        # Determine EFI mount point based on encryption config
        if [[ "${CONFIG[encrypt]}" == "yes" && "${CONFIG[encrypt_boot]}" == "no" ]]; then
            efi_dir="/boot"    # ESP is at /boot (root-only encryption)
        else
            efi_dir="/boot/efi"
        fi

        mkdir -p "$MOUNTPOINT${efi_dir}"
        if ! mountpoint -q "$MOUNTPOINT${efi_dir}"; then
            mount "${CONFIG[boot_part]}" "$MOUNTPOINT${efi_dir}"
        fi

        if [[ "${CONFIG[encrypt_boot]}" == "yes" && "${CONFIG[encrypt]}" == "yes" ]]; then
            # Encrypted boot: GRUB must unlock LUKS to read /boot
            _set_grub_cryptodisk "$MOUNTPOINT/etc/default/grub"
            arch-chroot "$MOUNTPOINT" grub-install \
                --target=x86_64-efi \
                --efi-directory="${efi_dir}" \
                --bootloader-id=ZarchBlack \
                --recheck \
                --modules="part_gpt part_msdos luks2 cryptodisk gcry_rijndael gcry_sha256"
        else
            arch-chroot "$MOUNTPOINT" grub-install \
                --target=x86_64-efi \
                --efi-directory="${efi_dir}" \
                --bootloader-id=ZarchBlack \
                --recheck
        fi
    else
        # BIOS install
        if [[ "${CONFIG[encrypt_boot]}" == "yes" && "${CONFIG[encrypt]}" == "yes" ]]; then
            _set_grub_cryptodisk "$MOUNTPOINT/etc/default/grub"
            arch-chroot "$MOUNTPOINT" grub-install \
                --target=i386-pc \
                --recheck \
                --modules="part_msdos luks2 cryptodisk gcry_rijndael gcry_sha256" \
                "${CONFIG[disk]}"
        else
            arch-chroot "$MOUNTPOINT" grub-install \
                --target=i386-pc \
                "${CONFIG[disk]}"
        fi
    fi

    # ── GRUB configuration ────────────────────────────────────
    local grub_cfg="$MOUNTPOINT/etc/default/grub"

    # Kernel parameters (quiet splash for ZarchBlack)
    sed -i \
        's/^GRUB_CMDLINE_LINUX_DEFAULT=.*/GRUB_CMDLINE_LINUX_DEFAULT="quiet splash loglevel=3 nvme_load=yes"/' \
        "$grub_cfg"

    # Default kernel: linux-zen (ZarchBlack preferred kernel)
    # grub-mkconfig will list all kernels; linux-zen is first in the list
    # because pacstrap installed it before linux.

    # Distributor name
    sed -i 's/^GRUB_DISTRIBUTOR=.*/GRUB_DISTRIBUTOR="ZarchBlack"/' "$grub_cfg"

    # Enable os-prober for dual-boot detection
    sed -i 's/^#*GRUB_DISABLE_OS_PROBER=.*/GRUB_DISABLE_OS_PROBER=false/' "$grub_cfg"

    # LUKS2 UUID for encrypted root (sd-encrypt hook)
    if [[ "${CONFIG[encrypt]}" == "yes" ]]; then
        local uuid=""
        uuid=$(blkid -s UUID -o value "${CONFIG[root_part]}")
        sed -i \
            "s|^GRUB_CMDLINE_LINUX=.*|GRUB_CMDLINE_LINUX=\"rd.luks.name=${uuid}=cryptroot root=/dev/mapper/cryptroot\"|" \
            "$grub_cfg"
    fi

    arch-chroot "$MOUNTPOINT" grub-mkconfig -o /boot/grub/grub.cfg
}

# ── Helper: configure GRUB encrypted boot ────────────────────
_set_grub_cryptodisk() {
    local grub_cfg="$1"
    local mods="part_gpt part_msdos luks2 cryptodisk gcry_rijndael gcry_sha256"

    if grep -q '^GRUB_ENABLE_CRYPTODISK=' "$grub_cfg"; then
        sed -i 's/^GRUB_ENABLE_CRYPTODISK=.*/GRUB_ENABLE_CRYPTODISK=y/' "$grub_cfg"
    else
        echo 'GRUB_ENABLE_CRYPTODISK=y' >> "$grub_cfg"
    fi

    if grep -q '^GRUB_PRELOAD_MODULES=' "$grub_cfg"; then
        sed -i "s/^GRUB_PRELOAD_MODULES=.*/GRUB_PRELOAD_MODULES=\"${mods}\"/" "$grub_cfg"
    else
        echo "GRUB_PRELOAD_MODULES=\"${mods}\"" >> "$grub_cfg"
    fi
}
