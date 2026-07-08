#!/usr/bin/env bash
# ============================================================
# ZarchBlack Installer — lib/config.sh
# Shared configuration array used by all modules
# ============================================================

declare -A CONFIG

# ── Locale & Input ────────────────────────────────────────
CONFIG[locale]="en_US.UTF-8"
CONFIG[keyboard]="us"
CONFIG[timezone]="UTC"

# ── System Identity ───────────────────────────────────────
CONFIG[hostname]="zarchblack"

# ── User Credentials ──────────────────────────────────────
CONFIG[username]=""
CONFIG[user_password]=""
CONFIG[root_password]=""

# ── Disk & Filesystem ─────────────────────────────────────
CONFIG[disk]=""
CONFIG[filesystem]="btrfs"
CONFIG[partition_mode]="auto"   # auto | manual
CONFIG[boot_part]=""
CONFIG[root_part]=""
CONFIG[root_device]=""
CONFIG[reuse_efi]="no"

# ── Encryption (LUKS2) ────────────────────────────────────
CONFIG[encrypt]="no"
CONFIG[encrypt_boot]="no"
CONFIG[encrypt_password]=""

# ── Swap ──────────────────────────────────────────────────
CONFIG[swap]="zram"
CONFIG[swap_algo]="zstd"

# ── Hardware ──────────────────────────────────────────────
CONFIG[gfx_driver]="mesa"
CONFIG[uefi]="no"

# ── Packages & Tools ──────────────────────────────────────
CONFIG[parallel_downloads]="10"
CONFIG[aur_helper]="paru"
CONFIG[extra_kernel]=""

# ── Installer State ───────────────────────────────────────
INTERNET_OK="no"
MOUNTPOINT="/mnt"
VERSION="1.0.0"
INSTALLER_NAME="ZarchBlack Installer"
