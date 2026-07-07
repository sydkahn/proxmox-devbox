#!/usr/bin/env bash
set -euo pipefail

# ──────────────────────────────────────────────
# verify-install.sh
# Check that everything in devbox is working
# ──────────────────────────────────────────────

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
pass() { echo -e "  ${GREEN}✓${NC} $*"; }
fail() { echo -e "  ${RED}✗${NC} $*"; }
skip() { echo -e "  ${YELLOW}~${NC} $*"; }

ERRORS=0
TOTAL=0

check() {
    TOTAL=$((TOTAL + 1))
    local desc="$1"; shift
    if "$@" >/dev/null 2>&1; then
        pass "$desc"
    else
        fail "$desc"
        ERRORS=$((ERRORS + 1))
    fi
}

check_ver() {
    TOTAL=$((TOTAL + 1))
    local desc="$1" cmd="$2"
    local ver
    if command -v "$cmd" &>/dev/null; then
        ver=$("$cmd" --version 2>/dev/null | head -1)
        pass "$desc  ${ver:+(${ver})}"
    else
        fail "$desc"
        ERRORS=$((ERRORS + 1))
    fi
}

check_pkg() {
    TOTAL=$((TOTAL + 1))
    local desc="$1" pkg="$2"
    if dpkg -l "$pkg" 2>/dev/null | awk '{print $1}' | grep -q "^ii"; then
        local ver
        ver=$(dpkg -l "$pkg" 2>/dev/null | awk '/^ii/ {print $3}')
        pass "$desc  (${ver})"
    else
        fail "$desc"
        ERRORS=$((ERRORS + 1))
    fi
}

echo ''
echo -e "${CYAN}═══════════════════════════════════════════${NC}"
echo -e "${CYAN}  DevBox Verification${NC}"
echo -e "${CYAN}═══════════════════════════════════════════${NC}"
echo ''

# ── System ──────────────────────────────────────
echo -e "${YELLOW}[ System ]${NC}"
check "Debian 13+ detected" \
    sh -c 'grep -q "^VERSION_ID=\"1[3-9]\"" /etc/os-release'
check "Python 3 available" python3 --version
check "ca-certificates installed" test -d /usr/share/ca-certificates
check "python3-venv available" python3 -c "import venv"
check "Git installed" git --version
check_ver "Node.js" node
check_ver "npm" npm
check_ver "Docker CLI" docker
check "Docker Compose plugin" docker compose version
check_ver "neovim" nvim
check_ver "tmux" tmux
check_ver "ripgrep" rg
check_ver "jq" jq
check_ver "fastfetch" fastfetch
check_ver "bat (batcat symlink)" bat
check_ver "fd (fdfind symlink)" fd

# ── Python virtual environments ─────────────────
echo ''
echo -e "${YELLOW}[ Python Virtual Environments ]${NC}"
check "~/.platformio-venv exists" test -d "${HOME}/.platformio-venv"
check "~/.platformio-venv is valid venv" test -f "${HOME}/.platformio-venv/bin/python3"
check "PlatformIO installed" "${HOME}/.platformio-venv/bin/pio" --version
check "~/.esptool-venv exists" test -d "${HOME}/.esptool-venv"
check "~/.esptool-venv is valid venv" test -f "${HOME}/.esptool-venv/bin/python3"
check "esptool installed" "${HOME}/.esptool-venv/bin/esptool" version

# ── No system pip (Debian 13 policy) ────────────
echo ''
echo -e "${YELLOW}[ No system pip (Debian 13 hardened) ]${NC}"
if python3 -m pip --version >/dev/null 2>&1; then
    skip "pip accessible via python3 -m pip (good)"
else
    pass "pip not present at all (also fine)"
fi
if dpkg -l python3-pip >/dev/null 2>&1; then
    fail "python3-pip system package is installed (against policy)"
    ERRORS=$((ERRORS + 1))
else
    pass "python3-pip system package is NOT installed"
fi

# ── Shell aliases ───────────────────────────────
echo ''
echo -e "${YELLOW}[ Shell Configuration ]${NC}"
check "bashrc.d/devbox exists" test -f "${HOME}/.bashrc.d/devbox"
check "/etc/profile.d/devbox.sh exists" test -f /etc/profile.d/devbox.sh

# ── Docker ──────────────────────────────────────
echo ''
echo -e "${YELLOW}[ Docker ]${NC}"
if systemctl is-active docker >/dev/null 2>&1; then
    pass "Docker service is running"
else
    skip "Docker service not running (restart LXC or start manually)"
fi

# ── Optional tools ──────────────────────────────
echo ''
echo -e "${YELLOW}[ Optional Tools ]${NC}"
check_ver "GitHub CLI" gh
check_ver "VS Code" code
check_pkg "xrdp" xrdp

# ── Project directories ─────────────────────────
echo ''
echo -e "${YELLOW}[ Project Directories ]${NC}"
check "~/Projects/GitHub" test -d "${HOME}/Projects/GitHub"
check "~/Projects/ESP32" test -d "${HOME}/Projects/ESP32"
check "~/Projects/Arduino" test -d "${HOME}/Projects/Arduino"

# ── Summary ─────────────────────────────────────
echo ''
echo -e "${CYAN}───────────────────────────────────────────${NC}"
if [ "$ERRORS" -eq 0 ]; then
    echo -e "${GREEN}  All ${TOTAL} checks passed!${NC}"
else
    echo -e "${RED}  ${ERRORS}/${TOTAL} checks failed${NC}"
fi
echo -e "${CYAN}───────────────────────────────────────────${NC}"
echo ''

exit "$ERRORS"
