{
  den.aspects.kitty.homeManager =
    {
      pkgs,
      config,
      lib,
      ...
    }:
    {
      stylix.targets.kitty = {
        enable = true;
        variant256Colors = true;
      };
      programs.kitty = {
        enable = true;
        extraConfig = lib.mkAfter (
          with config.lib.stylix.colors.withHashtag;
          ''
            # Base24 bright ANSI colors (and align color8 with base03, see stylix#1411)
            color8 ${base03}
            color9 ${bright-red}
            color10 ${bright-green}
            color11 ${bright-yellow}
            color12 ${bright-blue}
            color13 ${bright-magenta}
            color14 ${bright-cyan}
          ''
        );
        environment = {
          LANG = "en_US.UTF-8";
          LC_ALL = "en_US.UTF-8";
          TERM = "xterm-256color";
        };
        enableGitIntegration = true;

        settings = {
          #-------------------------------------------- Font --------------------------------------------

          #-------------------------------------------- Window --------------------------------------------
          hide_window_decorations = if pkgs.stdenv.hostPlatform.isDarwin then "titlebar-only " else true;
          # Animation
          cursor_trail = 3;
          #-------------------------------------------- Mouse --------------------------------------------
          url_prefixes = "http https file ftp";
          copy_on_select = true;

          detect_urls = true;

          #-------------------------------------------- Shell --------------------------------------------
          # always start nushell, regardless of the login shell
          shell = "${pkgs.nushell}/bin/nu";
          #-------------------------------------------- Macos Settings --------------------------------------------

          macos_titlebar_color = "system";
          macos_option_as_alt = true;
          macos_hide_from_tasks = false;
          macos_quit_when_last_window_closed = false;
          macos_window_resizable = true;
          macos_thicken_font = 0.75;
          macos_traditional_fullscreen = false;
          macos_show_window_title_in = "all";
          macos_colorspace = "displayp3";
        };
      };

    };
}
