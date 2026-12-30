{
  den.aspects.media.homeManager =
    { pkgs, lib, ... }:
    let
      shadersDir = "${pkgs.mpv-shim-default-shaders}/share/mpv-shim-default-shaders/shaders";
      joinShaders = list: lib.concatStringsSep ":" (map (f: "${shadersDir}/${f}") list);

      shadersDefault = joinShaders [
        "KrigBilateral.glsl"
        "SSimDownscaler.glsl"
      ];
      anime4kModeA = joinShaders [
        "Anime4K_Clamp_Highlights.glsl"
        "Anime4K_Restore_CNN_VL.glsl"
        "Anime4K_Upscale_CNN_x2_VL.glsl"
        "Anime4K_AutoDownscalePre_x2.glsl"
        "Anime4K_AutoDownscalePre_x4.glsl"
        "Anime4K_Upscale_CNN_x2_M.glsl"
      ];
      anime4kModeB = joinShaders [
        "Anime4K_Clamp_Highlights.glsl"
        "Anime4K_Restore_CNN_Soft_VL.glsl"
        "Anime4K_Upscale_CNN_x2_VL.glsl"
        "Anime4K_AutoDownscalePre_x2.glsl"
        "Anime4K_AutoDownscalePre_x4.glsl"
        "Anime4K_Upscale_CNN_x2_M.glsl"
      ];
      anime4kModeC = joinShaders [
        "Anime4K_Clamp_Highlights.glsl"
        "Anime4K_Upscale_Denoise_CNN_x2_VL.glsl"
        "Anime4K_AutoDownscalePre_x2.glsl"
        "Anime4K_AutoDownscalePre_x4.glsl"
        "Anime4K_Upscale_CNN_x2_M.glsl"
      ];
      anime4kModeAA = joinShaders [
        "Anime4K_Clamp_Highlights.glsl"
        "Anime4K_Restore_CNN_VL.glsl"
        "Anime4K_Upscale_CNN_x2_VL.glsl"
        "Anime4K_Restore_CNN_M.glsl"
        "Anime4K_AutoDownscalePre_x2.glsl"
        "Anime4K_AutoDownscalePre_x4.glsl"
        "Anime4K_Upscale_CNN_x2_M.glsl"
      ];
      shadersArtCNN = joinShaders [
        "ArtCNN_C4F32.glsl"
        "KrigBilateral.glsl"
        "SSimDownscaler.glsl"
      ];
      shadersFSRCNNX = joinShaders [
        "FSRCNNX_x2_16-0-4-1.glsl"
        "KrigBilateral.glsl"
        "SSimDownscaler.glsl"
      ];
    in
    {
      programs.mpv = {
        enable = true;
        scripts =
          with pkgs.mpvScripts;
          [
            reload
            encode
            uosc
            thumbfast
            autoload
          ]
          ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [ mpris ];

        config = {
          # L1: Video & UI
          vo = "gpu-next";
          gpu-api = lib.mkIf pkgs.stdenv.hostPlatform.isLinux (lib.mkDefault "vulkan");
          gpu-context = lib.mkIf pkgs.stdenv.hostPlatform.isLinux (lib.mkDefault "waylandvk");
          hwdec = lib.mkDefault "auto-copy-safe";
          osc = false;
          osd-bar = false;
          idle = "once";
          save-position-on-quit = false;

          # L1: Scaling & Dithering ([HQ] + [Dither])
          scale = "ewa_lanczossharp";
          cscale = "bilinear";
          dscale = "lanczos";
          scale-antiring = 0.5;
          dscale-antiring = 0.5;
          sigmoid-upscaling = true;
          correct-downscaling = true;
          linear-downscaling = false;
          dither-depth = "auto";
          dither = "fruit";
          dither-size-fruit = 6;

          # L1: Deband baseline (enabled automatically via [deband-auto])
          deband = false;
          deband-iterations = 1;
          deband-threshold = 48;
          deband-range = 16;
          deband-grain = 16;

          # L2: HDR -> SDR Tone Mapping (safe for Niri without HDR)
          tone-mapping = "auto";
          gamut-mapping-mode = "auto";
          hdr-contrast-recovery = 0.30;
          hdr-compute-peak = "auto";
          hdr-peak-percentile = 99.995;
          hdr-peak-decay-rate = 20;
          hdr-scene-threshold-low = 1.0;
          hdr-scene-threshold-high = 3.0;
          allow-delayed-peak-detect = false;

          # L2: Frame interpolation ([Tscale])
          video-sync = "display-resample";
          interpolation = true;
          tscale = "oversample";

          # L2: Default lightweight shaders (overridable per-host)
          glsl-shaders = lib.mkDefault shadersDefault;

          # L1: Audio, Subtitles & Screenshots
          alang = "japanese,jpn,ja,english,eng,en";
          slang = "chs,sc,zh-Hans,zh-CN,cht,tc,zh-Hant,zh-HK,zh-TW,chi,zho,zh";
          audio-file-auto = "fuzzy";
          audio-file-paths = "audio:audios:音轨";
          sub-codepage = "gb18030";
          sub-auto = "fuzzy";
          sub-file-paths = "sub:subs:subtitles:字幕";
          image-subs-hdr-peak = "sdr";
          sub-font = "Noto Sans CJK SC";
          osd-font = "Noto Sans CJK SC";
          sub-font-size = 48;
          sub-bold = true;
          sub-outline-size = 0.5;
          sub-shadow-offset = 0.5;
          screenshot-format = "webp";
          screenshot-high-bit-depth = true;

          # L1: Network & Remote Jellyfin Buffering
          cache = true;
          demuxer-max-bytes = "400MiB";
          demuxer-readahead-secs = 60;
          curl-enabled = true;
          curl-http-version = "auto";
          curl-connect-timeout = 10;
          tls-verify = true;
        };

        profiles = {
          deband-auto = {
            profile-cond = ''get("video-params/average-bpp", 24) < 24 and not (get("width", 0) > 7000 or get("height", 0) > 3000)'';
            profile-restore = "copy";
            deband = true;
          };
          hdr-dark-scene = {
            profile-cond = ''get("video-params/avg-pq-y", 1) < 0.21 and get("current-vo") == "gpu-next"'';
            profile-restore = "copy";
            hdr-peak-percentile = 99.8;
          };
          hdr-safe = {
            profile-cond = ''get("video-params/max-luma", 0) > 203'';
            profile-restore = "copy";
            blend-subtitles = false;
            deband = false;
          };
          video-sync-tempo = {
            profile-cond = ''(get("video-speed-correction", 1) < 0.96 or get("video-speed-correction", 1) > 1.04) and get("container-fps", 0) < 40'';
            profile-restore = "copy-equal";
            video-sync = "display-tempo";
          };
          pgs-fix = {
            profile-cond = ''get("video-params/aspect", 0) > 16 / 9'';
            profile-restore = "copy";
            stretch-image-subs-to-screen = true;
          };
          "8k-fix" = {
            profile-cond = ''get("width", 0) > 7000 or get("height", 0) > 3000'';
            profile-restore = "copy";
            hwdec = "auto-safe";
            video-sync = "audio";
            interpolation = false;
            deband = false;
            glsl-shaders = "";
          };
          media-title = {
            profile-cond = ''(get("path", "")):find("://") ~= nil'';
            profile-restore = "copy";
            title = "\${media-title} - mpv";
          };

          # Named shader profiles
          anime4k-a.glsl-shaders = anime4kModeA;
          anime4k-b.glsl-shaders = anime4kModeB;
          anime4k-c.glsl-shaders = anime4kModeC;
          anime4k-aa.glsl-shaders = anime4kModeAA;
          artcnn.glsl-shaders = shadersArtCNN;
          fsrcnnx.glsl-shaders = shadersFSRCNNX;
          shaders-default.glsl-shaders = shadersDefault;
        };

        scriptOpts = {
          uosc = {
            autoload = false;
            timeline_style = "line";
          };
          thumbfast = {
            network = false;
            hwdec = true;
            spawn_first = true;
          };
          ytdl_hook = {
            try_ytdl_first = false;
          };
        };

        bindings = {
          MBTN_RIGHT = "script-binding uosc/menu";
          menu = "script-binding uosc/menu";
          "CTRL+1" =
            ''no-osd change-list glsl-shaders set "${anime4kModeA}"; show-text "Anime4K: Mode A (HQ)"'';
          "CTRL+2" =
            ''no-osd change-list glsl-shaders set "${anime4kModeB}"; show-text "Anime4K: Mode B (HQ)"'';
          "CTRL+3" =
            ''no-osd change-list glsl-shaders set "${anime4kModeC}"; show-text "Anime4K: Mode C (HQ)"'';
          "CTRL+4" =
            ''no-osd change-list glsl-shaders set "${anime4kModeAA}"; show-text "Anime4K: Mode A+A (HQ)"'';
          "CTRL+5" =
            ''no-osd change-list glsl-shaders set "${shadersArtCNN}"; show-text "Shader: ArtCNN C4F32 + Krig + SSim"'';
          "CTRL+6" =
            ''no-osd change-list glsl-shaders set "${shadersFSRCNNX}"; show-text "Shader: FSRCNNX + Krig + SSim"'';
          "CTRL+7" =
            ''no-osd change-list glsl-shaders set "${shadersDefault}"; show-text "Shader: Default (Krig + SSim)"'';
          "CTRL+0" = ''no-osd change-list glsl-shaders clr ""; show-text "GLSL shaders cleared"'';
        };
      };
      programs.sioyek = {
        enable = true;
        bindings = {
          "move_up" = "p";
          "move_down" = "n";
          "move_left" = "f";
          "move_right" = "b";

          "next_page" = "<S-n>";
          "previous_page" = "<S-p>";

          "zoom_in" = "=";
          "zoom_out" = "-";

          "fit_to_page_width" = "w";
          "fit_to_page_width_smart" = "e";

          # Other useful vim-bindings
          "goto_begining" = "[b";
          "goto_end" = "]b";
          "goto_toc" = "<tab>";

          "add_highlight" = "h";
          "delete_highlight" = "dh";

          "add_bookmark" = "b";
          "delete_bookmark" = "db";
          "goto_bookmark" = "gb";
          "goto_bookmark_g" = "g<S-b>";
        };
      };
      programs.obs-studio = {
        enable = true;
        plugins = with pkgs.obs-studio-plugins; [
          wlrobs
        ];
      };
      home.packages =
        with pkgs;
        [
          # anki
          # tidgi
          # marginnote
        ]
        ++ lib.optionals pkgs.stdenv.hostPlatform.isDarwin [ ]
        ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [ ];
    };
}
