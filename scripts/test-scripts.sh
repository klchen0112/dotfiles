#!/usr/bin/env bash
# Offline mock test suite for destructive disk scripts and hermesEnvAfterSops contract.
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf -- "$TMP_ROOT"' EXIT

PASS_COUNT=0
FAIL_COUNT=0

pass() {
  PASS_COUNT=$((PASS_COUNT + 1))
  printf 'PASS: %s\n' "$1"
}

fail() {
  FAIL_COUNT=$((FAIL_COUNT + 1))
  printf 'FAIL: %s\n' "$1" >&2
}

make_mock_bin() {
  local bin_dir="$1"
  mkdir -p "$bin_dir"

  cat > "$bin_dir/sudo" <<'EOF'
#!/usr/bin/env bash
exec "$@"
EOF

  cat > "$bin_dir/id" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "-u" ]]; then
  printf '%s\n' "${MOCK_UID:-0}"
  exit 0
fi
exec /usr/bin/env id "$@"
EOF

  cat > "$bin_dir/lsblk" <<'EOF'
#!/usr/bin/env bash
cols=""
for ((i = 1; i <= $#; i++)); do
  if [[ "${!i}" == "-o" || "${!i}" == -*o ]]; then
    j=$((i + 1))
    cols="${!j:-}"
    break
  fi
done

case "$cols" in
  TYPE)
    printf '%s\n' "${MOCK_LSBLK_TYPE:-disk}"
    ;;
  MOUNTPOINTS|MOUNTPOINT)
    if [[ -n "${MOCK_LSBLK_MOUNTPOINTS:-}" ]]; then
      printf '%s\n' "$MOCK_LSBLK_MOUNTPOINTS"
    fi
    ;;
  MODEL,SIZE,TRAN)
    printf '%s\n' "${MOCK_LSBLK_INFO:-MockUSB 16G usb}"
    ;;
  SIZE)
    printf '%s\n' "${MOCK_LSBLK_SIZE:-16G}"
    ;;
  NAME,MOUNTPOINT)
    if [[ -n "${MOCK_LSBLK_NAME_MP:-}" ]]; then
      printf '%s\n' "$MOCK_LSBLK_NAME_MP"
    fi
    ;;
  *)
    ;;
esac
EOF

  cat > "$bin_dir/umount" <<'EOF'
#!/usr/bin/env bash
printf 'umount %s\n' "$*" >> "${MOCK_LOG_DIR}/calls.log"
exit "${MOCK_UMOUNT_EXIT:-0}"
EOF

  cat > "$bin_dir/dd" <<'EOF'
#!/usr/bin/env bash
printf 'dd %s\n' "$*" >> "${MOCK_LOG_DIR}/calls.log"
: > "${MOCK_LOG_DIR}/dd_called"
if [[ "${MOCK_DD_PASSTHROUGH:-0}" == "1" ]]; then
  exec "${MOCK_REAL_DD:?MOCK_REAL_DD not set}" "$@"
fi
exit "${MOCK_DD_EXIT:-0}"
EOF

  cat > "$bin_dir/sync" <<'EOF'
#!/usr/bin/env bash
printf 'sync\n' >> "${MOCK_LOG_DIR}/calls.log"
EOF

  cat > "$bin_dir/mountpoint" <<'EOF'
#!/usr/bin/env bash
target="${*: -1}"
case ":${MOCK_MOUNTED_PATHS:-}:" in
  *":${target}:"*) exit 0 ;;
  *) exit 1 ;;
esac
EOF

  cat > "$bin_dir/findmnt" <<'EOF'
#!/usr/bin/env bash
cols=""
for ((i = 1; i <= $#; i++)); do
  if [[ "${!i}" == "-o" || "${!i}" == -*o ]]; then
    j=$((i + 1))
    cols="${!j:-}"
    break
  fi
done
target="${*: -1}"

if [[ "$target" == "${MOCK_TOP_PATH:-}" ]]; then
  case "$cols" in
    FSTYPE) printf '%s\n' "${MOCK_TOP_FSTYPE:-btrfs}" ;;
    SOURCE) printf '%s\n' "${MOCK_TOP_SOURCE:-/dev/mock}" ;;
    OPTIONS) printf '%s\n' "${MOCK_TOP_OPTS:-rw,relatime,subvolid=5}" ;;
    *) printf '%s\n' "${MOCK_TOP_SOURCE:-/dev/mock}" ;;
  esac
