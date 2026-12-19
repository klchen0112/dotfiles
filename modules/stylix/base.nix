let
  # https://github.com/kiennq/modus-zenburn/blob/main/modus-zenburn.el
  dark = {
    system = "base24";
    name = "Modus Zenburn";
    variant = "dark";
    author = "Kien Nguyen";
    base00 = "3f3f3f"; # bg-main
    base01 = "383838"; # bg-dim
    base02 = "2b2b2b"; # bg-region
    base03 = "989890"; # fg-dim
    base04 = "d0bf8f"; # fg-line-number-active
    base05 = "dcdccc"; # fg-main
    base06 = "bfebbf"; # green-warmer
    base07 = "ffffef"; # cursor
    base08 = "ecb3b3"; # red
    base09 = "f3cd98"; # yellow-warmer
    base0A = "f0dfaf"; # yellow
    base0B = "a0c5a0"; # green
    base0C = "93e0e3"; # cyan
    base0D = "ace0e3"; # blue
    base0E = "e5aad2"; # magenta
    base0F = "dca3a3"; # red-warmer
    base10 = "2b2b2b"; # fringe / bg-mode-line-active (darker background)
    base11 = "1f1f1f"; # darkest background
    base12 = "f8caca"; # red-intense (bright red)
    base13 = "faeec8"; # bright yellow
    base14 = "bfebbf"; # green-intense (bright green)
    base15 = "b5eff2"; # bright cyan
    base16 = "bde0f3"; # blue-intense (bright blue)
    base17 = "f5c7e6"; # bright magenta
  };
  light = {
    system = "base24";
    name = "Modus Zenburn Light";
    variant = "light";
    author = "Kien Nguyen";
    base00 = "f9f8f5"; # bg-main
    base01 = "efeee8"; # bg-dim
    base02 = "e4e2d8"; # bg-region
    base03 = "6f6f6f"; # fg-dim
    base04 = "656555"; # fg-alt
    base05 = "3e3e3e"; # fg-main
    base06 = "2c4454"; # blue-faint
    base07 = "402121"; # red-intense
    base08 = "7c4343"; # red
    base09 = "74421f"; # yellow-warmer
    base0A = "594600"; # yellow
    base0B = "365536"; # green
    base0C = "315858"; # cyan
    base0D = "2f4b5e"; # blue
    base0E = "663a57"; # magenta
    base0F = "653434"; # red-faint
    base10 = "fcfbf9"; # lighter background
    base11 = "ffffff"; # lightest background
    base12 = "402121"; # red-intense (bright red)
    base13 = "574300"; # yellow-intense (bright yellow)
    base14 = "274f2f"; # green-intense (bright green)
    base15 = "2a5050"; # cyan-intense (bright cyan)
    base16 = "2c4454"; # blue-faint (bright blue)
    base17 = "62314f"; # magenta-intense (bright magenta)
  };
  cfg =
    scheme:
    {
      pkgs,
      lib,
      ...
    }:
    {
      stylix = {
        enable = true;
        # 主 nixpkgs 跟踪 rolling nixpkgs-weekly，关闭与 Stylix 固定发布分支的版本不一致告警
        enableReleaseChecks = false;
        base16Scheme = lib.mkDefault scheme;
        polarity = lib.mkDefault scheme.variant;
        opacity = {
          applications = 0.9;
          terminal = 0.9;
          popups = 0.9;
        };

        fonts = {
          sizes = {
            applications = 12;
            terminal = 12;
            desktop = 9;
            popups = 9;
          };
          emoji = {
            package = pkgs.twemoji-color-font;
            name = "Twitter Color Emoji";
          };
          monospace = {
            package = pkgs.nerd-fonts."m+";
            name = "M+CodeLat50 Nerd Font";
          };
          serif = {
            package = pkgs.ibm-plex;
            name = "IBM Plex Serif";
          };
          sansSerif = {
            package = pkgs.ibm-plex;
            name = "IBM Plex Serif";
          };
        };
      };
    };
in
{
  den.aspects.stylix-home.homeManager = cfg dark;
  den.aspects.stylix.darwin = cfg light;
  den.aspects.stylix.nixos = cfg light;
}
