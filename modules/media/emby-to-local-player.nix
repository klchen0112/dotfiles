{
  den.aspects.emby-to-local-player.homeManager =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      jellyfinHost = "jellyfin.klchen.duckdns.org";
      etlp = pkgs.local.emby-to-local-player;
      mpvBin =
        if config.programs.mpv.enable && config.programs.mpv.finalPackage != null then
          lib.getExe config.programs.mpv.finalPackage
        else
          lib.getExe pkgs.mpv;
      configPath = "${config.xdg.configHome}/embyToLocalPlayer/embyToLocalPlayer_config.ini";
      stateDir = "${config.xdg.stateHome}/embyToLocalPlayer";
      userScript =
        pkgs.runCommand "embyToLocalPlayer.user.js"
          {
            nativeBuildInputs = [ pkgs.python3 ];
          }
          ''
            python3 - <<'EOF'
            import os
            from pathlib import Path

            src = Path("${etlp}/share/emby-to-local-player/embyToLocalPlayer.user.js")
            text = src.read_text(encoding="utf-8")
            needle = "// @match        *://*/web/\n"
            addition = f"{needle}// @match        https://${jellyfinHost}/web/*\n"
            assert text.count(needle) == 1, f"Expected 1 match for {needle!r}, got {text.count(needle)}"
            Path(os.environ["out"]).write_text(text.replace(needle, addition, 1), encoding="utf-8")
            EOF
          '';
    in
    lib.mkMerge [
      {
        programs.mpv.enable = lib.mkDefault true;

        home.packages = [ etlp ];

        xdg.configFile."embyToLocalPlayer/embyToLocalPlayer_config.ini".text = ''
          [exe]
          mpv = ${mpvBin}

          [emby]
          player = mpv
          update_progress = yes
          fullscreen = no

          [playlist]
          enable_host = ${jellyfinHost}, local, 127.0, 192.168, 192-168-, .
          version_filter = 720|1080|2160|4k|remux|hevc|265|264|sdr|hdr|dv|vision|baha|cr|global|house|vcb|mkv|mp4|简.|.语|内.|..字幕|....组|..@..
          item_limit = -1
          http_sub_auto_next_ep = no

          [dev]
          listen_port = 58000
          listen_on_localhost = yes
          kill_process_at_start = no
          log_file =
          mix_log = yes
          pretty_title = yes
          one_instance_mode = no
          use_system_proxy = yes
          skip_certificate_verify = no
          path_check = no
          playing_feedback_host = ${jellyfinHost}
          subtitle_priority = 中英特效, 双语特效, 简中特效, 简体特效, 特效, 中上, 中英, 双语, 简, simp, 中, chi, ass, srt, sup, und, (
          version_prefer_for_playlist = yes
        '';

        xdg.dataFile."embyToLocalPlayer/embyToLocalPlayer.user.js".source = userScript;
      }
      (lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
        systemd.user.services.emby-to-local-player = {
          Unit = {
            Description = "embyToLocalPlayer local HTTP bridge for mpv (${jellyfinHost})";
            After = [
              "graphical-session.target"
              "network-online.target"
            ];
            PartOf = [ "graphical-session.target" ];
          };
          Service = {
            ExecStart = lib.getExe etlp;
            Environment = [
              "ETLP_CONFIG=${configPath}"
              "ETLP_STATE_DIR=${stateDir}"
            ];
            KillMode = "process";
            Restart = "on-failure";
            RestartSec = 3;
          };
          Install.WantedBy = [ "graphical-session.target" ];
        };
      })
      (lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
        launchd.agents.emby-to-local-player = {
          enable = true;
          config = {
            ProgramArguments = [ (lib.getExe etlp) ];
            EnvironmentVariables = {
              ETLP_CONFIG = configPath;
              ETLP_STATE_DIR = stateDir;
            };
            RunAtLoad = true;
            KeepAlive = {
              Crashed = true;
              SuccessfulExit = false;
            };
            StandardOutPath = "${config.home.homeDirectory}/Library/Logs/emby-to-local-player.log";
            StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/emby-to-local-player.log";
          };
        };
      })
    ];
}
