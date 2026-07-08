# ZarchBlack Installer

> A professional, modular Arch Linux installer that delivers a full **ZarchBlack KDE Plasma** desktop experience.

---

## Quick Install

Boot into any Arch Linux live ISO, then run:

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/ZarchBlack/zarch-installer/main/install.sh)
```

Or, if you are using the official ZarchBlack ISO, the installer is already available.

---

## What You Get

After installation you will have:

- **linux-zen** kernel (ZarchBlack default) + linux fallback
- **KDE Plasma** desktop (ZarchBlack curated edition)
- **ZarchBlack themes**, wallpapers, icons, SDDM login screen
- **zarchblack-welcome** first-run application
- **Chaotic-AUR** + **[zarchblack-repo]** configured
- **BTRFS** with Snapper snapshots (optional)
- **LUKS2** full disk encryption (optional)
- **GRUB** bootloader (UEFI + BIOS)
- Your chosen optional software (browsers, creative tools, etc.)

---

## Project Structure

```
zarch-installer/
├── install.sh            ← Entry point (curl | bash)
├── zarch-install.sh      ← Phase 1: base system (disk → pacstrap → GRUB → user)
├── zarch-kde.sh          ← Phase 2: KDE Plasma + ZarchBlack (runs in arch-chroot)
├── lib/
│   ├── config.sh         ← Shared CONFIG associative array
│   ├── ui.sh             ← gum TUI helpers with ZarchBlack branding
│   ├── checks.sh         ← Preflight checks (root, UEFI, internet, deps)
│   ├── disk.sh           ← Partitioning (auto/manual), LUKS2, format, mount
│   ├── repos.sh          ← Add zarchblack-repo + chaotic-aur + multilib
│   ├── base.sh           ← pacstrap, locale, hostname, fstab, Snapper
│   ├── bootloader.sh     ← GRUB (UEFI/BIOS + encrypted boot)
│   ├── graphics.sh       ← GPU drivers (Intel/AMD/NVIDIA/Hybrid/VM)
│   ├── user.sh           ← User creation + sudo
│   └── swap.sh           ← zram / swapfile / none
└── packages/
    ├── base.list         ← pacstrap package reference
    ├── zarchblack.list   ← ZarchBlack-specific packages
    └── kde-core.list     ← KDE Plasma reference
```

---

## Installation Flow

```
Phase 1 (zarch-install.sh)
│
├── Interactive Menu (gum TUI)
│   ├── Locale & Keyboard
│   ├── Timezone
│   ├── Hostname
│   ├── Disk: Auto (wipe) | Manual (dual-boot)
│   │   ├── Filesystem: btrfs | ext4 | xfs
│   │   └── Encryption: LUKS2 (optional)
│   ├── Swap: zram (recommended) | file | none
│   ├── Graphics Driver: Intel/AMD/NVIDIA/Hybrid/VM
│   ├── User account & passwords
│   ├── Parallel downloads
│   └── AUR helper: paru | yay
│
├── Installation Pipeline
│   partition_disk → setup_luks → format → mount
│   pacstrap (linux-zen + base system)
│   add_repos (zarchblack-repo + chaotic-aur)
│   configure_system (locale, hostname, NM)
│   install_bootloader (GRUB)
│   setup_snapper (BTRFS only)
│   install_graphics (GPU drivers)
│   create_user
│   setup_swap
│
└── Phase 2 (zarch-kde.sh via arch-chroot)
    │
    ├── system update
    ├── AUR helper (paru/yay)
    ├── KDE Plasma Core
    ├── KDE Applications
    ├── ZarchBlack packages (themes, welcome, SDDM, plymouth...)
    ├── Optional software selection (41 options)
    │   Browsers, Social, Dev tools, Security, Creative,
    │   Audio, Video, Cybersecurity toolkit, LibreOffice
    ├── Enable services (SDDM, bluetooth, cups...)
    ├── Apply /etc/skel configs
    └── Finalize (mkinitcpio, update-grub)
```

---

## Features

| Feature | Details |
|---|---|
| TUI | `gum` — beautiful terminal UI |
| Partitioning | Auto (wipe disk) or Manual (dual-boot) |
| Filesystems | BTRFS (recommended), EXT4, XFS |
| Encryption | LUKS2 (root only or root+boot) |
| Bootloader | GRUB (UEFI + BIOS) |
| Kernel | linux-zen (default) + linux (fallback) |
| Snapshots | Snapper + grub-btrfs (BTRFS only) |
| GPU | Intel, AMD, NVIDIA Turing/Legacy, all hybrids, VM |
| Swap | zram (zstd/lz4), swapfile, none |
| AUR | paru or yay |
| Repos | [zarchblack-repo] + [chaotic-aur] + [multilib] |

---

## Separate from ISO Build

This project is **completely independent** of the ZarchBlack ISO build system.
Located at: `/mnt/build/project-zarch-iso/zarch-installer/`
The ISO build files are in: `/mnt/build/project-zarch-iso/zarchblack_iso/`

---

## License

GPL-3.0 — ZarchBlack Team
