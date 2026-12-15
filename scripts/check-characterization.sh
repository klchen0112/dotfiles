#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
BASELINE="$ROOT/docs/baselines/phase1-snapshot.json"

mode="verify"
semantic_only=0
skip_flake_check=0

usage() {
  cat <<'EOF'
Usage: check-characterization.sh [OPTIONS]

Read-only characterization harness for NixOS/Darwin configurations.

Options:
  --update            Regenerate docs/baselines/phase1-snapshot.json
  --semantic-only     Strip drvPath fields before diffing (verify mode)
  --skip-flake-check  Skip building .#checks.x86_64-linux.check-flake-file
  -h, --help          Show this help message
EOF
}

while (($# > 0)); do
  case "$1" in
    --update)
      mode="update"
      ;;
    --semantic-only)
      semantic_only=1
      ;;
    --skip-flake-check)
      skip_flake_check=1
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
  shift
done

for cmd in nix jq diff; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "Missing required command: $cmd" >&2
    exit 1
  fi
done

tmp_dir="$(mktemp -d)"
trap 'rm -rf -- "$tmp_dir"' EXIT

nixos_apply='
allHosts:
let
  hosts = builtins.removeAttrs allHosts [ "wsl-nixos" ];
in
builtins.mapAttrs (
  _name: h:
  let
    c = h.config;
    hm = (c.home-manager.users or { }).klchen or null;
    diskMain = (c.disko.devices.disk or { }).main or { };
    rootContent = (((diskMain.content or { }).partitions or { }).root or { }).content or { };
    hasNvidia = builtins.elem "nvidia" (c.services.xserver.videoDrivers or [ ]);
    rollbackSvc = (c.boot.initrd.systemd.services or { }).my-btrfs-backup or { };
    rollbackEnabled = rollbackSvc.enable or false;
  in
  {
    hostName = c.networking.hostName;
    system = c.nixpkgs.hostPlatform.system;
    stateVersion = c.system.stateVersion;
    cudaSupport = h.pkgs.config.cudaSupport or false;
    rocmSupport = h.pkgs.config.rocmSupport or false;
    kernelAttr = c.boot.kernelPackages.kernel.pname or null;
    systemdBoot = c.boot.loader.systemd-boot.enable;
    mutableUsers = c.users.mutableUsers;
    allowUsers = c.services.openssh.settings.AllowUsers or [ ];
    trustedUsers = c.nix.settings.trusted-users or [ ];
    substitutersCount = builtins.length (c.nix.settings.substituters or [ ]);
    extraSubstituters = c.nix.settings.extra-substituters or [ ];
    extraTrustedKeysCount = builtins.length (c.nix.settings.extra-trusted-public-keys or [ ]);
    nixLd = c.programs.nix-ld.enable;
    distributedBuilds = c.nix.distributedBuilds;
    buildMachines = map (m: { inherit (m) hostName sshUser system; }) (c.nix.buildMachines or [ ]);
    klchenNormal = (c.users.users.klchen or { }).isNormalUser or null;
    klchenGroups = (c.users.users.klchen or { }).extraGroups or [ ];
    rootSystem = (c.users.users.root or { }).isSystemUser or null;
    rootKeysCount = builtins.length (((c.users.users.root or { }).openssh or { }).authorizedKeys.keys or [ ]);
    diskoEnable = c.disko.enableConfig or null;
    diskoDevice = diskMain.device or null;
    diskoSubvols = builtins.attrNames (rootContent.subvolumes or { });
    hasRootSwap = rootContent ? swap;
    btrfsRollback = rollbackEnabled;
    btrfsDeleteRecursive =
      if rollbackEnabled then
        (builtins.match ".*delete -R.*" (rollbackSvc.script or "") != null)
      else
        null;
    persistDirs = map (d: d.directory) (((c.environment.persistence or { })."/persist" or { }).directories or [ ]);
    niriEnable = (c.programs.niri or { }).enable or false;
    nvidiaOpen = if hasNvidia then c.hardware.nvidia.open else null;
    networkmanager = c.networking.networkmanager.enable;
    bluetooth = c.hardware.bluetooth.enable;
    upower = c.services.upower.enable;
    k3sEnable = c.services.k3s.enable;
    k3sRole = c.services.k3s.role;
    ociContainers = builtins.attrNames (c.virtualisation.oci-containers.containers or { });
    gameSteam = c.programs.steam.enable;
    sessionVarsKeys = builtins.attrNames (c.environment.sessionVariables or { });
    hasLibvaTypo = (c.environment.sessionVariables or { }) ? LIBVA_RIVER_NAME;
    sysPkgCount = builtins.length c.environment.systemPackages;
    drvPath = c.system.build.toplevel.drvPath;
    hm =
      if hm == null then
        null
      else
        {
          username = hm.home.username;
          homeDirectory = hm.home.homeDirectory;
          stateVersion = hm.home.stateVersion;
          stylixEnable = (hm.stylix or { }).enable or false;
          emacsTwist = (hm.programs.emacs-twist or { }).enable or false;
          ghostty = hm.programs.ghostty.enable;
          kitty = hm.programs.kitty.enable;
          vscode = hm.programs.vscode.enable;
          zen = (hm.programs.zen-browser or { }).enable or false;
          noctalia = (hm.programs.noctalia or { }).enable or false;
          fcitx5 = hm.i18n.inputMethod.enable;
          syncthing = hm.services.syncthing.enable;
          aria2Conf = (hm.xdg.configFile or { }) ? "aria2/aria2.conf";
          zsh = hm.programs.zsh.enable;
          nushell = hm.programs.nushell.enable;
          bash = hm.programs.bash.enable;
          flatpak = (hm.services.flatpak or { }).enable or false;
          dsh = (hm.programs.dsh or { }).enable or false;
          pi = (hm.my.pi or { }).enable or false;
          hermes = (hm.services.hermes-agent or { }).enable or false;
          orgWikiMcp = (hm.systemd.user.services or { }) ? org-wiki-mcp;
          uvToml = (hm.xdg.configFile or { }) ? "uv/uv.toml";
          skillsCount = builtins.length (((hm.programs.agent-skills or { }).skills or { }).enable or [ ]);
          antigravityTarget = ((((hm.programs.agent-skills or { }).targets or { }).antigravity or { }).enable or false);
          piTarget = ((((hm.programs.agent-skills or { }).targets or { }).pi or { }).enable or false);
          sshControlPath = builtins.match ".*ControlPath ([^\n]+).*" (hm.home.file.".ssh/config".text or "");
          hmPkgCount = builtins.length hm.home.packages;
          activationNames = builtins.attrNames (hm.home.activation or { });
        };
  }
) hosts
'

