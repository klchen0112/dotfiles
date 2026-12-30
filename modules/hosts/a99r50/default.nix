let
  machine = "a99r50";
in
{ inputs, den, ... }:
{

  den.hosts.x86_64-linux.${machine} = {
    users.klchen.includes = with den.aspects; [
      linux-desktop-home
      emacs-twist
      python
      # llm-deploy-cuda
      llm-agents
      # chatgpt
      pi
      # dsh
      google
      skill
      org-wiki-mcp
    ];
    users.root = { };
  };

  den.aspects.${machine} = {
    provides.klchen = {
      homeManager =
        { pkgs, lib, ... }:
        let
          shadersDir = "${pkgs.mpv-shim-default-shaders}/share/mpv-shim-default-shaders/shaders";
        in
        {
          programs.mpv.config = {
            # 双显卡（AMD 610M + RTX 5070 Ti）下显式绑定独显，确保 Anime4K/ArtCNN/L2 插值全速运行
            vulkan-device = "NVIDIA GeForce RTX 5070 Ti";
            hwdec = "nvdec-copy";
            glsl-shaders = lib.concatStringsSep ":" (
              map (f: "${shadersDir}/${f}") [
                "Anime4K_Clamp_Highlights.glsl"
                "Anime4K_Restore_CNN_VL.glsl"
                "Anime4K_Upscale_CNN_x2_VL.glsl"
                "Anime4K_AutoDownscalePre_x2.glsl"
                "Anime4K_AutoDownscalePre_x4.glsl"
                "Anime4K_Upscale_CNN_x2_M.glsl"
              ]
            );
          };
        };
    };

    nixos =
      { pkgs, ... }:
      {
        boot.kernelPackages = pkgs.cachyosKernels.linuxPackages-cachyos-lts-zen4;
        programs.localsend.enable = true;
        nixpkgs = {
          config = {
            cudaSupport = true;
            cudaVersion = "13";
          };
        };

        imports = [
          inputs.nixos-hardware.nixosModules.common-cpu-amd
          inputs.nixos-hardware.nixosModules.common-cpu-amd-zenpower
          inputs.nixos-hardware.nixosModules.common-cpu-amd-raphael-igpu
          # offload
          inputs.nixos-hardware.nixosModules.common-gpu-nvidia
          inputs.nixos-hardware.nixosModules.common-pc-ssd
          inputs.nixos-hardware.nixosModules.common-hidpi
          inputs.srvos.nixosModules.mixins-terminfo
        ];
        services.hardware.openrgb = {
          enable = true;
          motherboard = "amd";
        };
        hardware.nvidia.primeBatterySaverSpecialisation = false;
        # stylix.base16Scheme = "${pkgs.base16-schemes}/share/themes/solarized-light.yaml";
        boot.kernelParams = [
          # Since NVi12400/i12400/IDIA does not load kernel mode setting by default,
          # enabling it is required to make Wayland compositors function properly.
          "nvidia-drm.fbdev=1"
        ];
        environment.systemPackages = with pkgs; [
          pciutils
          git
        ];
        # Load nvidia driver for Xorg and Wayland
        hardware.graphics = {
          enable = true;
          enable32Bit = true;
          extraPackages = with pkgs; [
            libva-vdpau-driver
            libvdpau-va-gl
            vulkan-loader
            vulkan-headers
            nvidia-vaapi-driver
            mesa
            vulkan-tools
            vulkan-validation-layers
            # your Open GL, Vulkan and VAAPI drivers
            #	     vpl-gpu-rt # for newer GPUs on NixOS >24.05 or unstable
            # onevpl-intel-gpu  # for newer GPUs on NixOS <= 24.05:
            # intel-media-sdk   # for older GPUs
          ];
        };

        hardware.nvidia = {
          modesetting.enable = true;
          nvidiaSettings = true;
          # Nvidia power management. Experimental, and can cause sleep/suspend to fail.
          # Enable this if you have graphical corruption issues or application crashes after waking
          # up from sleep. This fixes it by saving the entire VRAM memory to /tmp/ instead
          # of just the bare essentials.
          powerManagement.enable = false;

          # Fine-grained power management. Turns off GPU when not in use.
          # Experimental and only works on modern Nvidia GPUs (Turing or newer).
          powerManagement.finegrained = false;
          open = true; # tried both
          prime = {
            # offload = {
            #   enable = true; # 禁用 PRIME 渲染卸载
            #   enableOffloadCmd = true;
            # };
            # sync.enable = true; # 禁用 PRIME 同步
            #	      intelBusId = "PCI:0:2:0";
            nvidiaBusId = "PCI:1:0:0";
            amdgpuBusId = "PCI:12:0:0";
          };
        };
        networking.firewall.allowedTCPPorts = [
          8080
        ];
        networking.firewall.allowedUDPPorts = [
          8080
        ];
        programs.nix-ld.libraries = with pkgs; [
          glibc
          # zlib, glib, etc.
        ];
      };

    nix-builder = {
      os = { ... }: {
        nix.buildMachines = [
          {
            hostName = "a99r50.klchen.duckdns.org";
            sshUser = "remotebuild";
            sshKey = "/etc/ssh/ssh_host_ed25519_key";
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

    includes =
      with den.aspects;
      [
        font
        # keyboard
        #k3s
        #k3s-node
        k3s-nvidia
        nvidia
        llm-vllm
        #llm-strata
        niri
        # stylix
        nix
        nix-github-token
        nix-build-machines
        sops
        keyboard
        game
        btrfs-scrub
      ]

      ++ [

        (den.provides.tty-autologin "klchen")

      ];
  };
}
