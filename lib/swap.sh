#!/usr/bin/env bash
# ============================================================
# ZarchBlack Installer — lib/swap.sh
# Configure swap: zram (recommended), swapfile, or none
# ============================================================

configure_swap_menu() {
    show_header
    show_section "🔄 Swap Configuration"
    echo ""
    show_info "Select swap type"
    echo ""

    local opts=(
        "zram    │ Compressed RAM swap — fast, recommended (zstd)"
        "file    │ Traditional 4GB swapfile on disk"
        "none    │ No swap"
    )

    local sel=""
    sel=$(printf '%s\n' "${opts[@]}" | gum choose --height 5 \
        --header "Swap type:") || true

    [[ -n "$sel" ]] && CONFIG[swap]=$(echo "$sel" | awk '{print $1}')
    show_success "Swap: ${CONFIG[swap]}"

    if [[ "${CONFIG[swap]}" == "zram" ]]; then
        echo ""
        show_info "Select zram compression algorithm"
        echo ""
        local algos=(
            "zstd  │ Best compression ratio (Recommended)"
            "lz4   │ Fastest compression"
            "lzo   │ Balanced"
        )
        local algo_sel=""
        algo_sel=$(printf '%s\n' "${algos[@]}" | gum choose --height 5 \
            --header "Algorithm:") || true
        [[ -n "$algo_sel" ]] && CONFIG[swap_algo]=$(echo "$algo_sel" | awk '{print $1}')
        show_success "Algorithm: ${CONFIG[swap_algo]}"
    fi
    sleep 0.4
}

setup_swap_system() {
    case "${CONFIG[swap]}" in
        zram)
            arch-chroot "$MOUNTPOINT" pacman -S --noconfirm zram-generator
            cat > "$MOUNTPOINT/etc/systemd/zram-generator.conf" <<EOF
[zram0]
zram-size = ram / 2
compression-algorithm = ${CONFIG[swap_algo]}
EOF
            ;;
        file)
            if [[ "${CONFIG[filesystem]}" == "btrfs" ]]; then
                arch-chroot "$MOUNTPOINT" truncate -s 0 /swapfile
                arch-chroot "$MOUNTPOINT" chattr +C /swapfile
                arch-chroot "$MOUNTPOINT" fallocate -l 4G /swapfile
            else
                arch-chroot "$MOUNTPOINT" dd if=/dev/zero of=/swapfile \
                    bs=1M count=4096 status=progress
            fi
            arch-chroot "$MOUNTPOINT" chmod 600 /swapfile
            arch-chroot "$MOUNTPOINT" mkswap /swapfile
            echo "/swapfile none swap defaults 0 0" >> "$MOUNTPOINT/etc/fstab"
            ;;
        none)
            ;;
    esac
}
