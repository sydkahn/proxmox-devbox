#!/usr/bin/env bash
set -euo pipefail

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
