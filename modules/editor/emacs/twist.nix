{ inputs, ... }:
{
  flake-file.inputs = {
    emacs-config = {
      url = "github:klchen0112/.emacs.d";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
      inputs.systems.follows = "systems";
      inputs.pkgs-by-name-for-flake-parts.follows = "pkgs-by-name-for-flake-parts";
    };
  };
  den.aspects.emacs-twist.homeManager =
    {
      pkgs,
      lib,
      ...
    }:
    {
      imports = [ inputs.emacs-config.homeModules.twist ];
      home.packages =
        with pkgs;
        [ qrencode ] ++ (lib.optionals pkgs.stdenv.hostPlatform.isDarwin [ local.org-reminders ]);
      stylix.targets.emacs.enable = false;
      programs.emacs-twist = {
        enable = true;
        settings = {
          defaultEditor.enable = lib.mkDefault true;
        };
        serviceIntegration.enable = true;
        emacsclient.enable = true;
      };
      # 仅在 Linux 桌面已启用 xdg.mimeApps 时生效；覆盖 zen-browser 抢占的 text/plain 与 application/json 默认关联，
      # 使 Ghostty 中点击 file:// 本地代码/文本链接用 emacsclient 打开，同时不影响无桌面主机和 Darwin。
      xdg.mimeApps.defaultApplications = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
        "text/plain" = lib.mkForce [ "emacsclient.desktop" ];
        "application/json" = lib.mkForce [ "emacsclient.desktop" ];
      };
    };
}
