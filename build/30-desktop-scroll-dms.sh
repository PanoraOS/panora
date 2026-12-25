#!/usr/bin/env bash

set -euo pipefail

###############################################################################
# Desktop environment: ScrollWM + DMS (Dux Modular Shell) + Dux Greeter
###############################################################################
# Builds the desktop session on top of Fedora's minimal base-atomic image:
#   1. Core Wayland, PipeWire, Bluetooth, portals, Foot, Nautilus, theming, fonts
#   2. ScrollWM + codec-complete Mesa/multimedia stack from Terra (isolated)
#   3. DMS, Dux Greeter, and Dux Suite helpers from duxlabs COPRs (isolated)
#   4. Wayland session registration and systemd unit enablement
###############################################################################

# shellcheck source=/dev/null
source /ctx/build/copr-helpers.sh

shopt -s nullglob

echo "::group:: Install Wayland desktop base and utilities"

# install_weak_deps=0 is active during the build, so every runtime portal,
# audio, keyring, font, and utility package is named explicitly.
dnf5 install -y \
	pipewire \
	pipewire-pulseaudio \
	pipewire-alsa \
	pipewire-jack-audio-connection-kit \
	wireplumber \
	bluez \
	bluez-tools \
	NetworkManager-wifi \
	NetworkManager-bluetooth \
	tuned-ppd \
	upower \
	iio-sensor-proxy \
	xorg-x11-server-Xwayland \
	xdg-desktop-portal \
	xdg-desktop-portal-wlr \
	xdg-desktop-portal-gtk \
	xdg-user-dirs \
	xdg-utils \
	polkit \
	gnome-keyring \
	gnome-keyring-pam \
	foot \
	nautilus \
	gvfs \
	gvfs-mtp \
	gvfs-smb \
	gvfs-archive \
	gvfs-fuse \
	file-roller \
	wl-clipboard \
	cliphist \
	grim \
	slurp \
	brightnessctl \
	playerctl \
	ddcutil \
	cava \
	qt6-qtwayland \
	qt5-qtwayland \
	qt6ct \
	adw-gtk3-theme \
	papirus-icon-theme \
	greetd \
	google-noto-sans-fonts \
	google-noto-serif-fonts \
	google-noto-emoji-fonts \
	jetbrains-mono-fonts-all \
	rsms-inter-fonts \
	fontawesome-fonts-all

echo "::endgroup::"

echo "::group:: Install ScrollWM and codec-complete Mesa from Terra"

FEDORA_VERSION="$(rpm -E %fedora)"
dnf5 install -y --nogpgcheck \
	--repofrompath "terra,https://repos.fyralabs.com/terra${FEDORA_VERSION}" \
	terra-release \
	terra-release-mesa

# Keep Terra disabled by default; 90-cleanup.sh also enforces this as a backstop.
dnf5 config-manager setopt 'terra*.enabled=0'

dnf5 install -y --enablerepo=terra scroll

# Install codec-complete Mesa drivers from Terra.
dnf5 install -y --enablerepo=terra-mesa mesa-va-drivers mesa-dri-drivers mesa-vulkan-drivers
dnf5 distro-sync -y --enablerepo=terra-mesa 'mesa-*'

echo "::endgroup::"

echo "::group:: Install multimedia codecs from RPM Fusion Free"

dnf5 install -y "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-${FEDORA_VERSION}.noarch.rpm"
dnf5 config-manager setopt 'rpmfusion*.enabled=0'
dnf5 install -y \
	--enablerepo=rpmfusion-free,rpmfusion-free-updates \
	--allowerasing \
	ffmpeg \
	gstreamer1-plugins-bad-freeworld \
	gstreamer1-plugins-ugly

echo "::endgroup::"

echo "::group:: Install DMS, Dux Greeter, and Dux Suite"

copr_install_isolated_multi \
	"duxlabs/dms duxlabs/dux-repo" \
	dms \
	dux-greeter \
	quickshell \
	dux-gop \
	dux-search \
	matugen \
	material-symbols-fonts

echo "::endgroup::"

echo "::group:: Configure Wayland session and desktop services"

SCROLL_DESKTOP="/usr/share/wayland-sessions/scroll.desktop"
mkdir -p "$(dirname "${SCROLL_DESKTOP}")"
if [[ ! -f "${SCROLL_DESKTOP}" ]]; then
	cat >"${SCROLL_DESKTOP}" <<'EOF'
[Desktop Entry]
Name=Scroll
Comment=Scrolling tiling Wayland compositor
Exec=scroll
Type=Application
DesktopNames=scroll;wlroots
EOF
elif ! grep -q '^DesktopNames=' "${SCROLL_DESKTOP}"; then
	printf 'DesktopNames=scroll;wlroots\n' >>"${SCROLL_DESKTOP}"
fi

systemctl set-default graphical.target
systemctl enable greetd.service
systemctl enable bluetooth.service
systemctl enable tuned-ppd.service
systemctl --global enable pipewire.socket
systemctl --global enable pipewire-pulse.socket
systemctl --global enable wireplumber.service

echo "::endgroup::"

shopt -u nullglob
