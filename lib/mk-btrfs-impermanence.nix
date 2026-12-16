# Parameterized NixOS module builder for Btrfs + Impermanence + Disko root rollback.
#
# Parameters:
# - inputs: Flake inputs (uses `inputs.impermanence`).
# - device: Target block device path for `disko.devices.disk.main` (default "/dev/nvme0n1").
# - swapSize: Size string for the `/.swapvol/swapfile` swap subvolume (default "32G").
# - extraSubvolumes: Additional Btrfs subvolumes merged into `root.subvolumes`.
#   Invariant: top-level keys in `extraSubvolumes` are also ensured to exist on boot
#   during initrd `@root` rollback so their systemd `.mount` units never fail.
# - keepDays: Retention window (in days) for archived `old_roots/*` snapshots (default 30).
# - recursiveDelete / duplicateOuterSwap: Transitional Commit-3A equivalence flags.
{
  inputs,
  device ? "/dev/nvme0n1",
  swapSize ? "32G",
  extraSubvolumes ? { },
  keepDays ? 30,
  recursiveDelete ? true,
  duplicateOuterSwap ? true,
}:
{ lib, ... }:
let
  dev = "/dev/disk/by-partlabel/disk-main-root";
  root_subvol = "@root";
  mount_p = "/mnt";
  old_roots = "old_roots";
  ensureExtraSubvolumes = lib.concatMapStringsSep "\n" (sv: ''
    if [ ! -e "${mount_p}/${sv}" ]; then
      echo ">>> [Rollback] create ${sv} subvolume"
      btrfs subvolume create "${mount_p}/${sv}"
    fi
  '') (builtins.attrNames extraSubvolumes);
in
{
  imports = [
    inputs.impermanence.nixosModules.impermanence
  ];

  # --- 1. 开机自动清空 root（btrfs 滚动） ---
  # 参考 impermanence README 的 BTRFS subvolumes 方案；
  # 26.11 默认 systemd initrd，故用 boot.initrd.systemd.services 实现。
  boot.initrd.supportedFilesystems = [ "btrfs" ];
  boot.initrd.systemd.services.my-btrfs-backup = {
    description = "Rollback BTRFS root subvolume to a pristine state";
    wantedBy = [ "initrd.target" ];
    before = [ "sysroot.mount" ];
    unitConfig.DefaultDependencies = false;
    serviceConfig.Type = "oneshot";
    script = ''
      set -eu
      # 等待根分区设备就绪（最多约 30 秒）
      i=0
      while [ ! -e ${dev} ] && [ "$i" -lt 60 ]; do
        sleep 0.5
        i=$((i + 1))
      done

      mkdir -p ${mount_p}
      mount -t btrfs ${dev} ${mount_p}

      if [ -e "${mount_p}/${root_subvol}" ]; then
        timestamp=$(date "+%Y-%m-%d_%H:%M:%S")
        mkdir -p ${mount_p}/${old_roots}
        echo ">>> [Rollback] snapshot current / to ${old_roots}/$timestamp"
        btrfs subvolume snapshot -r ${mount_p}/${root_subvol} ${mount_p}/${old_roots}/$timestamp
        echo ">>> [Rollback] delete old root subvolume"
        btrfs subvolume delete ${lib.optionalString recursiveDelete "-R "}${mount_p}/${root_subvol}
      fi

      echo ">>> [Rollback] create fresh root subvolume"
      btrfs subvolume create ${mount_p}/${root_subvol}

      ${ensureExtraSubvolumes}

      # 递归删除旧快照（防止嵌套子卷残留），保留最近 ${toString keepDays} 天
      delete_subvolume_recursively() {
          local sv="$1"
          local child
          for child in $(btrfs subvolume list -o "$sv" | cut -f 9- -d ' '); do
              delete_subvolume_recursively "${mount_p}/$child"
          done
          btrfs subvolume delete "$sv"
      }
      if [ -d "${mount_p}/${old_roots}" ]; then
        for snap in $(find ${mount_p}/${old_roots} -maxdepth 1 -mindepth 1 -mtime +${toString keepDays}); do
          delete_subvolume_recursively "$snap"
        done
      fi

      umount ${mount_p}
    '';
  };

  # --- 2. impermanence：控制哪些目录持久化 ---
  # /persist 需要在 initrd 阶段就挂载（impermanence 模块的断言要求）
  fileSystems."/persist".neededForBoot = true;

  environment.persistence."/persist" = {
    hideMounts = true;
    directories = [
      "/var/log"
      "/var/lib/bluetooth"
      "/var/lib/nixos" # 用户/组 uid/gid 分配记录
      "/var/lib/systemd/coredump"
      "/var/lib/flatpak"
      "/etc/NetworkManager/system-connections"
      "/etc/ssh" # ssh host key + sops age key
      "/root"
    ];
    files = [
      "/etc/machine-id"
    ];
  };

  # --- 3. disko 磁盘布局 ---
  disko.devices.disk.main = {
    inherit device;
    type = "disk";
    content = {
      type = "gpt";
      partitions = {
        boot = {
          size = "1M";
          type = "EF02";
        };
        ESP = {
          priority = 1;
          name = "ESP";
          start = "1M";
          end = "512M";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = [ "umask=0077" ];
          };
        };
        root = {
          size = "100%";
          content = {
            type = "btrfs";
            extraArgs = [ "-f" ]; # Override existing partition
            subvolumes = {
              "@root" = {
                mountpoint = "/";
                mountOptions = [
                  "compress=zstd"
                  "noatime"
                ];
              };
              "persist" = {
                mountpoint = "/persist";
                mountOptions = [
                  "compress=zstd"
                  "noatime"
                ];
              };
              "nix" = {
                mountpoint = "/nix";
                mountOptions = [
                  "compress=zstd"
                  "noatime"
                ];
              };
              "home" = {
                mountpoint = "/home";
                mountOptions = [
                  "compress=zstd"
                  "noatime"
                ];
              };
              "/swap" = {
                mountpoint = "/.swapvol";
                swap.swapfile.size = swapSize;
              };
            }
            // extraSubvolumes;
            mountpoint = "/partition-root";
          }
          // lib.optionalAttrs duplicateOuterSwap {
            swap = {
              swapfile = {
                size = swapSize;
              };
            };
          };
        };
      };
    };
  };
}
