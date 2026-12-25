#!/usr/bin/bash
set -euo pipefail

###############################################################################
# COPR Helper Functions
###############################################################################
# These helper functions follow the @ublue-os/bluefin pattern for managing
# COPR repositories in a safe, isolated manner.
###############################################################################

copr_install_isolated() {
	local copr_name="$1"
	shift
	local packages=("$@")

	if [[ ${#packages[@]} -eq 0 ]]; then
		echo "ERROR: No packages specified for copr_install_isolated"
		return 1
	fi

	repo_id="copr:copr.fedorainfracloud.org:${copr_name//\//:}"

	echo "Installing ${packages[*]} from COPR $copr_name (isolated)"

	dnf5 -y copr enable "$copr_name"
	dnf5 -y copr disable "$copr_name"
	dnf5 -y install --enablerepo="$repo_id" "${packages[@]}"

	echo "Installed ${packages[*]} from $copr_name"
}

copr_install_isolated_multi() {
	local coprs_spec="${1:-}"
	shift || true
	local packages=("$@")

	local coprs=()
	if [[ -n "${coprs_spec}" ]]; then
		read -r -a coprs <<<"${coprs_spec}"
	fi

	if [[ ${#coprs[@]} -eq 0 ]]; then
		echo "ERROR: No COPRs specified for copr_install_isolated_multi"
		return 1
	fi

	if [[ ${#packages[@]} -eq 0 ]]; then
		echo "ERROR: No packages specified for copr_install_isolated_multi"
		return 1
	fi

	local repo_ids=()
	local copr
	for copr in "${coprs[@]}"; do
		repo_ids+=("copr:copr.fedorainfracloud.org:${copr//\//:}")
	done

	local enablerepo_arg
	enablerepo_arg="$(IFS=,; echo "${repo_ids[*]}")"

	echo "Installing ${packages[*]} from COPRs ${coprs[*]} (isolated)"

	for copr in "${coprs[@]}"; do
		dnf5 -y copr enable "${copr}"
		dnf5 -y copr disable "${copr}"
	done

	dnf5 -y install --enablerepo="${enablerepo_arg}" "${packages[@]}"

	echo "Installed ${packages[*]} from ${coprs[*]}"
}
