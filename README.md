# Proxmox DevBox

Debian 13 development workstation for Proxmox LXC containers. Focused on embedded/IoT development with PlatformIO and esptool.

## Quick Start

```bash
# On the Proxmox host, create a Debian 13 LXC (or use an existing one).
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
- **Node**: nodejs, npm via [NodeSource](https://deb.nodesource.com/) (not Debian repos — see below)
- **Editors/Shell**: neovim, tmux, zsh
- **CLI tools**: curl, wget, htop, ripgrep, fd-find, jq, tree, unzip, zip, tealdeer (tldr), bat, fastfetch, ca-certificates
- **Serial**: picocom, minicom, screen

> **Note for Debian users**: `bat` is installed as `batcat`, `fd-find` as `fdfind`.
> The install script creates `/usr/local/bin/{bat,fd}` symlinks so you can use
> the standard names.

### Python virtual environments (no system pip)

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

## Why no system pip?

Debian 13 enforces PEP 668 — installing pip packages system-wide breaks the
package manager. All Python tools live in isolated virtual environments.

## Files

| File                | Purpose                                    |
|---------------------|--------------------------------------------|
| `install-devbox.sh` | Full workstation setup (run as root)        |
| `verify-install.sh` | Post-install sanity check (run as any user) |
| `README.md`         | This file                                  |

## Customizing

Edit `install-devbox.sh` to add/remove packages before running. The `PACKAGES`
array at the top is the place to start.
