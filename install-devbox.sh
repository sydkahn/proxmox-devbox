#!/usr/bin/env bash
set -euo pipefail

<<<<<<< HEAD
# ──────────────────────────────────────────────
# install-devbox.sh
# Debian 13 Proxmox LXC Development Workstation
# ──────────────────────────────────────────────

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
info()  { echo -e "${CYAN}[INFO]${NC}  $*"; }
ok()    { echo -e "${GREEN}[OK]${NC}    $*"; }
warn()  { echo -e "${YELLOW}[WARN]${NC}  $*"; }
err()   { echo -e "${RED}[ERR]${NC}   $*"; }

if [[ $EUID -ne 0 ]]; then
    err "This script must be run as root (LXC containers). Use: sudo bash install-devbox.sh"
    exit 1
fi

# ── Detect Debian version ──────────────────────
if [ -f /etc/os-release ]; then
    . /etc/os-release
    DISTRO="$ID"
    VERSION="$VERSION_ID"
else
    err "Cannot detect OS (/etc/os-release not found)"
    exit 1
fi
info "Detected: ${DISTRO} ${VERSION}"

if [[ "$DISTRO" != "Debian" || "$VERSION" != "13" ]]; then
    warn "This script was written for Debian 13 (you have ${DISTRO} ${VERSION})"
    warn "Continuing anyway — YOLO."
fi

# ── Prevent interactive prompts ────────────────
export DEBIAN_FRONTEND=noninteractive
export NEEDRESTART_MODE=a

# ── System packages ────────────────────────────
info "Updating package lists..."
apt-get update -qq

info "Installing system packages..."
PACKAGES=(
    # Build essentials
    build-essential
    cmake
    pkg-config

    # Python (NO system pip)
    python3
    python3-venv

    # Version control
    git

    # Containers
    docker.io
    docker-compose

    # Editors & shells
    zsh
    tmux
    neovim

    # Utilities
    ca-certificates
    curl
    wget
    htop
    ripgrep
    fd-find
    jq
    tree
    unzip
    zip
    tealdeer
    bat
    fastfetch

    # Serial / embedded
    picocom
    minicom
    screen
    udev

    # Python development headers (needed for some pip builds)
    python3-dev
    libffi-dev
    libssl-dev
)

apt-get install -y -qq "${PACKAGES[@]}"
ok "System packages installed."

# ── Symlinks for Debian-renamed tools ───────────
# bat is installed as 'batcat' on Debian (name clash)
if command -v batcat &>/dev/null && ! command -v bat &>/dev/null; then
    ln -sf "$(command -v batcat)" /usr/local/bin/bat
    ok "Created bat -> batcat symlink"
fi
# fd-find is installed as 'fdfind' on Debian (name clash)
if command -v fdfind &>/dev/null && ! command -v fd &>/dev/null; then
    ln -sf "$(command -v fdfind)" /usr/local/bin/fd
    ok "Created fd -> fdfind symlink"
fi

# ── Node.js (official NodeSource, NOT Debian package) ──
# Debian 13's nodejs/npm Debian packages have an unresolvable cross-dependency
# (Architecture:all package conflict). Install via NodeSource instead.
# NOTE: Debian 13 enforces SHA256+ GPG keys; NodeSource fixed their key in
# mid-2026. We pre-clean stale keys to avoid apt rejection.
if ! command -v node &>/dev/null || ! command -v npm &>/dev/null; then
    info "Installing Node.js LTS via NodeSource..."
    # Remove old key/sources in case they predate the SHA512 GPG fix
    rm -f /etc/apt/sources.list.d/nodesource.list /etc/apt/sources.list.d/nodesource.sources
    rm -f /usr/share/keyrings/nodesource.gpg /usr/share/keyrings/nodesource.gpg.key

    if curl -fsSL https://deb.nodesource.com/setup_22.x -o /tmp/nodesetup.sh; then
        bash /tmp/nodesetup.sh
        apt-get install -y -qq nodejs
        rm -f /tmp/nodesetup.sh
    else
        warn "NodeSource unreachable; falling back to Debian package"
        apt-get install -y -qq nodejs npm
    fi
