let
  machine = "i12400";
in
{ inputs, den, ... }:
{

  #   sshKey = [    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIO3hO4yhyrO8JHbP6yokAEbRDPb4FR/bhtoIb2rIBP5q root@i12r20"];
  den.hosts.x86_64-linux.${machine} = {
    users.klchen.includes = with den.aspects; [
      emacs-twist
      python
      # llm-deploy-rocm
      llm-agents
      pi
      skill
      org-wiki-mcp
      # 启用桌面：加入 linux-desktop-home
    ];
  };

  den.aspects.${machine} =
    { lib, ... }:
    {

      includes = with den.aspects; [
        font
        #k3s
        #k3s-node
        stylix
        nix
        nix-github-token
        sops
        nix-build-machines
        a99r50.nix-builder
        llm-pyroclast
        # 启用桌面：加入 niri
      ];
      nix-builder = {
        os = { ... }: {
          nix.buildMachines = [
            {
              hostName = "i12400.klchen.duckdns.org";
              sshKey = "/etc/ssh/ssh_host_ed25519_key";
              sshUser = "remotebuild";
              protocol = "ssh-ng";
              system = "x86_64-linux";
              supportedFeatures = [
                "big-parallel"
                "kvm"
                "nixos-test"
              ];
            }
          ];
        };
      };
      nixos =
        {
          pkgs,
          ...
        }:
        {

          imports = [
            inputs.nixos-hardware.nixosModules.common-cpu-intel
            # offload
            inputs.nixos-hardware.nixosModules.common-pc-ssd
            inputs.srvos.nixosModules.mixins-terminfo
            inputs.nixos-hardware.nixosModules.common-gpu-amd

          ];
          # Bootloader.
          boot.loader.efi.canTouchEfiVariables = true;
          networking.networkmanager.enable = true;
          nixpkgs.config.permittedInsecurePackages = [
            "python3.14-modelscope-1.39.1"
          ];
          environment.systemPackages = with pkgs; [
            clinfo
            mesa-demos
            nvtop
            python314Packages.modelscope
          ];

          environment.persistence."/persist".directories = [
            {
              directory = "/var/lib/pyroclast";
              user = "pyroclast";
              group = "pyroclast";
              mode = "0775";
            }
          ];

          # Don't allow mutation of users outside of the config.
          # machine-id is used by systemd for the journal, if you don't
          # persist this file you won't be able to easily use journalctl to
          boot.kernelPackages = pkgs.cachyosKernels.linuxPackages-cachyos-lts-lto-x86_64-v4;
          networking.firewall.allowedTCPPorts = [
            8080
            9119
          ];
          networking.firewall.allowedUDPPorts = [
            8080
            9119
          ];
        };
    };
}
