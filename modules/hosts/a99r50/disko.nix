{ inputs, ... }:
{
  # 注意：本机的 NixOS 盘是 ZHITAI TiPlus7100 4TB（disk-main-* partlabel 所在盘），
  # 现为 /dev/nvme0n1；/dev/nvme1n1 是 FIKWOT 2TB（Windows NTFS），别写错
  den.aspects.a99r50.nixos = import ../../../lib/mk-btrfs-impermanence.nix {
    inherit inputs;
    device = "/dev/nvme0n1";
    swapSize = "48G";
    extraSubvolumes = {
      # docker 数据卷：独立子卷、不压缩、关闭 CoW（nodatacow，镜像层少碎片），
      # 独立于 @root 所以不会被开机回滚清空
      docker = {
        mountpoint = "/var/lib/docker";
        mountOptions = [
          "noatime"
          "nodatacow"
        ];
      };
    };
  };
}
