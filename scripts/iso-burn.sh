#!/usr/bin/env bash
set -euo pipefail

device=${1:-}
if [[ -z "$device" ]]; then
  echo "usage: iso-burn DEVICE" >&2
  exit 1
fi

shopt -s nullglob
isos=( result/iso/*.iso )
if (( ${#isos[@]} == 0 )); then
  echo "No ISO found in result/iso/. Build one first: just iso" >&2
  exit 1
fi

if (( ${#isos[@]} == 1 )); then
  iso=${isos[0]}
  echo "Using ISO: $iso"
else
  echo "Available ISOs in result/iso/:"
  for i in "${!isos[@]}"; do
    printf '%2d) %s\n' "$((i + 1))" "${isos[$i]}"
  done
  read -r -p "Select ISO [1-${#isos[@]}]: " n
  if ! [[ "$n" =~ ^[0-9]+$ ]] || (( n < 1 || n > ${#isos[@]} )); then
    echo "Invalid selection" >&2
    exit 1
  fi
  iso=${isos[$((n - 1))]}
fi

DRY_RUN="${DRY_RUN:-0}"
ISO_BURN_CONFIRM="${ISO_BURN_CONFIRM:-}"
ISO_BURN_ALLOW_MOCK_BLOCK="${ISO_BURN_ALLOW_MOCK_BLOCK:-0}"

if [[ ! -e "$device" ]]; then
  echo "error: $device does not exist" >&2
  exit 1
fi

real_device="$(readlink -f -- "$device")" || {
  echo "error: failed to resolve $device" >&2
  exit 1
}

if [[ ! -b "$real_device" ]]; then
  if [[ "$ISO_BURN_ALLOW_MOCK_BLOCK" == "1" && -f "$real_device" ]]; then
    :
  else
    echo "error: $device ($real_device) is not a block device" >&2
    exit 1
  fi
fi

dev_type="$(lsblk -dn -o TYPE "$real_device" 2>/dev/null | awk 'NR==1 { gsub(/[[:space:]]/, ""); print }')" || true
if [[ "$dev_type" != "disk" ]]; then
  echo "error: $device ($real_device) is type '${dev_type:-unknown}', refusing non-disk target (pass whole disk, not a partition)" >&2
  exit 1
fi

mountpoints="$(lsblk -nr -o MOUNTPOINTS "$real_device" 2>/dev/null || lsblk -nr -o MOUNTPOINT "$real_device" 2>/dev/null || true)"
while IFS= read -r mp; do
  [[ -z "$mp" ]] && continue
  case "$mp" in
    /|/boot|/boot/*|/nix|/nix/*|/persist|/persist/*|/home|/home/*|/partition-root|/partition-root/*|/.swapvol|"[SWAP]")
      echo "error: refusing to burn $real_device: protected mountpoint '$mp' is active on this disk" >&2
      exit 1
      ;;
  esac
done <<< "$mountpoints"

disk_info="$(lsblk -dn -o MODEL,SIZE,TRAN "$real_device" 2>/dev/null | head -n1 || true)"
size="$(lsblk -dn -o SIZE "$real_device" 2>/dev/null | head -n1 || echo '?')"
echo "ISO:  $iso"
echo "Disk: $device -> $real_device (${disk_info:-size=${size:-?}})"
if [[ "$ISO_BURN_CONFIRM" == "yes" ]]; then
  ans="yes"
else
  read -r -p "Type 'yes' to erase $real_device and write the ISO: " ans
fi
if [[ "$ans" != "yes" ]]; then
  echo "aborted" >&2
  exit 1
fi

mounted_devs=()
while read -r dev_path dev_mp _; do
  [[ -z "$dev_path" || -z "$dev_mp" ]] && continue
  mounted_devs+=("$dev_path")
done < <(lsblk -nr -p -o NAME,MOUNTPOINT "$real_device" 2>/dev/null || true)

for mdev in "${mounted_devs[@]}"; do
  if [[ "$DRY_RUN" == "1" ]]; then
    echo "[dry-run] sudo umount $mdev"
  else
    if ! sudo umount "$mdev"; then
      echo "error: failed to unmount $mdev; aborting before dd" >&2
      exit 1
    fi
  fi
done

if [[ "$DRY_RUN" == "1" ]]; then
  echo "[dry-run] sudo dd if=$iso of=$real_device bs=4M status=progress conv=fsync"
  echo "[dry-run] sync"
else
  sudo dd if="$iso" of="$real_device" bs=4M status=progress conv=fsync
  sync
fi
echo "Done."
