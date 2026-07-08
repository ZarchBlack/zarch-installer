#!/usr/bin/env bash
# ============================================================
# ZarchBlack Installer — lib/graphics.sh
# GPU driver installation: Intel, AMD, NVIDIA (Turing/Legacy),
# Hybrid configurations, and VM guest tools
# ============================================================

select_graphics_driver() {
    show_header
    show_section "🎮 Graphics Driver"
    echo ""

    local is_vm="no"
    if systemd-detect-virt -q 2>/dev/null; then
        is_vm="yes"
        gum style --foreground 82 --margin "0 2" "🔍 Virtual Machine detected."
        echo ""
    fi

    show_info "Select the graphics driver for your hardware"
    echo ""

    local drivers=()
    [[ "$is_vm" == "yes" ]] && drivers+=("vm                   │ Virtual Machine (auto-detect VMware/QEMU/VBox)")
    drivers+=(
        "intel                │ Intel Graphics (iGPU)"
        "amd                  │ AMD Graphics (RDNA/GCN)"
        "nvidia-turing        │ NVIDIA Turing+ (RTX 20/30/40, GTX 1650+)"
        "nvidia-legacy        │ NVIDIA Legacy (GTX 900/1000 series)"
        "intel-amd            │ Intel + AMD (Hybrid)"
        "intel-nvidia-turing  │ Intel + NVIDIA Turing+ (Optimus laptop)"
        "intel-nvidia-legacy  │ Intel + NVIDIA Legacy (Optimus laptop)"
        "amd-nvidia-turing    │ AMD + NVIDIA Turing+ (Hybrid desktop)"
        "amd-nvidia-legacy    │ AMD + NVIDIA Legacy (Hybrid desktop)"
    )
    [[ "$is_vm" != "yes" ]] && drivers+=("vm                   │ Virtual Machine")

    local sel=""
    sel=$(printf '%s\n' "${drivers[@]}" | gum choose --height 12 \
        --header "Graphics driver:") || true

    [[ -n "$sel" ]] && CONFIG[gfx_driver]=$(echo "$sel" | awk '{print $1}')
    show_success "Graphics: ${CONFIG[gfx_driver]}"
    sleep 0.4
}

install_graphics() {
    local pkgs=""
    local needs_nvidia_cfg="no"
    local base_mesa="mesa mesa-utils lib32-mesa autorandr xf86-video-fbdev xf86-video-qxl"

    case "${CONFIG[gfx_driver]}" in
        intel)
            pkgs="intel-drv $base_mesa"
            ;;
        amd)
            pkgs="amd-drv $base_mesa"
            ;;
        nvidia-turing)
            pkgs="nvidia-open-dkms nvidia-utils nvidia-settings opencl-nvidia"
            pkgs+=" libvdpau libvdpau-va-gl vulkan-icd-loader linux-firmware-nvidia"
            pkgs+=" lib32-nvidia-utils lib32-opencl-nvidia lib32-vulkan-icd-loader"
            pkgs+=" $base_mesa"
            needs_nvidia_cfg="yes"
            ;;
        nvidia-legacy)
            pkgs="nvidia-580xx-dkms nvidia-580xx-utils opencl-nvidia-580xx"
            pkgs+=" lib32-nvidia-580xx-utils lib32-opencl-nvidia-580xx"
            pkgs+=" $base_mesa"
            needs_nvidia_cfg="yes"
            ;;
        intel-amd)
            pkgs="intel-drv amd-drv $base_mesa"
            ;;
        intel-nvidia-turing)
            pkgs="intel-drv nvidia-open-dkms nvidia-utils nvidia-settings opencl-nvidia"
            pkgs+=" libvdpau libvdpau-va-gl vulkan-icd-loader linux-firmware-nvidia"
            pkgs+=" lib32-nvidia-utils lib32-opencl-nvidia lib32-vulkan-icd-loader"
            pkgs+=" $base_mesa"
            needs_nvidia_cfg="yes"
            ;;
        intel-nvidia-legacy)
            pkgs="intel-drv nvidia-580xx-dkms nvidia-580xx-utils opencl-nvidia-580xx"
            pkgs+=" lib32-nvidia-580xx-utils lib32-opencl-nvidia-580xx"
            pkgs+=" $base_mesa"
            needs_nvidia_cfg="yes"
            ;;
        amd-nvidia-turing)
            pkgs="amd-drv nvidia-open-dkms nvidia-utils nvidia-settings opencl-nvidia"
            pkgs+=" libvdpau libvdpau-va-gl vulkan-icd-loader linux-firmware-nvidia"
            pkgs+=" lib32-nvidia-utils lib32-opencl-nvidia lib32-vulkan-icd-loader"
            pkgs+=" $base_mesa"
            needs_nvidia_cfg="yes"
            ;;
        amd-nvidia-legacy)
            pkgs="amd-drv nvidia-580xx-dkms nvidia-580xx-utils opencl-nvidia-580xx"
            pkgs+=" lib32-nvidia-580xx-utils lib32-opencl-nvidia-580xx"
            pkgs+=" $base_mesa"
            needs_nvidia_cfg="yes"
            ;;
        vm)
            pkgs="$base_mesa xorg-server xorg-xinit"
            local vm_type=""
            vm_type=$(systemd-detect-virt 2>/dev/null || echo "unknown")
            case "$vm_type" in
                qemu|kvm)   pkgs+=" spice-vdagent qemu-guest-agent" ;;
                vmware)     pkgs+=" open-vm-tools" ;;
                oracle)     pkgs+=" virtualbox-guest-utils" ;;
                *)          pkgs+=" spice-vdagent qemu-guest-agent open-vm-tools" ;;
            esac
            ;;
    esac

    if [[ -n "$pkgs" ]]; then
        # shellcheck disable=SC2086
        arch-chroot "$MOUNTPOINT" pacman -S --noconfirm --needed $pkgs \
            || show_warning "Some GPU packages failed — system may still boot"
    fi

    if [[ "$needs_nvidia_cfg" == "yes" ]]; then
        # Add NVIDIA modules to mkinitcpio
        sed -i \
            's/^MODULES=(\(.*\))/MODULES=(\1 nvidia nvidia_modeset nvidia_uvm nvidia_drm)/' \
            "$MOUNTPOINT/etc/mkinitcpio.conf"
        sed -i 's/MODULES=( /MODULES=(/' "$MOUNTPOINT/etc/mkinitcpio.conf"
        arch-chroot "$MOUNTPOINT" mkinitcpio -P

        # GRUB kernel parameters for NVIDIA DRM
        sed -i \
            's/^GRUB_CMDLINE_LINUX_DEFAULT="\(.*\)"/GRUB_CMDLINE_LINUX_DEFAULT="\1 nvidia_drm.modeset=1 nvidia_drm.fbdev=1"/' \
            "$MOUNTPOINT/etc/default/grub"
        arch-chroot "$MOUNTPOINT" grub-mkconfig -o /boot/grub/grub.cfg
    fi
}