darwin_apply='
c:
{
  primaryUser = c.system.primaryUser;
  stateVersion = c.system.stateVersion;
  distributedBuilds = c.nix.distributedBuilds;
  buildMachines = map (m: { inherit (m) hostName sshUser system; }) (c.nix.buildMachines or [ ]);
  homebrewCasksCount = builtins.length (c.homebrew.casks or [ ]);
}
'

run_eval() {
  local out_file="$1"
  local err_file="$2"
  shift 2
  if ! nix eval --offline --json "$@" >"$out_file" 2>"$err_file"; then
    cat -- "$err_file" >&2
    return 1
  fi
}

echo "Evaluating nixosConfigurations (excluding wsl-nixos)..."
run_eval "$tmp_dir/nixos.json" "$tmp_dir/nixos.stderr" "$ROOT#nixosConfigurations" --apply "$nixos_apply"

echo "Evaluating darwinConfigurations.mbp-m1 (system-level)..."
run_eval "$tmp_dir/darwin.json" "$tmp_dir/darwin.stderr" "$ROOT#darwinConfigurations.mbp-m1.config" --apply "$darwin_apply"

echo "Evaluating checks.x86_64-linux..."
run_eval "$tmp_dir/checks.json" "$tmp_dir/checks.stderr" "$ROOT#checks.x86_64-linux" --apply builtins.attrNames

current_file="$tmp_dir/current.json"
jq -s -S '{nixos: .[0], darwin_mbp_m1_system: .[1], checks_x86_64_linux: .[2]}' \
  "$tmp_dir/nixos.json" "$tmp_dir/darwin.json" "$tmp_dir/checks.json" >"$current_file"

if [[ "$mode" == "update" ]]; then
  mkdir -p -- "$(dirname -- "$BASELINE")"
  cp -- "$current_file" "$BASELINE"
  echo "Updated characterization baseline: $BASELINE"
  exit 0
fi

if [[ ! -f "$BASELINE" ]]; then
  echo "Baseline not found: $BASELINE (run with --update first)" >&2
  exit 1
fi

if [[ "$semantic_only" -eq 1 ]]; then
  jq -S 'del(.nixos[].drvPath)' "$BASELINE" >"$tmp_dir/expected.json"
  jq -S 'del(.nixos[].drvPath)' "$current_file" >"$tmp_dir/actual.json"
else
  cp -- "$BASELINE" "$tmp_dir/expected.json"
  cp -- "$current_file" "$tmp_dir/actual.json"
fi

if ! diff -u "$tmp_dir/expected.json" "$tmp_dir/actual.json"; then
  echo "ERROR: characterization snapshot drifted from $BASELINE" >&2
  exit 1
fi
echo "Characterization snapshot: PASS (diff=0)"

if [[ "$skip_flake_check" -eq 0 ]]; then
  echo "Running check-flake-file..."
  nix build --offline --no-link "$ROOT#checks.x86_64-linux.check-flake-file"
  echo "check-flake-file: PASS"
fi