else
  case "$cols" in
    SOURCE,OPTIONS) printf '%s %s\n' "${MOCK_MNT_SOURCE:-/dev/mock}" "${MOCK_MNT_OPTS:-rw,noatime,nodatacow}" ;;
    OPTIONS) printf '%s\n' "${MOCK_MNT_OPTS:-rw,noatime,nodatacow}" ;;
    SOURCE,TARGET,FSTYPE,OPTIONS) printf '%s %s btrfs %s\n' "${MOCK_MNT_SOURCE:-/dev/mock}" "$target" "${MOCK_MNT_OPTS:-rw,noatime,nodatacow}" ;;
    *) ;;
  esac
fi
EOF

  cat > "$bin_dir/mount" <<'EOF'
#!/usr/bin/env bash
printf 'mount %s\n' "$*" >> "${MOCK_LOG_DIR}/calls.log"
EOF

  cat > "$bin_dir/btrfs" <<'EOF'
#!/usr/bin/env bash
printf 'btrfs %s\n' "$*" >> "${MOCK_LOG_DIR}/calls.log"
case "${1:-} ${2:-}" in
  "subvolume show")
    exit "${MOCK_BTRFS_SHOW_EXIT:-0}"
    ;;
  "property get")
    printf 'compression=none\n'
    ;;
  *)
    ;;
