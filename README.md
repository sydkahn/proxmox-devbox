# Proxmox DevBox

Debian 13 (Trixie) development workstation for Proxmox LXC containers.
Focused on embedded/IoT development with PlatformIO and esptool. Optionally
includes XFCE desktop + xrdp for remote GUI access, VS Code, and GitHub CLI.

## Quick Start

```bash
# Inside the container as root:
sudo bash install-devbox.sh
source ~/.bashrc
bash verify-install.sh
```

## What's Installed

### System packages
- **Build**: build-essential, cmake, pkg-config
- **Python**: python3, python3-venv, python3-dev (no system pip — Debian 13 hardened)
- **Containers**: docker.io, docker-compose (v2, with `docker compose` plugin)
- **Node**: nodejs, npm via [NodeSource](https://deb.nodesource.com/) (not Debian repos)
- **Editors/Shell**: neovim, tmux, zsh
- **CLI tools**: curl, wget, htop, ripgrep, fd-find, jq, tree, unzip, zip, tealdeer (tldr), bat, fastfetch, ca-certificates
- **Serial**: picocom, minicom, screen

> **Note for Debian users**: `bat` is installed as `batcat`, `fd-find` as `fdfind`.
> The install script creates `/usr/local/bin/{bat,fd}` symlinks so you can use
> the standard names.

### Optional features (enabled by default, comment out to skip)

| Feature | What it installs |
|---------|-----------------|
| XFCE + xrdp | Lightweight desktop + remote desktop on port 3389 |
| VS Code | From Microsoft's official Debian repository |
| GitHub CLI | `gh` from Debian repository |
| ESP-IDF prereqs | ninja, ccache, libusb, dfu-util |

### Python virtual environments (no system pip)

All Python tools are installed in isolated virtual environments per Debian 13's
PEP 668 policy (no system pip).

| Tool         | Location               | Use                         |
|--------------|------------------------|-----------------------------|
| PlatformIO   | `~/.platformio-venv`   | Embedded build/deploy       |
| esptool      | `~/.esptool-venv`      | ESP32/ESP8266 flashing      |

### Aliases

| Alias      | Expands to                              |
|------------|-----------------------------------------|
| `pio`      | `~/.platformio-venv/bin/pio`            |
| `esptool`  | `~/.esptool-venv/bin/esptool`           |
| `py`       | `python3`                               |
| `pip3`     | `python3 -m pip`                        |
| `venv`     | `python3 -m venv`                       |

### Project directories

```
~/Projects/GitHub
~/Projects/ESP32
~/Projects/Arduino
```

## Why no system pip?

Debian 13 enforces PEP 668 — installing pip packages system-wide breaks the
package manager. All Python tools live in isolated virtual environments.

## Debian 13 Compatibility Notes

- **NodeSource GPG key**: Debian 13's OpenPGP implementation (`sqv`) rejects
  SHA-1 signatures. NodeSource fixed their key (SHA-512) in mid-2026. The
  install script pre-cleans any stale keys to avoid apt rejection.
- **bat / fd-find**: Debian renames these to `batcat` / `fdfind` to avoid
  package name clashes; the script creates `/usr/local/bin` symlinks.
- **docker-compose**: Package is Docker Compose v2 in trixie, providing both
  `docker-compose` and the `docker compose` plugin.

## Files

| File                | Purpose                                    |
|---------------------|--------------------------------------------|
| `install-devbox.sh` | Full workstation setup (run as root)        |
| `verify-install.sh` | Post-install sanity check (run as any user) |
| `README.md`         | This file                                  |

## Customizing

Edit `install-devbox.sh` to add/remove packages before running. The `PACKAGES`
array at the top is the place to start. Optional features (XFCE, VS Code, etc.)
are in labelled sections near the middle of the script.
