#!/usr/bin/env bash
set -euo pipefail

# ============================================================
# Proxmox DevBox Installer
# Debian 13 (Trixie) LXC Development Workstation Setup
# ============================================================

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

info()  { echo -e "${BLUE}[INFO]${NC}  $1"; }
ok()    { echo -e "${GREEN}[OK]${NC}    $1"; }
warn()  { echo -e "${YELLOW}[WARN]${NC}  $1"; }
fail()  { echo -e "${RED}[FAIL]${NC}  $1"; exit 1; }
skip()  { echo -e "${YELLOW}[SKIP]${NC}  $1"; }
step()  { echo; echo -e "${BLUE}==>${NC} $1"; }

# --------------------------------------------------
# Environment checks
# --------------------------------------------------
step "Checking environment"

if [ "$(id -u)" -eq 0 ]; then
    fail "Do not run this script as root. Use a user with sudo."
fi

if ! command -v sudo &>/dev/null; then
    fail "sudo is required. Install it first: apt install sudo"
fi

if ! groups | grep -q '\bsudo\b'; then
    fail "User is not in the sudo group. Add with: sudo usermod -aG sudo $(whoami)"
fi

if [ ! -f /etc/debian_version ]; then
    fail "This script is designed for Debian."
fi

DEBIAN_VERSION=$(cat /etc/debian_version)
info "Debian version: $DEBIAN_VERSION"

if ! grep -q "trixie\|13" /etc/os-release 2>/dev/null; then
    warn "Expected Debian 13 (Trixie), detected: $(grep PRETTY_NAME /etc/os-release 2>/dev/null || echo unknown)"
fi

ok "Environment checks passed"

# --------------------------------------------------
# Helper: idempotent package install
# --------------------------------------------------
APT_UPDATED=false
apt_update() {
    if [ "$APT_UPDATED" = false ]; then
        info "Updating package lists..."
        sudo apt-get update -qq
        APT_UPDATED=true
    fi
}

