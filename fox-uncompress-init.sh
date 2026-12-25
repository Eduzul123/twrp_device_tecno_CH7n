#!/usr/bin/env bash
set -euo pipefail

RAMDISK_DIR="${1:-}"
CALLBACK_STAGE="${2:-}"

# Only modify the recovery ramdisk, not the temporary installer ZIP.
[[ "${CALLBACK_STAGE}" == "--first-call" ]] || exit 0
[[ -d "${RAMDISK_DIR}" ]] || exit 0

declare -A checked_paths=()
for candidate in "${RAMDISK_DIR}/init" "${RAMDISK_DIR}/sbin/init" "${RAMDISK_DIR}/system/bin/init"; do
    [[ -f "${candidate}" ]] || continue

    resolved="$(readlink -f "${candidate}")"
    [[ -n "${resolved}" && -f "${resolved}" ]] || continue
    [[ -z "${checked_paths[${resolved}]+x}" ]] || continue
    checked_paths["${resolved}"]=1

    if ! command -v upx >/dev/null 2>&1; then
        echo "ERROR: UPX is unavailable; cannot verify init." >&2
        exit 1
    fi

    if upx -t "${resolved}" >/dev/null 2>&1; then
        echo "Uncompressing init only: ${resolved}"
        upx -d "${resolved}"
    else
        echo "init is not UPX-compressed: ${resolved}"
    fi
done
