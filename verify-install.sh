#!/usr/bin/env bash
set -euo pipefail

# ============================================================
# Proxmox DevBox Installer
# verify-install.sh - Check installed development tools
# ============================================================

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

pass=0
fail=0

check() {
    local label="$1" cmd="$2" ver

    printf "  %-16s " "$label"

    if command -v "$cmd" &>/dev/null; then
        ver=$("$cmd" --version 2>/dev/null | head -1)
        if [ -n "$ver" ]; then
            echo -e "${GREEN}OK${NC}  $ver"
        else
            echo -e "${GREEN}OK${NC}  (installed)"
        fi
        ((++pass))
    else
        echo -e "${RED}MISSING${NC}"
        ((++fail))
    fi
}

check_pip() {
    local label="$1" module="$2" ver

    printf "  %-16s " "$label"

    if python3 -c "import $module" 2>/dev/null; then
        ver=$(python3 -c \
            "import $module; print(getattr($module, '__version__', 'ok'))" 2>/dev/null)
        echo -e "${GREEN}OK${NC}  ${ver:-ok}"
        ((++pass))
    else
        echo -e "${RED}MISSING${NC}"
        ((++fail))
    fi
}

echo "============================================"
echo "  DevBox Installation Verification"
echo "============================================"
echo

echo "  Language runtimes:"
check       "Python 3"      python3
check       "Node.js"       node
check       "npm"           npm

echo
echo "  Version control:"
check       "Git"           git
check       "GitHub CLI"    gh

echo
echo "  Editors:"
check       "VS Code"       code

echo
echo "  Embedded:"
check       "PlatformIO"    pio
check       "esptool"       esptool.py
check_pip   "esptool (py)"  esptool

echo
echo "  Remote desktop:"
printf "  %-16s " "xrdp"
if dpkg -l xrdp 2>/dev/null | awk '{print $1}' | grep -q "^ii"; then
    ver=$(dpkg -l xrdp 2>/dev/null | awk '/^ii/ {print $3}')
    echo -e "${GREEN}OK${NC}  ${ver}"
    ((++pass))
else
    echo -e "${RED}MISSING${NC}"
    ((++fail))
fi

echo
echo "============================================"
echo -e "  ${GREEN}Passed:${NC} $pass  ${RED}Failed:${NC} $fail"
echo "============================================"

if [ "$fail" -gt 0 ]; then
    echo
    echo "  Some tools are missing. Re-run install-devbox.sh to install them."
    exit 1
fi
echo