esac
EOF

  chmod +x "$bin_dir"/*
}

MOCK_BIN="$TMP_ROOT/mock-bin"
make_mock_bin "$MOCK_BIN"

setup_iso_workdir() {
  local workdir="$1"
  mkdir -p "$workdir/result/iso" "$workdir/logs"
  : > "$workdir/result/iso/nixos-test.iso"
  : > "$workdir/mock-disk"
  ln -sfn "$workdir/mock-disk" "$workdir/mock-disk-link"
}

run_iso_burn_tests() {
  local iso_script="$REPO_ROOT/scripts/iso-burn.sh"

  # 1. Partition target rejected
  local w1="$TMP_ROOT/iso-1"
  setup_iso_workdir "$w1"
  local out1=""
  if out1="$(cd "$w1" && PATH="$MOCK_BIN:$PATH" MOCK_LOG_DIR="$w1/logs" \
      MOCK_LSBLK_TYPE="part" ISO_BURN_ALLOW_MOCK_BLOCK=1 ISO_BURN_CONFIRM=yes \
      bash "$iso_script" "$w1/mock-disk" 2>&1)"; then
    fail "iso-burn: partition target should fail"
  elif [[ "$out1" == *"refusing non-disk target"* && ! -e "$w1/logs/dd_called" ]]; then
    pass "iso-burn: rejects partition target without calling dd"
  else
    fail "iso-burn: unexpected output for partition target: $out1"
  fi

  # 2. Protected system mountpoint rejected (/, /nix, /persist)
  local w2="$TMP_ROOT/iso-2"
  setup_iso_workdir "$w2"
  local out2=""
  if out2="$(cd "$w2" && PATH="$MOCK_BIN:$PATH" MOCK_LOG_DIR="$w2/logs" \
      MOCK_LSBLK_TYPE="disk" MOCK_LSBLK_MOUNTPOINTS=$'/\n/nix\n/persist' \
      ISO_BURN_ALLOW_MOCK_BLOCK=1 ISO_BURN_CONFIRM=yes \
      bash "$iso_script" "$w2/mock-disk" 2>&1)"; then
    fail "iso-burn: system disk should fail"
  elif [[ "$out2" == *"protected mountpoint"* && ! -e "$w2/logs/dd_called" ]]; then
    pass "iso-burn: rejects system disk mountpoints without calling dd"
  else
    fail "iso-burn: unexpected output for system disk: $out2"
  fi

  # 3. Busy umount failure aborts before dd
  local w3="$TMP_ROOT/iso-3"
  setup_iso_workdir "$w3"
  local out3=""
  if out3="$(cd "$w3" && PATH="$MOCK_BIN:$PATH" MOCK_LOG_DIR="$w3/logs" \
      MOCK_LSBLK_TYPE="disk" MOCK_LSBLK_MOUNTPOINTS="/run/media/usb" \
      MOCK_LSBLK_NAME_MP="/dev/mockusb1 /run/media/usb" MOCK_UMOUNT_EXIT=1 \
      ISO_BURN_ALLOW_MOCK_BLOCK=1 ISO_BURN_CONFIRM=yes \
      bash "$iso_script" "$w3/mock-disk" 2>&1)"; then
    fail "iso-burn: umount failure should abort"
  elif [[ "$out3" == *"failed to unmount"* && ! -e "$w3/logs/dd_called" ]]; then
    pass "iso-burn: aborts before dd when umount fails"
  else
    fail "iso-burn: unexpected output on umount failure: $out3"
  fi

  # 4. Normal removable disk unmounts partition and runs dd + sync
  local w4="$TMP_ROOT/iso-4"
  setup_iso_workdir "$w4"
  local out4=""
  if out4="$(cd "$w4" && PATH="$MOCK_BIN:$PATH" MOCK_LOG_DIR="$w4/logs" \
      MOCK_LSBLK_TYPE="disk" MOCK_LSBLK_MOUNTPOINTS="/run/media/usb" \
      MOCK_LSBLK_NAME_MP="/dev/mockusb1 /run/media/usb" MOCK_UMOUNT_EXIT=0 \
      ISO_BURN_ALLOW_MOCK_BLOCK=1 ISO_BURN_CONFIRM=yes \
      bash "$iso_script" "$w4/mock-disk-link" 2>&1)"; then
    local real_mock
    real_mock="$(readlink -f -- "$w4/mock-disk")"
    if grep -q "umount /dev/mockusb1" "$w4/logs/calls.log" \
        && grep -q "dd if=result/iso/nixos-test.iso of=${real_mock} " "$w4/logs/calls.log" \
        && grep -q "^sync$" "$w4/logs/calls.log"; then
      pass "iso-burn: unmounts child partition and writes canonical target"
    else
      fail "iso-burn: missing expected calls in log: $(cat "$w4/logs/calls.log")"
    fi
  else
    fail "iso-burn: normal flow failed unexpectedly: $out4"
  fi
}

run_create_subvolumes_tests() {
  local sub_script="$REPO_ROOT/scripts/create-subvolumes.sh"

  # 1. Missing or non-block device rejected when ALLOW_FILE_DEV=0
  local c1="$TMP_ROOT/sub-1"
  mkdir -p "$c1/logs"
  : > "$c1/not-a-block"
  local out1a="" out1b="" rc1a=0 rc1b=0
  out1a="$(PATH="$MOCK_BIN:$PATH" MOCK_UID=0 MOCK_LOG_DIR="$c1/logs" \
    DEV="$c1/missing" TOP="$c1/top" DRY_RUN=0 ALLOW_FILE_DEV=0 \
    bash "$sub_script" 2>&1)" || rc1a=$?
  out1b="$(PATH="$MOCK_BIN:$PATH" MOCK_UID=0 MOCK_LOG_DIR="$c1/logs" \
    DEV="$c1/not-a-block" TOP="$c1/top" DRY_RUN=0 ALLOW_FILE_DEV=0 \
    bash "$sub_script" 2>&1)" || rc1b=$?
  if [[ "$rc1a" -ne 0 && "$rc1b" -ne 0 && "$out1a" == *"找不到设备"* && "$out1b" == *"不是块设备"* ]]; then
    pass "create-subvolumes: rejects missing and non-block DEV"
  else
    fail "create-subvolumes: bad DEV check failed (rc1a=$rc1a rc1b=$rc1b out1b=$out1b)"
  fi

  # 2. Existing TOP mount without subvolid=5 rejected (including subvolid=50 trap)
  local c2="$TMP_ROOT/sub-2"
  mkdir -p "$c2/logs" "$c2/top"
  : > "$c2/dev"
  local real_c2_dev
  real_c2_dev="$(readlink -f -- "$c2/dev")"
  local out2=""
  if out2="$(PATH="$MOCK_BIN:$PATH" MOCK_UID=0 MOCK_LOG_DIR="$c2/logs" \
      DEV="$c2/dev" TOP="$c2/top" DRY_RUN=0 ALLOW_FILE_DEV=1 \
      MOCK_MOUNTED_PATHS="$c2/top" MOCK_TOP_PATH="$c2/top" \
      MOCK_TOP_FSTYPE="btrfs" MOCK_TOP_SOURCE="${real_c2_dev}[/@]" \
      MOCK_TOP_OPTS="rw,relatime,subvolid=50,subvol=/@" \
      bash "$sub_script" 2>&1)"; then
    fail "create-subvolumes: should reject subvolid!=5 mount"
  elif [[ "$out2" == *"缺少 subvolid=5"* && ! -e "$c2/logs/calls.log" ]]; then
    pass "create-subvolumes: rejects mounted TOP lacking subvolid=5"
  else
    fail "create-subvolumes: unexpected output for missing subvolid=5: $out2"
  fi

  # 3. DRY_RUN=1 performs zero filesystem writes
  local c3="$TMP_ROOT/sub-3"
  mkdir -p "$c3/logs"
  : > "$c3/dev"
  local sub3_patched="$c3/create-subvolumes-dry.sh"
  sed "s|/var/lib/docker|${c3}/absent-docker|g" "$sub_script" > "$sub3_patched"
  local out3=""
  if out3="$(PATH="$MOCK_BIN:$PATH" MOCK_UID=1000 MOCK_LOG_DIR="$c3/logs" \
      MOCK_BTRFS_SHOW_EXIT=1 DEV="$c3/dev" TOP="$c3/absent-top" DRY_RUN=1 ALLOW_FILE_DEV=1 \
      bash "$sub3_patched" 2>&1)"; then
    if [[ ! -d "$c3/absent-top" && ! -d "$c3/absent-docker" ]] \
        && ! grep -Eq '^(mount|btrfs subvolume create) ' "$c3/logs/calls.log" \
        && [[ "$out3" == *"[dry-run] mount -t btrfs -o subvolid=5"* ]]; then
      pass "create-subvolumes: DRY_RUN=1 performs zero filesystem writes"
    else
      fail "create-subvolumes: DRY_RUN=1 leaked writes or missed output: $out3"
    fi
  else
    fail "create-subvolumes: DRY_RUN=1 exited non-zero: $out3"
  fi

  # 4. Idempotent rerun uses mounted TOP/subvol, runs compression check with mktemp, cleans up temp file
  local c4="$TMP_ROOT/sub-4"
  local docker_mnt="$c4/var_lib_docker"
  mkdir -p "$c4/logs" "$c4/top" "$docker_mnt"
  : > "$c4/dev"
  local real_c4_dev real_dd sub_patched out4 leftover
  real_c4_dev="$(readlink -f -- "$c4/dev")"
  real_dd="$(command -v dd)"
  sub_patched="$c4/create-subvolumes-test.sh"
  sed "s|/var/lib/docker|${docker_mnt}|g" "$sub_script" > "$sub_patched"
  if out4="$(PATH="$MOCK_BIN:$PATH" MOCK_UID=0 MOCK_LOG_DIR="$c4/logs" \
      DEV="$c4/dev" TOP="$c4/top" DRY_RUN=0 ALLOW_FILE_DEV=1 \
      MOCK_MOUNTED_PATHS="${c4}/top:${docker_mnt}" \
      MOCK_TOP_PATH="$c4/top" MOCK_TOP_FSTYPE="btrfs" \
      MOCK_TOP_SOURCE="${real_c4_dev}[/]" MOCK_TOP_OPTS="rw,relatime,subvolid=5" \
      MOCK_BTRFS_SHOW_EXIT=0 \
      MOCK_DD_PASSTHROUGH=1 MOCK_REAL_DD="$real_dd" \
      MOCK_MNT_SOURCE="${real_c4_dev}[/docker]" MOCK_MNT_OPTS="rw,noatime,nodatacow,subvol=/docker" \
      bash "$sub_patched" 2>&1)"; then
    leftover="$(find "$docker_mnt" -maxdepth 1 -name '.subvol-compression-test*' -print)"
    if [[ -z "$leftover" && "$out4" == *"子卷已存在，跳过创建"* && "$out4" == *"已挂载，保留现状"* && "$out4" == *"apparent 8.0M"* ]]; then
      pass "create-subvolumes: idempotent rerun validates subvolid=5 and cleans up mktemp probe"
    else
      fail "create-subvolumes: idempotent rerun mismatch (leftover='$leftover'): $out4"
    fi
  else
    fail "create-subvolumes: idempotent rerun failed: $out4"
  fi
}

run_hermes_env_tests() {
  local hermes_nix="$REPO_ROOT/modules/llm/agents/hermes-agent.nix"

  # 1. Static contract check against modules/llm/agents/hermes-agent.nix
  if grep -Fq 'home.activation.hermesEnvAfterSops' "$hermes_nix" \
      && grep -Fq "run \${writeHermesEnv}" "$hermes_nix" \
      && grep -Fq "chmod 0600 -- \"\$tmpFile\"" "$hermes_nix" \
      && grep -Fq "mv -f -- \"\$tmpFile\" \"\$dest\"" "$hermes_nix"; then
    pass "hermesEnvAfterSops: atomic writeHermesEnv + HM run wrapper contract present"
  else
    fail "hermesEnvAfterSops: missing expected activation contract in $hermes_nix"
    return
  fi

  local hroot="$TMP_ROOT/hermes"
  mkdir -p "$hroot/home"
  local env_base="$hroot/env-base"
  printf 'BASE_KEY=from-nix\n' > "$env_base"
  local dest="$hroot/home/.env"
  printf 'OLD_SECRET=keep-me\n' > "$dest"
  chmod 0600 "$dest"

  cat > "$hroot/write-hermes-env.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
umask 077

dest="$1"
env_base="$2"
shift 2

mkdir -p -- "$(dirname "$dest")"
tmpFile=$(mktemp "$(dirname "$dest")/.env.XXXXXX")
trap 'rm -f -- "$tmpFile"' EXIT

cp -- "$env_base" "$tmpFile"
for f in "$@"; do
  if [ -r "$f" ]; then
    printf '\n' >> "$tmpFile"
    cat -- "$f" >> "$tmpFile"
  else
    echo "hermes-agent: WARNING cannot read environmentFile $f" >&2
  fi
done

if [[ "${MOCK_FAIL_BEFORE_MV:-0}" == "1" ]]; then
  exit 1
fi

chmod 0600 -- "$tmpFile"
mv -f -- "$tmpFile" "$dest"
EOF
  chmod +x "$hroot/write-hermes-env.sh"

  hm_run() {
    if [[ "${DRY_RUN:-0}" == "1" ]]; then
      echo "Dry run: $*"
      return 0
    fi
    "$@"
  }

  # 2. DRY_RUN=1 preserves pre-existing .env untouched
  DRY_RUN=1 hm_run "$hroot/write-hermes-env.sh" "$dest" "$env_base" >/dev/null
  if [[ "$(cat "$dest")" == "OLD_SECRET=keep-me" ]]; then
    pass "hermesEnvAfterSops: dry-run preserves existing .env untouched"
  else
    fail "hermesEnvAfterSops: dry-run modified .env"
  fi

  # 3. Idempotent write + mode 0600 + warning on missing file + atomic preservation on pre-mv failure
  local sops_secret="$hroot/sops-secret"
  printf 'TELEGRAM_TOKEN=abc123\n' > "$sops_secret"
  local stderr_out=""
  stderr_out="$(DRY_RUN=0 hm_run "$hroot/write-hermes-env.sh" "$dest" "$env_base" "$sops_secret" "$hroot/missing-secret" 2>&1 >/dev/null)"
  local perm leftovers
  perm="$(stat -c '%a' "$dest")"
  leftovers="$(find "$hroot/home" -maxdepth 1 -name '.env.*' -print)"

  local rc_fail=0
  MOCK_FAIL_BEFORE_MV=1 DRY_RUN=0 hm_run "$hroot/write-hermes-env.sh" "$dest" "$env_base" "$sops_secret" 2>/dev/null || rc_fail=$?

  if [[ "$perm" == "600" && -z "$leftovers" ]] \
      && grep -q '^BASE_KEY=from-nix$' "$dest" \
      && grep -q '^TELEGRAM_TOKEN=abc123$' "$dest" \
      && [[ "$stderr_out" == *"WARNING cannot read environmentFile"* ]] \
      && [[ "$rc_fail" -ne 0 ]] \
      && grep -q '^TELEGRAM_TOKEN=abc123$' "$dest"; then
    pass "hermesEnvAfterSops: idempotent 0600 atomic write, missing-file warning, and failure rollback"
  else
    fail "hermesEnvAfterSops: write/perm/rollback contract failed (perm=$perm rc_fail=$rc_fail)"
  fi
}

run_iso_burn_tests
run_create_subvolumes_tests
run_hermes_env_tests

printf '\nSummary: %d passed, %d failed\n' "$PASS_COUNT" "$FAIL_COUNT"
(( FAIL_COUNT == 0 ))