install_packages() {
    local to_install=()
    for pkg in "$@"; do
        if ! dpkg -l "$pkg" 2>/dev/null | awk '{print $1}' | grep -q "^ii"; then
            to_install+=("$pkg")
        fi
    done
    if [ ${#to_install[@]} -gt 0 ]; then
        apt_update
        info "Installing: ${to_install[*]}"
        sudo apt-get install -y "${to_install[@]}"
        ok "Installed: ${to_install[*]}"
    else
        skip "All packages already installed"
    fi
}

# --------------------------------------------------
# 1. System tools
# --------------------------------------------------
step "System tools"

install_packages \
    curl \
    wget \
    git \
    nano \
    unzip \
    zip \
    htop \
    net-tools \
    build-essential \
    cmake \
    pkg-config

# --------------------------------------------------
# 2. Python development
# --------------------------------------------------
step "Python development tools"

install_packages python3-pip python3-venv

# Ensure ~/.local/bin is in PATH for pip --user installs
export PATH="$HOME/.local/bin:$PATH"
if ! grep -q '\.local/bin' "$HOME/.profile" 2>/dev/null; then
    echo >> "$HOME/.profile"
    echo 'if [ -d "$HOME/.local/bin" ]; then' >> "$HOME/.profile"
    echo '    PATH="$HOME/.local/bin:$PATH"' >> "$HOME/.profile"
    echo 'fi' >> "$HOME/.profile"
    ok "Added ~/.local/bin to PATH in ~/.profile"
fi

# --------------------------------------------------
# 3. Node.js LTS
# --------------------------------------------------
step "Node.js LTS"

if command -v node &>/dev/null; then
    skip "Node.js already installed: $(node --version)"
else
    info "Installing Node.js 22.x LTS from NodeSource..."

    # Fetch and run the official NodeSource setup script.
    # This correctly handles the GPG key (resolved SHA-1 issue on Debian 13).
    curl -fsSL https://deb.nodesource.com/setup_22.x | sudo -E bash -

    sudo apt-get install -y nodejs
    ok "Node.js $(node --version) installed"
    ok "npm $(npm --version) installed"
fi

# --------------------------------------------------
# 4. xrdp + XFCE configuration
# --------------------------------------------------
step "xrdp and XFCE session"

if ! dpkg -l xrdp 2>/dev/null | awk '{print $1}' | grep -q "^ii"; then
    info "xrdp not found, installing..."
    install_packages xrdp
fi

if [ ! -f "$HOME/.xsession" ]; then
    echo "xfce4-session" > "$HOME/.xsession"
    chmod +x "$HOME/.xsession"
    ok "Created ~/.xsession for XFCE desktop"
else
    skip "~/.xsession already exists"
fi

# Ensure xrdp service is running
if ! systemctl is-active --quiet xrdp 2>/dev/null; then
    sudo systemctl enable xrdp --now
    ok "xrdp started and enabled"
else
    skip "xrdp already running"
fi

ok "xrdp configured for XFCE remote desktop"

# --------------------------------------------------
# 5. VS Code
# --------------------------------------------------
step "Visual Studio Code"

if command -v code &>/dev/null; then
    skip "VS Code already installed: $(code --version 2>/dev/null | head -1)"
else
    info "Setting up Microsoft VS Code repository..."

    # Import Microsoft GPG key
    curl -fsSL https://packages.microsoft.com/keys/microsoft.asc \
        | sudo gpg --dearmor -o /usr/share/keyrings/packages.microsoft.gpg

    # Add VS Code repository
    echo "deb [arch=amd64 signed-by=/usr/share/keyrings/packages.microsoft.gpg] https://packages.microsoft.com/repos/code stable main" \
        | sudo tee /etc/apt/sources.list.d/vscode.list > /dev/null

    sudo apt-get update -qq
    sudo apt-get install -y code
    ok "VS Code installed: $(code --version 2>/dev/null | head -1)"
fi

# --------------------------------------------------
# 6. GitHub CLI
# --------------------------------------------------
step "GitHub CLI"

if command -v gh &>/dev/null; then
    skip "GitHub CLI already installed: $(gh --version 2>/dev/null | head -1)"
else
    install_packages gh
    ok "$(gh --version 2>/dev/null | head -1)"
fi

# --------------------------------------------------
# 7. PlatformIO
# --------------------------------------------------
step "PlatformIO"

# CLI via pip (user install)
if command -v pio &>/dev/null; then
    skip "PlatformIO CLI already installed"
else
    info "Installing PlatformIO CLI..."
    pip3 install --user platformio
    if command -v pio &>/dev/null; then
        ok "PlatformIO CLI installed: $(pio --version 2>/dev/null)"
    else
        warn "PlatformIO CLI installed but not in PATH (try logging out and back in)"
    fi
fi

# VS Code extension (best-effort, may fail in headless container)
if command -v code &>/dev/null; then
    if code --list-extensions 2>/dev/null | grep -q platformio; then
        skip "PlatformIO VS Code extension already installed"
    else
        info "Installing PlatformIO VS Code extension..."
        if code --install-extension platformio.platformio-ide \
            --no-sandbox --user-data-dir "$HOME/.vscode" &>/dev/null; then
            ok "PlatformIO VS Code extension installed"
        else
            warn "Could not install PlatformIO extension in headless mode."
            warn "Open VS Code after connecting via xrdp and install it from the marketplace."
        fi
    fi
fi

# --------------------------------------------------
# 8. ESP32 development
# --------------------------------------------------
step "ESP32 development tools"

# esptool
if command -v esptool.py &>/dev/null || command -v esptool &>/dev/null; then
    skip "esptool already installed"
else
    info "Installing esptool..."
    pip3 install --user esptool
    ok "esptool installed"
fi

# ESP-IDF prerequisites
install_packages \
    ninja-build \
    ccache \
    libusb-1.0-0 \
    libffi-dev \
    libssl-dev \
    dfu-util

# Create ESP32 project directory
ESP32_DIR="$HOME/Projects/ESP32"
if [ ! -d "$ESP32_DIR" ]; then
    mkdir -p "$ESP32_DIR"
fi

# --------------------------------------------------
# 9. Project directories
# --------------------------------------------------
step "Project directories"

mkdir -p "$HOME/Projects/GitHub"
mkdir -p "$HOME/Projects/Arduino"

ok "Project directories ready:"
echo "    $HOME/Projects/GitHub"
echo "    $HOME/Projects/ESP32"
echo "    $HOME/Projects/Arduino"

# --------------------------------------------------
# 10. OpenCode configuration notes
# --------------------------------------------------
step "OpenCode"

OPencode_BIN="$HOME/.opencode/bin/opencode"
if [ -x "$OPencode_BIN" ]; then
    ok "OpenCode found: $($OPencode_BIN --version 2>/dev/null)"
    info "OpenCode config is at $HOME/.opencode/"
    info "Use opencode via the 'opencode' command (already in your PATH from ~/.bashrc)"
else
    warn "OpenCode not found at $OPencode_BIN"
    info "To install: curl -fsSL https://opencode.ai/install.sh | bash"
fi

# --------------------------------------------------
# Summary
# --------------------------------------------------
echo
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}  DevBox installation complete!${NC}"
echo -e "${GREEN}========================================${NC}"
echo
echo "  Connect via xrdp:  <host>:3389"
echo "  Default desktop:   XFCE"
echo
echo "  Project folders:"
echo "    ~/Projects/GitHub"
echo "    ~/Projects/ESP32"
echo "    ~/Projects/Arduino"
echo
echo "  Run verify-install.sh to confirm everything works."
echo
