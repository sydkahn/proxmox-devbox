# Proxmox DevBox

Development workstation installer for Debian 13 (Trixie) LXC containers running XFCE.

## Contents

| File | Purpose |
|------|---------|
| `install-devbox.sh` | Idempotent installer — safe to run multiple times |
| `verify-install.sh` | Post-install verification of all tools |

## Quick Start

```bash
# 1. Make scripts executable
chmod +x install-devbox.sh verify-install.sh

# 2. Run the installer
./install-devbox.sh

# 3. Verify the installation
./verify-install.sh
```

## What Gets Installed

### System tools
`curl`, `wget`, `git`, `nano`, `unzip`, `zip`, `htop`, `net-tools`, `build-essential`, `cmake`, `pkg-config`

### Language runtimes
- Python 3 + pip + venv
- Node.js 22.x LTS + npm (via [NodeSource](https://github.com/nodesource/distributions))

### Desktop / Remote
- xrdp configured to launch XFCE on remote desktop connections

### Editors
- **VS Code** — from Microsoft's official Debian repository
- **OpenCode** — already installed in this environment

### PlatformIO
- CLI (`pio`) via pip
- VS Code extension (`platformio.platformio-ide`)

### ESP32
- `esptool` for flashing firmware
- ESP-IDF build prerequisites (ninja, ccache, libusb, etc.)
- Dedicated `~/Projects/ESP32` working directory

### GitHub
- GitHub CLI (`gh`) from Debian repository

### Project directories
```
~/Projects/GitHub
~/Projects/ESP32
~/Projects/Arduino
```

## Idempotence

The installer is designed to be run multiple times. It skips packages and tools that are already installed. Run it again to install any missing components after a failed or partial install.

## Verification

```bash
./verify-install.sh
```

Checks for: `python3`, `node`, `npm`, `git`, `gh`, `code`, `pio`, `esptool`, `xrdp`. Missing tools are reported as failures.

## Remote Desktop

Connect to the container's IP address on port 3389 using any RDP client:

```
Host: <container-ip>
Port: 3389
User: syd
Session: Xorg
```

## Debian 13 Compatibility Notes

- **NodeSource GPG key**: Debian 13's OpenPGP implementation (`sqv`) rejects SHA-1 signatures. NodeSource fixed their key (SHA-512) in mid-2026. The `setup_22.x` script handles this correctly.
- **GitHub CLI**: Available natively in Debian 13 (no external repo needed).
- **VS Code**: Installed from Microsoft's repository — works on Debian 13 without issues.

## Project Structure

```
~/Projects/
├── GitHub/     # Clone repositories here
├── ESP32/      # ESP-IDF projects and experiments
└── Arduino/    # Arduino sketches
```
