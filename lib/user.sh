#!/usr/bin/env bash
# ============================================================
# ZarchBlack Installer — lib/user.sh
# User account, groups, sudo, and root password
# ============================================================

create_user() {
    echo "root:${CONFIG[root_password]}" | arch-chroot "$MOUNTPOINT" chpasswd

    local groups="sys network scanner power cups realtime sambashare"
    groups+=" rfkill lp users video storage kvm optical audio wheel adm"

    for grp in $groups; do
        arch-chroot "$MOUNTPOINT" groupadd -f "$grp" 2>/dev/null || true
    done

    arch-chroot "$MOUNTPOINT" useradd \
        -m \
        -G "${groups// /,}" \
        -s /bin/bash \
        "${CONFIG[username]}"

    echo "${CONFIG[username]}:${CONFIG[user_password]}" | \
        arch-chroot "$MOUNTPOINT" chpasswd

    # Enable wheel group for sudo
    sed -i 's/^# %wheel ALL=(ALL:ALL) ALL/%wheel ALL=(ALL:ALL) ALL/' \
        "$MOUNTPOINT/etc/sudoers"
}
