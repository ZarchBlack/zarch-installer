#!/usr/bin/env bash
# ============================================================
# ZarchBlack Installer — lib/repos.sh
# Add ZarchBlack repo, Chaotic-AUR, and multilib to pacman.conf
# ============================================================

# ── Import Chaotic-AUR key with fallback keyservers ──────────
_import_chaotic_key() {
    local keyid="3056513887B78AEB"
    local keyservers=("keyserver.ubuntu.com" "keys.openpgp.org" "pgp.mit.edu")
    local imported=0

    for ks in "${keyservers[@]}"; do
        if pacman-key --recv-key "$keyid" --keyserver "$ks" 2>/dev/null; then
            imported=1; break
        fi
        show_warning "Keyserver $ks failed, trying next..."
    done

    [[ $imported -eq 0 ]] && \
        pacman-key --recv-key "$keyid" \
            --keyserver hkps://keyserver.ubuntu.com 2>/dev/null || true

    pacman-key --lsign-key "$keyid" || true
}

# ── Apply pacman.conf options (on live ISO during pacstrap) ──
add_temp_repos() {
    # Enable multilib (handles both immediate and blank-line separated formats)
    sed -i '/^#\[multilib\]/{n;s/^#Include/Include/}' /etc/pacman.conf
    sed -i 's/^#\[multilib\]/[multilib]/' /etc/pacman.conf

    # ZarchBlack repo
    if ! grep -q "\[zarchblack-repo\]" /etc/pacman.conf; then
        cat >> /etc/pacman.conf <<'EOF'

[zarchblack-repo]
SigLevel = Optional TrustAll
Server = https://github.com/ZarchBlack/zarchblack-repo/releases/download/repo
EOF
    fi

    # Chaotic-AUR
    if ! grep -q "\[chaotic-aur\]" /etc/pacman.conf; then
        _import_chaotic_key
        pacman -U --noconfirm \
            'https://cdn-mirror.chaotic.cx/chaotic-aur/chaotic-keyring.pkg.tar.zst' \
            || show_warning "chaotic-keyring failed (non-fatal)"
        pacman -U --noconfirm \
            'https://cdn-mirror.chaotic.cx/chaotic-aur/chaotic-mirrorlist.pkg.tar.zst' \
            || show_warning "chaotic-mirrorlist failed (non-fatal)"
        cat >> /etc/pacman.conf <<'EOF'

[chaotic-aur]
SigLevel = Required DatabaseOptional
Include = /etc/pacman.d/chaotic-mirrorlist
EOF
    fi

    _tune_pacman /etc/pacman.conf
    pacman -Sy
}

# ── Add repos to the installed system ────────────────────────
add_system_repos() {
    local conf="$MOUNTPOINT/etc/pacman.conf"

    # Enable multilib (handles both immediate and blank-line separated formats)
    sed -i '/^#\[multilib\]/{n;s/^#Include/Include/}' "$conf"
    sed -i 's/^#\[multilib\]/[multilib]/' "$conf"

    # ZarchBlack repo
    if ! grep -q "\[zarchblack-repo\]" "$conf"; then
        cat >> "$conf" <<'EOF'

[zarchblack-repo]
SigLevel = Optional TrustAll
Server = https://github.com/ZarchBlack/zarchblack-repo/releases/download/repo
EOF
    fi

    # Chaotic-AUR
    if ! grep -q "\[chaotic-aur\]" "$conf"; then
        local keyid="3056513887B78AEB"
        local keyservers=("keyserver.ubuntu.com" "keys.openpgp.org" "pgp.mit.edu")
        local imported=0

        for ks in "${keyservers[@]}"; do
            if arch-chroot "$MOUNTPOINT" pacman-key --recv-key "$keyid" \
                    --keyserver "$ks" 2>/dev/null; then
                imported=1; break
            fi
            show_warning "Keyserver $ks failed, trying next..."
        done

        [[ $imported -eq 0 ]] && arch-chroot "$MOUNTPOINT" pacman-key \
            --recv-key "$keyid" \
            --keyserver hkps://keyserver.ubuntu.com 2>/dev/null || true

        arch-chroot "$MOUNTPOINT" pacman-key --lsign-key "$keyid" || true

        arch-chroot "$MOUNTPOINT" pacman -U --noconfirm \
            'https://cdn-mirror.chaotic.cx/chaotic-aur/chaotic-keyring.pkg.tar.zst' \
            || show_warning "chaotic-keyring failed"
        arch-chroot "$MOUNTPOINT" pacman -U --noconfirm \
            'https://cdn-mirror.chaotic.cx/chaotic-aur/chaotic-mirrorlist.pkg.tar.zst' \
            || show_warning "chaotic-mirrorlist failed"

        cat >> "$conf" <<'EOF'

[chaotic-aur]
SigLevel = Required DatabaseOptional
Include = /etc/pacman.d/chaotic-mirrorlist
EOF
    fi

    _tune_pacman "$conf"
    arch-chroot "$MOUNTPOINT" pacman -Sy
}

# ── pacman.conf tuning: Color, ILoveCandy, parallel downloads ─
_tune_pacman() {
    local conf="$1"
    local count="${CONFIG[parallel_downloads]}"
    local opts=(Color ILoveCandy VerbosePkgLists DisableDownloadTimeout)

    for opt in "${opts[@]}"; do
        if grep -q "^#\s*${opt}" "$conf"; then
            sed -i "s/^#\s*${opt}.*/${opt}/" "$conf"
        elif ! grep -q "^${opt}" "$conf"; then
            sed -i '/^\[options\]/a '"${opt}" "$conf"
        fi
    done

    if grep -q '^#*ParallelDownloads' "$conf"; then
        sed -i "s/^#*ParallelDownloads.*/ParallelDownloads = $count/" "$conf"
    else
        sed -i '/^\[options\]/a ParallelDownloads = '"$count" "$conf"
    fi
}
