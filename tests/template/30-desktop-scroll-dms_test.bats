#!/usr/bin/env bats
# Unit tests for build/30-desktop-scroll-dms.sh.
#
# Rewrites /ctx/, /usr/share/wayland-sessions, and systemctl/dnf5/rpm to a
# disposable sandbox so no host state is touched.
#
# Run with: bats tests/template/30-desktop-scroll-dms_test.bats

SCRIPT_DIR="$(cd "$(dirname "${BATS_TEST_FILENAME}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
BUILD_SRC="${REPO_ROOT}/build/30-desktop-scroll-dms.sh"

setup() {
	TEST_ROOT="${BATS_TEST_TMPDIR:-${BATS_TMPDIR}}/30-desktop.${BATS_TEST_NUMBER:-0}.$$"
	SANDBOX="${TEST_ROOT}/root"
	CTX="${TEST_ROOT}/ctx"
	STUB_BIN="${TEST_ROOT}/stub-bin"
	SCRIPT="${TEST_ROOT}/30-desktop-scroll-dms.sh"

	DNF5_LOG="${TEST_ROOT}/logs/dnf5.log"
	SYSTEMCTL_LOG="${TEST_ROOT}/logs/systemctl.log"

	mkdir -p "${STUB_BIN}" "${TEST_ROOT}/logs" "${CTX}/build" "${SANDBOX}/usr/share/wayland-sessions"
	cp "${REPO_ROOT}/build/copr-helpers.sh" "${CTX}/build/copr-helpers.sh"

	sed \
		-e "s#/ctx/#${CTX}/#g" \
		-e "s#/usr/share/wayland-sessions#${SANDBOX}/usr/share/wayland-sessions#g" \
		"${BUILD_SRC}" >"${SCRIPT}"

	export PATH="${STUB_BIN}:${PATH}"
	export DNF5_LOG SYSTEMCTL_LOG

	cat >"${STUB_BIN}/dnf5" <<'EOF'
#!/usr/bin/bash
printf '%s\n' "$*" >> "${DNF5_LOG}"
exit 0
EOF
	chmod +x "${STUB_BIN}/dnf5"

	cat >"${STUB_BIN}/systemctl" <<'EOF'
#!/usr/bin/bash
printf '%s\n' "$*" >> "${SYSTEMCTL_LOG}"
exit 0
EOF
	chmod +x "${STUB_BIN}/systemctl"

	cat >"${STUB_BIN}/rpm" <<'EOF'
#!/usr/bin/bash
echo "44"
EOF
	chmod +x "${STUB_BIN}/rpm"
}

teardown() {
	rm -rf "${TEST_ROOT}"
}

@test "30-desktop-scroll-dms: sandbox rewrite left no writes to /ctx or host wayland-sessions" {
	run grep -nE '(^|[^-[:alnum:]])/ctx/|/usr/share/wayland-sessions' "${SCRIPT}"
	# Only the SANDBOX-prefixed wayland-sessions path may remain; /ctx must not.
	! grep -qE '(^|[^-[:alnum:]])/ctx/' "${SCRIPT}"
	! grep -qE '"/usr/share/wayland-sessions' "${SCRIPT}"
}

@test "30-desktop-scroll-dms: installs base Wayland packages, ScrollWM, Terra Mesa, RPM Fusion codecs, and DMS suite" {
	run bash "${SCRIPT}"
	[ "$status" -eq 0 ]

	mapfile -t calls <"${DNF5_LOG}"
	[ "${#calls[@]}" -eq 14 ]
	[[ "${calls[0]}" == install\ -y\ *pipewire*foot*nautilus*greetd* ]]
	[[ "${calls[1]}" == *"--repofrompath terra,https://repos.fyralabs.com/terra44 terra-release terra-release-mesa"* ]]
	[ "${calls[2]}" = "config-manager setopt terra*.enabled=0" ]
	[ "${calls[3]}" = "install -y --enablerepo=terra scroll" ]
	[ "${calls[4]}" = "install -y --enablerepo=terra-mesa mesa-va-drivers mesa-dri-drivers mesa-vulkan-drivers" ]
	[ "${calls[5]}" = "distro-sync -y --enablerepo=terra-mesa mesa-*" ]
	[ "${calls[6]}" = "install -y https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-44.noarch.rpm" ]
	[ "${calls[7]}" = "config-manager setopt rpmfusion*.enabled=0" ]
	[ "${calls[8]}" = "install -y --enablerepo=rpmfusion-free,rpmfusion-free-updates --allowerasing ffmpeg gstreamer1-plugins-bad-freeworld gstreamer1-plugins-ugly" ]
	[ "${calls[9]}" = "-y copr enable duxlabs/dms" ]
	[ "${calls[10]}" = "-y copr disable duxlabs/dms" ]
	[ "${calls[11]}" = "-y copr enable duxlabs/dux-repo" ]
	[ "${calls[12]}" = "-y copr disable duxlabs/dux-repo" ]
	[ "${calls[13]}" = "-y install --enablerepo=copr:copr.fedorainfracloud.org:duxlabs:dms,copr:copr.fedorainfracloud.org:duxlabs:dux-repo dms dux-greeter quickshell dux-gop dux-search matugen material-symbols-fonts" ]
}

@test "30-desktop-scroll-dms: writes scroll.desktop with DesktopNames when absent" {
	run bash "${SCRIPT}"
	[ "$status" -eq 0 ]

	local desktop="${SANDBOX}/usr/share/wayland-sessions/scroll.desktop"
	[ -f "${desktop}" ]
	grep -q '^Exec=scroll$' "${desktop}"
	grep -q '^DesktopNames=scroll;wlroots$' "${desktop}"
}

@test "30-desktop-scroll-dms: appends DesktopNames when packaged scroll.desktop omits it" {
	local desktop="${SANDBOX}/usr/share/wayland-sessions/scroll.desktop"
	printf '[Desktop Entry]\nName=Scroll\nExec=scroll\nType=Application\n' >"${desktop}"

	run bash "${SCRIPT}"
	[ "$status" -eq 0 ]

	grep -q '^DesktopNames=scroll;wlroots$' "${desktop}"
}

@test "30-desktop-scroll-dms: enables greetd, graphical target, and user pipewire units" {
	run bash "${SCRIPT}"
	[ "$status" -eq 0 ]

	mapfile -t calls <"${SYSTEMCTL_LOG}"
	[ "${calls[0]}" = "set-default graphical.target" ]
	[ "${calls[1]}" = "enable greetd.service" ]
	[ "${calls[2]}" = "enable bluetooth.service" ]
	[ "${calls[3]}" = "enable tuned-ppd.service" ]
	[ "${calls[4]}" = "--global enable pipewire.socket" ]
	[ "${calls[5]}" = "--global enable pipewire-pulse.socket" ]
	[ "${calls[6]}" = "--global enable wireplumber.service" ]
}

@test "30-desktop-scroll-dms: restores default glob behaviour before finishing" {
	cat >>"${SCRIPT}" <<'EOF'
shopt -q nullglob || echo "NULLGLOB_OFF"
EOF
	run bash "${SCRIPT}"
	[ "$status" -eq 0 ]
	[[ "$output" == *"NULLGLOB_OFF"* ]]
}
