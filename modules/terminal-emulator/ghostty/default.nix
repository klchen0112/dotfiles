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
        themes.stylix.palette = lib.mkForce (
          with config.lib.stylix.colors.withHashtag;
          [
            "0=${base00}"
            "1=${base08}"
            "2=${base0B}"
            "3=${base0A}"
            "4=${base0D}"
            "5=${base0E}"
            "6=${base0C}"
            "7=${base05}"
            "8=${base03}"
            "9=${bright-red}"
            "10=${bright-green}"
            "11=${bright-yellow}"
            "12=${bright-blue}"
            "13=${bright-magenta}"
            "14=${bright-cyan}"
            "15=${base07}"
          ]
        );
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
