let
  machine = "init";
in
{ inputs, den, ... }:
{
  den.hosts.x86_64-linux.${machine} = {
    users.klchen = { };
    users.root = { };
  };

  # init-base：init 与 initIso 共用的基础系统配置
  # （init 的 disko 布局 / 滚动 / impermanence 在 disko.nix 的 init-storage 中）
  den.aspects.init-base = {
    nixos =
      {
        lib,
        pkgs,
        ...
      }:
      {
        nixpkgs.hostPlatform = "x86_64-linux";
        # Bootloader.
        boot.loader.systemd-boot.enable = lib.mkDefault true;

        environment.systemPackages = with pkgs; [
          just
          git
          pciutils
          neovim
        ];
        # Don't allow mutation of users outside of the config.
        users.mutableUsers = false;
        zramSwap.enable = true;
      };
  };

  den.aspects.init = {
    nixos =
      { lib, modulesPath, ... }:
      {
        services.openssh = {
          enable = true;
          settings = {
            PasswordAuthentication = false;
            KbdInteractiveAuthentication = false;
            PermitRootLogin = "prohibit-password";
            AllowUsers = [
              "klchen"
              "root"
            ];
          };
        };
      };
    includes =
      with den.aspects;
      [
        init-base
        init-storage
        nix
        btrfs-scrub
        sops
        network
      ]

      ++ [

        (den.provides.tty-autologin "klchen")

      ];

  };

  # initIso：init 的精简 live ISO 变体
  # （去掉 niri / emacs-twist / stylix-home，与 disko-install 生成的 init 系统配置一致）
  # 构建：nix build .#nixosConfigurations.initIso.config.system.build.isoImage
  den.hosts.x86_64-linux.initIso = {
    users.klchen = { };
    users.root = { };
  };

  den.aspects.initIso = {
    nixos =
      { lib, modulesPath, ... }:
      {
        imports = [
          (modulesPath + "/installer/cd-dvd/iso-image.nix")
        ];
        # 支持 BIOS (legacy) 与 UEFI 双启动：
        # makeUsbBootable 会写入 isohybrid MBR + 分区表，dd 到 U 盘后 BIOS 才能引导
        isoImage.makeUsbBootable = true;
        isoImage.makeEfiBootable = true;
        # ISO 是 live 镜像：不引入 init-storage，仅覆盖 bootloader / mutableUsers / hostName
        boot.loader.systemd-boot.enable = lib.mkForce false;
        users.mutableUsers = lib.mkForce true;
        networking.hostName = lib.mkForce "init-iso";
        # live 环境 tty 直接以 root 登录
        services.getty.autologinUser = "root";
        # SSH：保留 sshd，klchen 密钥可远程连接（live 调试用）
      };
    includes = with den.aspects; [
      init-base
      nix
      sops
    ];
  };
}
