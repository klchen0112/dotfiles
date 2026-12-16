host := `hostname`

# Default command when 'just' is run without arguments
default:
    @just --list

# Update nix flake
[group('Main')]
update:
    nix flake update

# Format tracked files in place via treefmt
[group('dev')]
fmt:
    nix fmt

# Read-only format & shell lint check (never mutates tracked files)
[group('dev')]
lint:
    nix build --no-link ".#checks.$(nix eval --raw --impure --expr builtins.currentSystem).treefmt"
    shellcheck scripts/*.sh

# Run offline script tests, characterization snapshot, and flake-file check
[group('dev')]
test:
    bash scripts/test-scripts.sh
    bash scripts/check-characterization.sh

# Check nix flake (after local offline tests)
[group('dev')]
check:
    just test
    nix flake check

# Manually enter dev shell
[group('dev')]
dev:
    nix develop

# Activate the configuration
[group('Main')]
run:
    nix run

[group('dev')]
switch HOST=`hostname`:
    just switch-{{ os() }} "{{ HOST }}"

# macOS 构建命令
switch-macos HOST=`hostname`:
    sudo darwin-rebuild switch --flake .#"{{ HOST }}"

# NixOS 构建命令
switch-linux HOST=`hostname`:
    nixos-rebuild switch --sudo --flake .#"{{ HOST }}"

[group('dev')]
disko-install arg1:
    sudo nix --experimental-features "nix-command flakes" --accept-flake-config run --inputs-from . 'disko#disko-install' -- --write-efi-boot-entries --flake '.#init' --disk main {{ arg1 }}

# Build init live ISO image (output: result/iso/*.iso)
[group('dev')]
iso:
    nix build --accept-flake-config .#nixosConfigurations.initIso.config.system.build.isoImage

# Scan ISOs in result/iso/, let you pick one, then burn to a USB device (e.g. /dev/sdb).
[group('dev')]
iso-burn DEVICE:
    bash scripts/iso-burn.sh {{ DEVICE }}

# 新建 volume 阶段：按 disko.nix 的声明创建 + 挂载 btrfs subvolume（可只跑指定名字）
[group('dev')]
create-subvolumes *NAMES:
    sudo bash scripts/create-subvolumes.sh {{ NAMES }}

[group('dev')]
gen HOST='init':
    nixos-generate-config --root /tmp/config --no-filesystems
    cp /tmp/config/etc/nixos/hardware-configuration.nix ./modules/hosts/{{ HOST }}/

write:
    nix run .#write-flake

# Deploy with mandatory offline characterization + script safety gate
deploy *ARGS:
    just test
    deploy --skip-checks --interactive-sudo true {{ ARGS }}

# Deploy with full remote deploy-rs flake checks
deploy-strict *ARGS:
    deploy --interactive-sudo true {{ ARGS }}
