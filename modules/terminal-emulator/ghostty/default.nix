{ inputs, ... }:
{
  den.aspects.ghostty.homeManager =
    {
      pkgs,
      config,
      lib,
      ...
    }:
    {
      nixpkgs.overlays = [
        inputs.brew-nix.overlays.default
      ];
      stylix.targets.ghostty.enable = true;
      programs.ghostty = {
        enable = true;
        package = if pkgs.stdenv.hostPlatform.isDarwin then pkgs.brewCasks.ghostty else pkgs.ghostty;
        installBatSyntax = true;
        settings = {
          window-colorspace = if pkgs.stdenv.hostPlatform.isDarwin then "display-p3" else "srgb";
          macos-titlebar-style = "hidden";
          command = "${config.home.homeDirectory}/.local/state/nix/profile/bin/nu";
          clipboard-read = "allow";
          clipboard-write = "allow";
          copy-on-select = "clipboard";
          window-decoration = false;
          macos-option-as-alt = true;
        };
      };
    };
}
