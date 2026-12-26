{
  lib,
  stdenv,
  fetchFromGitHub,
  cargo,
  rustc,
  makeWrapper,
  python3,
  rocn ? null,
  rocmHip ? if rocn != null then rocn.rocm-hip else null,
  chips ? null,
}:

let
  pythonWithPillow = python3.withPackages (ps: [ ps.pillow ]);
  pythonWithPsutil = python3.withPackages (ps: [ ps.psutil ]);
in
stdenv.mkDerivation (
  {
    pname = "pyroclast";
    version = "0.5.10";

    src = fetchFromGitHub {
      owner = "AlienTekOrigin";
      repo = "Pyroclast";
      rev = "2cb102c9d5d2c86f4ad9cb76438134ec3d6ebc8d";
      hash = "sha256-jWq9OzAI2BSA3GMiM6hfDZzXj9pT5YUs7Z79Ztm1/os=";
    };

    nativeBuildInputs = [
      cargo
      rustc
      makeWrapper
    ];

    nativeCheckInputs = [
      pythonWithPillow
    ];

    PYROCLAST_ROCM = rocmHip;
    PYROCLAST_CCACHE = "0";

    buildPhase = ''
      runHook preBuild
      export CARGO_HOME="$TMPDIR/cargo"
      cargo build --release --offline
      runHook postBuild
    '';

    doCheck = true;

    checkPhase = ''
      runHook preCheck
      export CARGO_HOME="$TMPDIR/cargo"
      # /sys/devices/system/cpu is unavailable inside the Linux Nix build sandbox.
      cargo test --release --offline -- --skip cpu::tests::finds_the_cores
      runHook postCheck
    '';

    installPhase = ''
      runHook preInstall
      mkdir -p "$out/bin" "$out/share/pyroclast/tools" "$out/share/licenses/pyroclast"
      install -Dm755 target/release/pyroclast "$out/bin/pyroclast"
      wrapProgram "$out/bin/pyroclast" \
        --set-default PYROCLAST_HIP "${rocmHip}/lib/libamdhip64.so" \
        --prefix PATH : "${lib.makeBinPath [ pythonWithPillow ]}"
      install -Dm644 tools/monitor.py "$out/share/pyroclast/tools/monitor.py"
      makeWrapper "${pythonWithPsutil}/bin/python3" "$out/bin/pyroclast-monitor" \
        --add-flags "$out/share/pyroclast/tools/monitor.py"
      install -Dm644 LICENSE "$out/share/licenses/pyroclast/LICENSE"
      runHook postInstall
    '';

    meta = {
      description = "From-scratch Rust/HIP LLM inference engine for AMD Radeon GPUs";
      homepage = "https://github.com/AlienTekOrigin/Pyroclast";
      license = lib.licenses.unfree;
      platforms = [ "x86_64-linux" ];
      mainProgram = "pyroclast";
    };
  }
  // lib.optionalAttrs (chips != null) {
    PYROCLAST_CHIPS = lib.concatStringsSep "," chips;
  }
)
