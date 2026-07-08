#!/usr/bin/env bash
# ============================================================
# ZarchBlack Installer — lib/ui.sh
# gum-based TUI helpers with ZarchBlack branding
# ============================================================

# Fallback ANSI colors (used before gum is confirmed available)
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
PURPLE='\033[0;35m'
NC='\033[0m'

have_gum() { command -v gum &>/dev/null; }

# ── Main header ──────────────────────────────────────────────
show_header() {
    clear
    if have_gum; then
        gum style \
            --foreground 212 --border-foreground 212 --border double \
            --align center --width 72 --margin "1 2" --padding "1 3" \
            "⚡ ${INSTALLER_NAME} v${VERSION} ⚡" \
            "" \
            "A modern Arch Linux installer — KDE Plasma + ZarchBlack" \
            "https://github.com/ZarchBlack/zarch-installer"
    else
        echo -e "${PURPLE}"
        echo "╔══════════════════════════════════════════════════════════════════════╗"
        echo "║                                                                      ║"
        echo "║            ⚡ ZarchBlack Installer v${VERSION} ⚡                  ║"
        echo "║                                                                      ║"
        echo "╚══════════════════════════════════════════════════════════════════════╝"
        echo -e "${NC}"
    fi
}

# ── Section header ───────────────────────────────────────────
show_section() {
    local title="$1"
    if have_gum; then
        gum style --foreground 212 --bold --margin "1 2" "$title"
    else
        echo -e "${PURPLE}▶ ${title}${NC}"
    fi
}

# ── Info / success / warning / error messages ────────────────
show_info() {
    if have_gum; then
        gum style --foreground 81 --margin "0 2" "  $1"
    else
        echo -e "${CYAN}  ℹ  $1${NC}"
    fi
}

show_success() {
    if have_gum; then
        gum style --foreground 82 "  ✓ $1"
    else
        echo -e "${GREEN}  ✓ $1${NC}"
    fi
}

show_warning() {
    if have_gum; then
        gum style --foreground 214 "  ⚠ $1"
    else
        echo -e "${YELLOW}  ⚠ $1${NC}"
    fi
}

show_error() {
    if have_gum; then
        gum style --foreground 196 "  ✗ $1"
    else
        echo -e "${RED}  ✗ $1${NC}"
    fi
}

# ── Confirm prompt ───────────────────────────────────────────
confirm_action() {
    local msg="$1"
    if have_gum; then
        gum confirm --affirmative "Yes" --negative "No" "$msg"
    else
        read -r -p "  $msg [y/N]: " ans
        [[ "$ans" =~ ^[Yy]$ ]]
    fi
}

# ── Pause / press enter ──────────────────────────────────────
pause() {
    local msg="${1:-Press Enter to continue...}"
    if have_gum; then
        gum input --placeholder "$msg" > /dev/null
    else
        read -r -p "  $msg"
    fi
}

# ── Run a step with label ────────────────────────────────────
# Runs in CURRENT shell so CONFIG changes persist
run_step() {
    local title="$1"; shift
    show_info "${title}"
    "$@"
    show_success "${title%...}"
}

# ── Error trap handler ───────────────────────────────────────
on_err() {
    local exit_code=$?
    local line_no="${1:-?}"
    local cmd="${2:-?}"

    if have_gum; then
        gum style --foreground 196 --bold --margin "1 2" \
            "❌ ERROR (exit=$exit_code) at line $line_no" \
            "$cmd"
        echo ""
        gum style --foreground 245 --margin "0 2" \
            "Tip: Check the command above and verify your disk/network."
        echo ""
        pause "Press Enter to exit..."
    else
        echo -e "${RED}ERROR at line $line_no (exit=$exit_code): $cmd${NC}"
    fi
    exit "$exit_code"
}
