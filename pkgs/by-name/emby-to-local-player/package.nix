{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  makeWrapper,
  python3,
  procps,
  xdg-utils,
}:

let
  pythonEnv = python3.withPackages (ps: [ ps.requests ]);
  runtimeDeps = lib.optionals stdenvNoCC.hostPlatform.isLinux [
    procps
    xdg-utils
  ];
in
stdenvNoCC.mkDerivation {
  pname = "emby-to-local-player";
  version = "2026.07.18-unstable-2026-12-12";

  src = fetchFromGitHub {
    owner = "kjtsune";
    repo = "embyToLocalPlayer";
    rev = "128c56cdfbd4f02deb7404f7f45d921e53167d5e";
    hash = "sha256-UPv7ujsYOzkQMWlnOx0UDstw+O6nd1rmOWNS6aKAKEg=";
  };

  nativeBuildInputs = [
    makeWrapper
    python3
  ];

  postPatch = ''
    python3 - <<'EOF'
    from pathlib import Path

    path = Path("utils/configs.py")
    text = path.read_text(encoding="utf-8")

    helpers = "\n".join([
        "from configparser import ConfigParser",
        "",
        "",
        "def _resolve_state_dir():",
        "    state_dir = os.environ.get('ETLP_STATE_DIR')",
        "    if not state_dir:",
        "        xdg_state = os.environ.get('XDG_STATE_HOME') or os.path.join(",
        "            os.path.expanduser('~'), '.local', 'state'",
        "        )",
        "        state_dir = os.path.join(xdg_state, 'embyToLocalPlayer')",
        "    os.makedirs(state_dir, exist_ok=True)",
        "    return state_dir",
        "",
        "",
        "def _resolve_config_path(state_dir, _platform):",
        "    env_cfg = os.environ.get('ETLP_CONFIG')",
        "    if env_cfg and os.path.exists(env_cfg):",
        "        return env_cfg",
        "    xdg_config = os.environ.get('XDG_CONFIG_HOME') or os.path.join(",
        "        os.path.expanduser('~'), '.config'",
        "    )",
        "    search_dirs = [",
        "        os.path.join(xdg_config, 'embyToLocalPlayer'),",
        "        state_dir,",
        "        os.path.dirname(os.path.dirname(__file__)),",
        "    ]",
        "    names = [f'embyToLocalPlayer{ext}' for ext in (f'-{_platform}.ini', '.ini', '_config.ini')]",
        "    candidates = [os.path.join(d, name) for d in search_dirs for name in names]",
        "    return [i for i in candidates if os.path.exists(i)][0]",
    ])

    replacements = [
        ("from configparser import ConfigParser", helpers),
        (
            "\n".join([
                "def mini_conf():",
                "    cwd = os.path.dirname(os.path.dirname(__file__))",
                "    _platform = 'Android' if hasattr(sys, 'getandroidapilevel') else platform.system()",
                "    path = [os.path.join(cwd, 'embyToLocalPlayer' + ext) for ext in (",
                "        f'-{_platform}.ini', '.ini', '_config.ini') if ext]",
                "    path = [i for i in path if os.path.exists(i)][0]",
            ]),
            "\n".join([
                "def mini_conf():",
                "    _platform = 'Android' if hasattr(sys, 'getandroidapilevel') else platform.system()",
                "    path = _resolve_config_path(_resolve_state_dir(), _platform)",
            ]),
        ),
        (
            "\n".join([
                "            if self.log_file.startswith('./'):",
                "                cwd = os.path.dirname(os.path.dirname(__file__))",
            ]),
            "\n".join([
                "            if self.log_file.startswith('./'):",
                "                cwd = _resolve_state_dir()",
            ]),
        ),
        (
            "\n".join([
                "        self.cwd = os.path.dirname(os.path.dirname(__file__))",
                "        self.path = [os.path.join(self.cwd, 'embyToLocalPlayer' + ext) for ext in (",
                "            f'-{self.platform}.ini', '.ini', '_config.ini') if ext]",
                "        self.path = [i for i in self.path if os.path.exists(i)][0]",
            ]),
            "\n".join([
                "        self.cwd = _resolve_state_dir()",
                "        self.path = _resolve_config_path(self.cwd, self.platform)",
            ]),
        ),
    ]

    for old, new in replacements:
        count = text.count(old)
        assert count == 1, f"Expected 1 match, got {count} for:\n{old}"
        text = text.replace(old, new, 1)

    path.write_text(text, encoding="utf-8")
    EOF
  '';

  dontBuild = true;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/bin" \
      "$out/libexec/emby-to-local-player" \
      "$out/share/emby-to-local-player" \
      "$out/share/licenses/emby-to-local-player"

    cp -r embyToLocalPlayer.py embyToLocalPlayer_config.ini utils "$out/libexec/emby-to-local-player/"
    install -Dm644 user_script/embyToLocalPlayer.user.js "$out/share/emby-to-local-player/embyToLocalPlayer.user.js"
    install -Dm644 LICENSE "$out/share/licenses/emby-to-local-player/LICENSE"

    makeWrapper "${pythonEnv}/bin/python3" "$out/bin/emby-to-local-player" \
      --add-flags "$out/libexec/emby-to-local-player/embyToLocalPlayer.py" \
      ${lib.optionalString (runtimeDeps != [ ]) ''--suffix PATH : "${lib.makeBinPath runtimeDeps}"''}

    runHook postInstall
  '';

  meta = {
    description = "Launch local external players (mpv, VLC, IINA, etc.) from Emby/Jellyfin/Plex web UI with progress sync";
    homepage = "https://github.com/kjtsune/embyToLocalPlayer";
    license = lib.licenses.mit;
    platforms = lib.platforms.unix;
    mainProgram = "emby-to-local-player";
  };
}
