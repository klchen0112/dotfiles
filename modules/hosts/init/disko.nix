{ inputs, ... }:
{
  # init 专属的磁盘配置（disko 布局 + 滚动 + impermanence），不进入 initIso
  den.aspects.init-storage.nixos = import ../../../lib/mk-btrfs-impermanence.nix {
    inherit inputs;
    device = "/dev/nvme1n1";
    swapSize = "4G";
  };
}
