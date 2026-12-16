{ inputs, ... }:
{
  den.aspects.a2700.nixos = import ../../../lib/mk-btrfs-impermanence.nix {
    inherit inputs;
    device = "/dev/nvme0n1";
    swapSize = "32G";
    recursiveDelete = false;
  };
}