fi
NODE_VER="$(node --version 2>/dev/null || echo 'unknown')"
NPM_VER="$(npm --version 2>/dev/null || echo 'unknown')"
ok "Node.js ${NODE_VER} / npm ${NPM_VER}"

# ── Shell aliases for convenience ──────────────
info "Setting up shell aliases..."
BASHRC_D="${HOME}/.bashrc.d"
mkdir -p "$BASHRC_D"

cat > "${BASHRC_D}/devbox" <<'BASHRCEOF'
# ── devbox tool aliases ──────────────────────────
alias pip3='python3 -m pip'
alias py='python3'
alias pio='~/.platformio-venv/bin/pio'
alias esptool='~/.esptool-venv/bin/esptool'
alias venv='python3 -m venv'
BASHRCEOF

# Source bashrc.d if not already configured
if ! grep -q 'bashrc.d' "${HOME}/.bashrc" 2>/dev/null; then
    {
        echo ''
        echo '# ── devbox bashrc.d loader ─────────────'
        echo 'if [ -d "${HOME}/.bashrc.d" ]; then'
        echo '    for rc in "${HOME}"/.bashrc.d/*; do'
        echo '        [ -r "$rc" ] && . "$rc"'
        echo '    done'
        echo 'fi'
    } >> "${HOME}/.bashrc"
fi

# Also write a standalone profile script for non-bash users
cat > /etc/profile.d/devbox.sh <<'PROFILEEOF'
# ── devbox PATH helpers ──────────────────────────
alias pio='~/.platformio-venv/bin/pio'
alias esptool='~/.esptool-venv/bin/esptool'
PROFILEEOF
chmod 644 /etc/profile.d/devbox.sh

ok "Shell aliases installed."

# ── Python virtual environments ─────────────────
info "Creating Python virtual environments..."

python3 -m venv --clear "${HOME}/.platformio-venv"
"${HOME}/.platformio-venv/bin/pip" install --upgrade pip wheel setuptools
"${HOME}/.platformio-venv/bin/pip" install platformio
ok "PlatformIO installed in ~/.platformio-venv"

python3 -m venv --clear "${HOME}/.esptool-venv"
"${HOME}/.esptool-venv/bin/pip" install --upgrade pip wheel setuptools
"${HOME}/.esptool-venv/bin/pip" install esptool
ok "esptool installed in ~/.esptool-venv"

# ── PlatformIO udev rules ───────────────────────
info "Installing PlatformIO udev rules..."
"${HOME}/.platformio-venv/bin/pio" system --udev-rules 2>/dev/null || true
udevadm control --reload-rules 2>/dev/null || true
ok "udev rules installed."

# ── Docker post-install ─────────────────────────
info "Configuring Docker..."
# Create docker group if it doesn't exist
getent group docker >/dev/null 2>&1 || groupadd docker
# Add the primary non-root user (root in LXC = real user outside)
usermod -aG docker root 2>/dev/null || true
# Enable and start Docker
systemctl enable docker 2>/dev/null || true
systemctl start docker 2>/dev/null || true
# Ensure docker compose plugin is available (trixie's docker-compose v2
# provides /usr/bin/docker-compose; the CLI plugin symlink may be missing)
if ! docker compose version &>/dev/null && command -v docker-compose &>/dev/null; then
    mkdir -p /usr/libexec/docker/cli-plugins
    ln -sf "$(command -v docker-compose)" /usr/libexec/docker/cli-plugins/docker-compose
    ok "Created docker compose plugin symlink"
fi
ok "Docker configured."

# ── npm global config (avoid sudo issues) ───────
info "Configuring npm..."
npm config set prefix "${HOME}/.npm-global" 2>/dev/null || true
ok "npm prefix set to ~/.npm-global."

