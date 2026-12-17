# Panora

An opinionated, Zirconium-inspired Fedora Atomic (`bootc`) desktop image built
with **ScrollWM** (`dawsers/scroll`), **DMS / Dux Modular Shell** (`duxlabs.dev`),
and **Dux Greeter** (`greetd`) on top of the `finpilot` / Project Bluefin OCI
template.

> Be the one who moves, not the one who is moved.

## What Makes Panora Different?

Panora is built from `quay.io/fedora-ostree-desktops/base-atomic:44` with
[`projectbluefin/common`](https://github.com/projectbluefin/common) and
[`ublue-os/brew`](https://github.com/ublue-os/brew), adding a complete scrolling
Wayland desktop environment in two variants:

- **`panora`** — standard Mesa / Intel / AMD image (with Terra codec-complete `mesa-*` and RPM Fusion Free codecs)
- **`panora-nvidia`** — adds pre-built open-kernel NVIDIA drivers (`ublue-os/akmods-nvidia-open`) and NVIDIA Container Toolkit (`CDI`)

### Added Packages (Build-time)

- **Compositor & Shell**: `scroll` (via Terra), `dms`, `dux-greeter`, `quickshell`, `dux-gop`, `dux-search`, `matugen`, `material-symbols-fonts` (via `duxlabs/dms` + `duxlabs/dux-repo`)
- **Desktop Core**: `greetd`, `foot`, `nautilus`, `gvfs*`, `file-roller`, `pipewire`, `wireplumber`, `bluez`, `NetworkManager-wifi`, `tuned-ppd`, `xorg-x11-server-Xwayland`, `xdg-desktop-portal-{wlr,gtk}`, `polkit`, `gnome-keyring`
- **Utilities & Media**: `wl-clipboard`, `cliphist`, `grim`, `slurp`, `brightnessctl`, `playerctl`, `ddcutil`, `cava`, `qt5-qtwayland`, `qt6-qtwayland`, `qt6ct`, `adw-gtk3-theme`, `papirus-icon-theme`, Terra patched `mesa-*`, RPM Fusion Free `ffmpeg`, `gstreamer1-plugins-bad-freeworld`, `gstreamer1-plugins-ugly`
- **Fonts**: Noto Sans/Serif/Emoji, JetBrains Mono, Inter, Font Awesome
- **Template CLI plumbing**: `just`, `gum`, `fzf`, `jq`, `uupd`

### Added Applications (Runtime)

- **CLI tools (Homebrew)**: declared in `custom/brew/` (`ujust install-default-apps`, `ujust install-dev-tools`)
- **GUI apps (Flatpak, first boot)**:
  - `org.mozilla.firefox` (Firefox)
  - `io.github.kolunmi.Bazaar` (Bazaar Flathub store)
  - `com.github.tchx84.Flatseal` (Flatseal)

### Configuration Changes

- **Display Manager**: `greetd.service` enabled on `graphical.target` running `dms-greeter --command scroll -C /etc/greetd/scroll`
- **XDG Portals**: `/usr/share/xdg-desktop-portal/scroll-portals.conf` routing `Screenshot` and `ScreenCast` to `wlr`, defaults to `gtk`
- **Seeded `/etc/skel/.config/`**:
  - `scroll/config` — Zirconium-style scrolling keybinds (`Super+Space`/`Super+d` DMS launcher, `Super+Tab` overview, `Super+minus/equal` column width cycling, `Super+Return` Foot, `Super+e` Nautilus, `Super+Alt+l` lock, `Super+v` clipboard, `Super+n` notifications, `Super+Shift+e` powermenu)
  - `foot/foot.ini` — JetBrains Mono 11pt dark palette
  - `environment.d/10-panora-wayland.conf` — Wayland session defaults (`XDG_CURRENT_DESKTOP=scroll`)
- **Services**: `bluetooth.service`, `tuned-ppd.service`, user `pipewire`/`wireplumber`, `uupd.timer`, `brew-setup.service`, `flatpak-preinstall.service`, `podman.socket`

## Default Keybinds Quick Reference

| Keybind | Action |
|---|---|
| `Super + Return` | Open Foot terminal |
| `Super + Space` / `Super + d` | Toggle DMS Spotlight launcher |
| `Super + e` | Open Nautilus files |
| `Super + q` | Close focused window |
| `Super + h/j/k/l` (or Arrows) | Focus left / down / up / right |
| `Super + Shift + h/j/k/l` | Move window/column |
| `Super + -` / `Super + =` | Cycle column width (`cycle_size h`) |
| `Super + t` / `Super + Shift + f` | Set column width to 50% / 100% |
| `Super + f` | Toggle fullscreen |
| `Super + Tab` / `Super + Shift + Tab` | Workspace / all-workspaces overview |
| `Super + v` | Toggle DMS clipboard history |
| `Super + n` | Toggle DMS notification center |
| `Super + Alt + l` | Lock screen (`dms ipc call lock lock`) |
| `Super + Shift + e` | Toggle DMS power menu |
| `Print` / `Super + Shift + s` | Fullscreen / region screenshot |

## Switching to Panora

From an existing Fedora Atomic / `bootc` installation:

```bash
# Standard Mesa / Intel / AMD image (testing stream)
sudo bootc switch --transport registry ghcr.io/panoraos/panora:stable-testing
sudo systemctl reboot

# NVIDIA open-kernel driver image (testing stream)
sudo bootc switch --transport registry ghcr.io/panoraos/panora-nvidia:stable-testing
sudo systemctl reboot
```

Once promoted to `stable`, replace `:stable-testing` with `:stable`.

Then, as your user:

```bash
ujust install-config          # re-apply /etc/skel/.config defaults (with backups)
ujust sync-greeter            # sync current DMS theme/wallpaper to Dux Greeter
ujust reload-scroll           # reload ScrollWM configuration
ujust install-default-apps    # Homebrew: the default Brewfile
ujust install-dev-tools       # Homebrew: the development Brewfile
ujust configure-dev-groups    # add yourself to docker and libvirt
```

First boot unpacks Homebrew and installs the declared Flatpaks; both need a
network connection. Check them with `systemctl status brew-setup.service` and
`systemctl status flatpak-preinstall.service`.

## Local Building & Testing

```bash
just build panora stable                  # build standard Mesa image
NVIDIA=1 just build panora-nvidia stable  # build NVIDIA variant
just build-qcow2                          # build a QCOW2 disk image
just run-vm-qcow2                         # boot it in a VM
just build-iso                            # build an installer ISO
just test-unit                            # run the test suite
just lint                                 # shellcheck tracked *.sh scripts
just check                                # check Justfile & ujust formatting
```

## Releases

| Branch   | Image tag         | Audience                       |
| -------- | ----------------- | ------------------------------ |
| `main`   | `:stable-testing` | Testers and release candidates |
| `stable` | `:stable`         | Production                     |

Merging to `main` publishes `:stable-testing` for both `panora` and
`panora-nvidia`. The weekly promotion PR (`main` → `stable`) promotes both
verified digests without rebuilding.

> **Known gap:** the promotion gate checks the digest and the signature only. It
> runs no end-to-end tests, so `release/ready` means "signed and unmodified",
> not "functionally validated".

## Image signing

Images are signed with keyless OIDC via Cosign and GitHub Actions. There is no
key to generate or store.

```bash
cosign verify \
  --certificate-identity-regexp="https://github.com/panoraos/panora/.github/workflows/" \
  --certificate-oidc-issuer="https://token.actions.githubusercontent.com" \
  ghcr.io/panoraos/panora:stable
```

### Where the signature is checked

**In CI, on the way to `:stable` — and not verified on the device.** The
promotion gate is the only enforcement point. An installed system pulls its
updates over an unverified transport (`image-info.json`'s `image-ref` is
`ostree-unverified-image:docker://…`), so `bootc upgrade` does not check the
cosign signature.

## Troubleshooting

[The `troubleshooting` skill](.agents/skills/troubleshooting/SKILL.md) covers
build, CI, and runtime failures symptom-first. The two most common first-boot
surprises:

- **No Flatpaks.** `flatpak-preinstall.service` needs a network connection and
  reports success even when it cannot reach Flathub, so a first boot before
  Wi-Fi is configured installs nothing. Reboot once you are online.
- **No `brew`.** `brew-setup.service` unpacks Homebrew on first boot; check its
  status before reaching for a reinstall.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).
