#!/usr/bin/env bash
set -euo pipefail

RAMDISK_DIR="${1:-}"
CALLBACK_STAGE="${2:-}"
DEVICE_TREE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

find_upx() {
    local dir="$DEVICE_TREE_DIR"
    while :; do
        if [[ -x "$dir/vendor/recovery/tools/upx" ]]; then
            printf '%s\n' "$dir/vendor/recovery/tools/upx"
            return 0
        fi
        [[ "$dir" == "/" ]] && break
        dir="$(dirname "$dir")"
    done

    if [[ -x "$PWD/vendor/recovery/tools/upx" ]]; then
        printf '%s\n' "$PWD/vendor/recovery/tools/upx"
        return 0
    fi
    return 1
}

restore_upx() {
    local upx_path="$1"
    local backup_path="${upx_path}.fox-original"
    local target_path="${upx_path}.fox-init-target"

    if [[ -f "$backup_path" ]]; then
        mv -f "$backup_path" "$upx_path"
        rm -f "$target_path"
        echo "[FOX] Restored original UPX executable."
    else
        echo "[FOX] No UPX backup found; nothing to restore."
    fi
}

case "$CALLBACK_STAGE" in
    --first-call)
        [[ -d "$RAMDISK_DIR" ]] || {
            echo "[FOX] ERROR: Invalid recovery ramdisk directory: $RAMDISK_DIR" >&2
            exit 1
        }

        init_file="$RAMDISK_DIR/system/bin/init"
        [[ -f "$init_file" ]] || {
            echo "[FOX] ERROR: Expected ramdisk file not found: $init_file" >&2
            exit 1
        }
        init_file="$(readlink -f "$init_file")"
        [[ -n "$init_file" && -f "$init_file" ]] || {
            echo "[FOX] ERROR: Cannot resolve system/bin/init." >&2
            exit 1
        }

        upx_path="$(find_upx)" || {
            echo "[FOX] ERROR: Cannot locate vendor/recovery/tools/upx." >&2
            exit 1
        }
        backup_path="${upx_path}.fox-original"
        target_path="${upx_path}.fox-init-target"

        if [[ -f "$backup_path" ]]; then
            if grep -q 'FOX_UPX_INIT_EXCLUSION' "$upx_path" 2>/dev/null; then
                printf '%s\\n' "$init_file" > "$target_path.tmp"
                mv -f "$target_path.tmp" "$target_path"
                echo "[FOX] Existing UPX wrapper updated for this recovery ramdisk."
                exit 0
            fi
            echo "[FOX] ERROR: A stale UPX backup exists; refusing to overwrite it." >&2
            exit 1
        fi

        printf '%s\\n' "$init_file" > "$target_path.tmp"
        mv -f "$target_path.tmp" "$target_path"

        mv "$upx_path" "$backup_path"

        wrapper_tmp="${upx_path}.fox-wrapper"
        cat > "$wrapper_tmp" <<'WRAPPER'
#!/usr/bin/env bash
# FOX_UPX_INIT_EXCLUSION
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ORIGINAL_UPX="${SCRIPT_DIR}/upx.fox-original"
TARGET_FILE="$(cat "${SCRIPT_DIR}/upx.fox-init-target")"
for arg in "$@"; do
    [[ "$arg" == -* || ! -f "$arg" ]] && continue
    candidate="$(readlink -f "$arg" 2>/dev/null || true)"
    if [[ -n "$candidate" && "$candidate" == "$TARGET_FILE" ]]; then
        echo "[FOX] Skipping UPX for system/bin/init"
        exit 0
    fi
done
exec "$ORIGINAL_UPX" "$@"
WRAPPER
        chmod 0755 "$wrapper_tmp"
        mv "$wrapper_tmp" "$upx_path"
        echo "[FOX] Installed UPX wrapper; only system/bin/init will be excluded."
        ;;

    --last-call)
        upx_path="$(find_upx)" || {
            echo "[FOX] ERROR: Cannot locate vendor/recovery/tools/upx for restoration." >&2
            exit 1
        }
        restore_upx "$upx_path"
        ;;

    *)
        exit 0
        ;;
esac