# ── GitHub CLI ───────────────────────────────────
if ! command -v gh &>/dev/null; then
    info "Installing GitHub CLI..."
    apt-get install -y -qq gh
    ok "GitHub CLI installed: $(gh --version 2>/dev/null | head -1)"
else
    ok "GitHub CLI already installed"
fi

# ── VS Code (requires GUI / xrdp) ───────────────
if ! command -v code &>/dev/null; then
    info "Installing Visual Studio Code..."
    curl -fsSL https://packages.microsoft.com/keys/microsoft.asc \
        | gpg --dearmor -o /usr/share/keyrings/packages.microsoft.gpg
    echo "deb [arch=amd64 signed-by=/usr/share/keyrings/packages.microsoft.gpg] https://packages.microsoft.com/repos/code stable main" \
        > /etc/apt/sources.list.d/vscode.list
    apt-get update -qq
    apt-get install -y -qq code
    ok "VS Code installed: $(code --version 2>/dev/null | head -1)"
else
    ok "VS Code already installed"
fi

# ── XFCE desktop + xrdp ─────────────────────────
if ! dpkg -l xrdp &>/dev/null; then
    info "Installing XFCE desktop and xrdp..."
    apt-get install -y -qq xfce4 xfce4-goodies xrdp
    echo "xfce4-session" > "${HOME}/.xsession"
    chmod +x "${HOME}/.xsession"
    systemctl enable xrdp 2>/dev/null || true
    systemctl start xrdp 2>/dev/null || true
    ok "XFCE + xrdp installed (connect on port 3389)"
else
    ok "XFCE + xrdp already installed"
fi

# ── ESP-IDF prerequisites ───────────────────────
info "Installing ESP-IDF build prerequisites..."
apt-get install -y -qq ninja-build ccache libusb-1.0-0 dfu-util
ok "ESP-IDF prerequisites installed"

# ── PlatformIO VS Code extension ────────────────
if command -v code &>/dev/null; then
    if code --list-extensions 2>/dev/null | grep -q platformio; then
        ok "PlatformIO VS Code extension already installed"
    else
        info "Installing PlatformIO VS Code extension..."
        code --install-extension platformio.platformio-ide \
            --no-sandbox --user-data-dir "${HOME}/.vscode" &>/dev/null \
            && ok "PlatformIO VS Code extension installed" \
            || warn "Could not install PlatformIO extension in headless mode"
    fi
fi

# ── Project directories ─────────────────────────
info "Creating project directories..."
mkdir -p "${HOME}/Projects/GitHub"
mkdir -p "${HOME}/Projects/ESP32"
mkdir -p "${HOME}/Projects/Arduino"
ok "Project directories created"

# ── Final touches ───────────────────────────────
info "Cleaning up..."
apt-get autoremove -y -qq 2>/dev/null || true
apt-get autoclean -qq 2>/dev/null || true

echo ''
echo -e "${GREEN}╔══════════════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║       DevBox installation complete!             ║${NC}"
echo -e "${GREEN}╚══════════════════════════════════════════════════╝${NC}"
echo ''
echo -e "  ${CYAN}PlatformIO${NC}  ........................  ~/.platformio-venv"
echo -e "  ${CYAN}esptool${NC}     ........................  ~/.esptool-venv"
echo -e "  ${CYAN}Desktop${NC}     ........................  xrdp://<host>:3389"
echo -e "  ${CYAN}Projects${NC}    ........................  ~/Projects/{GitHub,ESP32,Arduino}"
echo ''
echo -e "  Run ${YELLOW}source ~/.bashrc${NC} or log out/in to pick up aliases."
echo -e "  Run ${YELLOW}bash verify-install.sh${NC} to check everything."
echo ''
=======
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
>>>>>>> b40a7a7df126eacec8800953764f10ce54999ccb
