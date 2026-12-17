#!/usr/bin/env bash

set -euo pipefail

###############################################################################
# NVIDIA open-kernel driver and container toolkit (optional variant)
###############################################################################
# Provisions NVIDIA support into the base image from the pre-built akmods that
# ublue-os publishes when built with ARG NVIDIA=1 (panora-nvidia).
# When NVIDIA != 1 (default standard Mesa panora image), this phase exits early
# as a no-op so layers above remain shared.
#
# Nothing is compiled here. ublue-os/akmods publishes the modules as a container
# image whose tag carries the exact kernel version, so the akmod and the kernel
# it was built against are always taken together.
#
# Hardware-verified only: a container build can install the driver but cannot
# prove it loads or that Wayland comes up. Check `nvidia-smi` on a real GPU.
###############################################################################

if [[ "${NVIDIA:-0}" != "1" ]]; then
	echo "NVIDIA build disabled (NVIDIA=${NVIDIA:-0}); skipping NVIDIA driver phase."
	exit 0
fi

# Stock Fedora kernels, Silverblue and base-atomic included, use the "main" flavor.
AKMODS_FLAVOR="${AKMODS_FLAVOR:-main}"
FEDORA_MAJOR="$(rpm -E %fedora)"
BASE_KERNEL="$(rpm -q kernel-core --queryformat '%{VERSION}-%{RELEASE}.%{ARCH}')"
AKMODS_TAG="${AKMODS_FLAVOR}-${FEDORA_MAJOR}-${BASE_KERNEL}"
AKMODS_FALLBACK_TAG="${AKMODS_FLAVOR}-${FEDORA_MAJOR}"

echo "::group:: Pull the pre-built kernel modules"

# The tag matches the base image's kernel when akmods has already built it.
# When Fedora's base-atomic moves to a newer kernel before ublue-os/akmods
# catches up, fall back to the signed floating `main-NN` image and align the
# kernel from the /kernel-rpms payload bundled inside the same akmods image.
dnf5 install -y skopeo jq

# The akmods image carries kernel modules and the driver RPMs that
# nvidia-install.sh installs as root, so the pull only accepts content signed by
# ublue-os/akmods. The key is build/akmods-cosign.pub, a copy of the repository's
# cosign.pub, so a registry or tag that is not theirs cannot supply the modules.
# The signature names the floating `main-NN` reference while the pull may be the
# kernel-exact tag, so the identity is matched by repository, not by tag.
AKMODS_IMAGE="ghcr.io/ublue-os/akmods-nvidia-open"
mkdir -p /tmp/akmods-policy/registries.d
cat >/tmp/akmods-policy/policy.json <<EOF
{
  "default": [{"type": "reject"}],
  "transports": {
    "docker": {
      "${AKMODS_IMAGE}": [
        {
          "type": "sigstoreSigned",
          "keyPath": "/ctx/build/akmods-cosign.pub",
          "signedIdentity": {"type": "matchRepository"}
        }
      ]
    }
  }
}
EOF
cat >/tmp/akmods-policy/registries.d/ghcr.yaml <<'EOF'
docker:
  ghcr.io:
    use-sigstore-attachments: true
EOF
if ! skopeo --policy /tmp/akmods-policy/policy.json \
	--registries.d /tmp/akmods-policy/registries.d \
	copy --retry-times 3 \
	"docker://${AKMODS_IMAGE}:${AKMODS_TAG}" dir:/tmp/akmods-rpms; then
	echo "Exact akmods tag ${AKMODS_TAG} unavailable; falling back to ${AKMODS_FALLBACK_TAG} with bundled kernel RPMs."
	rm -rf /tmp/akmods-rpms
	skopeo --policy /tmp/akmods-policy/policy.json \
		--registries.d /tmp/akmods-policy/registries.d \
		copy --retry-times 3 \
		"docker://${AKMODS_IMAGE}:${AKMODS_FALLBACK_TAG}" dir:/tmp/akmods-rpms
fi

