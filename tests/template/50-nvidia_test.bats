#!/usr/bin/env bats
# Unit tests for build/50-nvidia.sh.
#
# Verifies syntax and that NVIDIA=0 (or unset) exits cleanly as a no-op without
# invoking dnf5 or skopeo.
#
# Run with: bats tests/template/50-nvidia_test.bats

SCRIPT_DIR="$(cd "$(dirname "${BATS_TEST_FILENAME}")" && pwd)"
NVIDIA_SRC="${SCRIPT_DIR}/../../build/50-nvidia.sh"

setup() {
	TEST_ROOT="${BATS_TEST_TMPDIR:-${BATS_TMPDIR}}/50-nvidia.${BATS_TEST_NUMBER:-0}.$$"
	STUB_BIN="${TEST_ROOT}/stub-bin"
	CALL_LOG="${TEST_ROOT}/calls.log"
	mkdir -p "${STUB_BIN}"

	for tool in dnf5 skopeo rpm; do
		cat >"${STUB_BIN}/${tool}" <<EOF
#!/usr/bin/bash
printf '%s %s\n' "${tool}" "\$*" >> "${CALL_LOG}"
exit 1
EOF
		chmod +x "${STUB_BIN}/${tool}"
	done

	export PATH="${STUB_BIN}:${PATH}"
	export CALL_LOG
}

teardown() {
	rm -rf "${TEST_ROOT}"
}

@test "50-nvidia: passes bash syntax check" {
	run bash -n "${NVIDIA_SRC}"
	[ "$status" -eq 0 ]
}

@test "50-nvidia: exits cleanly as a no-op when NVIDIA is unset or 0" {
	unset NVIDIA
	run bash "${NVIDIA_SRC}"
	[ "$status" -eq 0 ]
	[[ "$output" == *"skipping NVIDIA driver phase"* ]]
	[ ! -e "${CALL_LOG}" ]

	NVIDIA=0 run bash "${NVIDIA_SRC}"
	[ "$status" -eq 0 ]
	[[ "$output" == *"skipping NVIDIA driver phase"* ]]
	[ ! -e "${CALL_LOG}" ]
}

@test "50-nvidia: enforces cosign policy, supports floating fallback with kernel alignment, and rebuilds initramfs" {
	grep -qF '"/ctx/build/akmods-cosign.pub"' "${NVIDIA_SRC}"
	grep -qF 'AKMODS_FALLBACK_TAG="${AKMODS_FLAVOR}-${FEDORA_MAJOR}"' "${NVIDIA_SRC}"
	grep -qF '/tmp/kernel-rpms/kernel-core-${KERNEL_VERSION}.rpm' "${NVIDIA_SRC}"
	grep -qF 'dracut' "${NVIDIA_SRC}"
	grep -qF 'initramfs.img' "${NVIDIA_SRC}"
}