# The image carries its payload (/kernel-rpms and /rpms) in a single layer.
# Unpack it, then move the RPMs in with it so nvidia-install.sh finds them.
tarball="$(jq -r '.layers[0].digest' /tmp/akmods-rpms/manifest.json | cut -d: -f2)"
tar -xzf "/tmp/akmods-rpms/${tarball}" -C /tmp
mv /tmp/rpms/* /tmp/akmods-rpms/

KERNEL_VERSION=""
# shellcheck source=/dev/null
source /tmp/akmods-rpms/kmods/nvidia-vars
: "${KERNEL_VERSION:?KERNEL_VERSION missing from nvidia-vars}"

echo "::endgroup::"

if [[ "${KERNEL_VERSION}" != "${BASE_KERNEL}" ]]; then
	echo "::group:: Align kernel to akmods build (${BASE_KERNEL} -> ${KERNEL_VERSION})"

	KERNEL_RPMS=(
		"/tmp/kernel-rpms/kernel-${KERNEL_VERSION}.rpm"
		"/tmp/kernel-rpms/kernel-core-${KERNEL_VERSION}.rpm"
		"/tmp/kernel-rpms/kernel-modules-${KERNEL_VERSION}.rpm"
		"/tmp/kernel-rpms/kernel-modules-core-${KERNEL_VERSION}.rpm"
	)
	if [[ -f "/tmp/kernel-rpms/kernel-modules-extra-${KERNEL_VERSION}.rpm" ]]; then
		KERNEL_RPMS+=("/tmp/kernel-rpms/kernel-modules-extra-${KERNEL_VERSION}.rpm")
	fi

	INSTALLED_KERNELS=()
	for pkg in kernel kernel-core kernel-modules kernel-modules-core kernel-modules-extra; do
		if rpm -q "${pkg}" >/dev/null 2>&1; then
			INSTALLED_KERNELS+=("${pkg}")
		fi
	done
	if [[ ${#INSTALLED_KERNELS[@]} -gt 0 ]]; then
		dnf5 remove -y "${INSTALLED_KERNELS[@]}"
	fi
	rm -rf "/usr/lib/modules/${BASE_KERNEL}"
	dnf5 install -y "${KERNEL_RPMS[@]}"

	echo "::endgroup::"
fi

echo "::group:: Install the driver"

# Fedora ships a Go rewrite of the container toolkit that conflicts with the C
# implementation nvidia-install.sh expects.
dnf5 config-manager setopt excludepkgs=golang-github-nvidia-container-toolkit

# nvidia-install.sh reads these. IMAGE_NAME selects base-specific extras and has
# to stay the base name, not the fork name.
rpm --import "https://download.copr.fedorainfracloud.org/results/ublue-os/staging/pubkey.gpg"
IMAGE_NAME="${BASE_IMAGE_NAME}" \
	AKMODNV_PATH=/tmp/akmods-rpms \
	MULTILIB=0 \
	/tmp/akmods-rpms/ublue-os/nvidia-install.sh

# Mesa's nouveau Vulkan driver would otherwise advertise a device the NVIDIA
# driver already owns.
rm -f /usr/share/vulkan/icd.d/nouveau_icd.*.json
ln -sf libnvidia-ml.so.1 /usr/lib64/libnvidia-ml.so

echo "::endgroup::"

echo "::group:: Configure kernel arguments"

# nvidia-drm modeset is required for Wayland.
install -d -m0755 /usr/lib/bootc/kargs.d
cat >/usr/lib/bootc/kargs.d/00-nvidia.toml <<'EOF'
kargs = ["rd.driver.blacklist=nouveau", "modprobe.blacklist=nouveau", "nvidia-drm.modeset=1", "initcall_blacklist=simpledrm_platform_driver_init"]
EOF

echo "::endgroup::"

echo "::group:: Regenerate initramfs with NVIDIA modules"

depmod -a "${KERNEL_VERSION}"
dracut \
	--no-hostonly \
	--kver "${KERNEL_VERSION}" \
	--reproducible \
	--zstd \
	-v \
	--add ostree \
	-f "/usr/lib/modules/${KERNEL_VERSION}/initramfs.img"
chmod 0600 "/usr/lib/modules/${KERNEL_VERSION}/initramfs.img"

echo "::endgroup::"

echo "::group:: Install the NVIDIA container toolkit"

# CDI is how rootless Podman sees the GPU. The addons package enables
# nvidia-cdi-refresh.service, which generates /run/cdi/nvidia.yaml at boot, so no
# device list is baked into the image.
curl -fsSL https://nvidia.github.io/libnvidia-container/stable/rpm/nvidia-container-toolkit.repo \
	-o /etc/yum.repos.d/nvidia-container-toolkit.repo
dnf5 install -y nvidia-container-toolkit-base
nvidia-ctk config --set nvidia-container-cli.no-cgroups --in-place
rm -f /etc/yum.repos.d/nvidia-container-toolkit.repo

echo "::endgroup::"

echo "::group:: Configure NVIDIA Wayland environment"

install -d -m0755 /etc/environment.d
cat >/etc/environment.d/20-panora-nvidia.conf <<'EOF'
LIBVA_DRIVER_NAME=nvidia
__GLX_VENDOR_LIBRARY_NAME=nvidia
EOF

echo "::endgroup::"

echo "::group:: Verify the install"

# The same three packages Bluefin asserts in its test phase, plus initramfs.
for package in libnvidia-container-tools kmod-nvidia nvidia-driver-cuda; do
	rpm -q "${package}" >/dev/null || {
		echo "Missing NVIDIA package: ${package}" >&2
		exit 1
	}
done
test -s "/usr/lib/modules/${KERNEL_VERSION}/initramfs.img" || {
	echo "Missing initramfs for ${KERNEL_VERSION}" >&2
	exit 1
}

echo "::endgroup::"
