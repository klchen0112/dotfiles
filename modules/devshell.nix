{ inputs, ... }:
{
  imports = [
    inputs.devshell.flakeModule
  ];

  flake-file.inputs = {
    devshell = {
      url = "github:numtide/devshell";
      inputs = {
        nixpkgs.follows = "nixpkgs";
      };

    };
  };

  perSystem =
    { pkgs, lib, ... }:
    let
      # ssh key → age 身份，运行时才读，不进 store。
      sopsAgeKey = pkgs.writeShellScript "sops-age-key" ''
        exec ${lib.getExe pkgs.ssh-to-age} -private-key -i "$HOME/.ssh/id_ed25519"
      '';
    in
    {
      devShells.default = pkgs.mkShell {
        name = "nixos-config-shell";
        meta.description = "Dev environment for nixos-config";
        packages =
          with pkgs;
          [
            just
            nil
            nix-output-monitor
            git
            ssh-to-age
            sops
            jq
            shellcheck
            nixfmt
          ]
          ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
            pkgs.deploy-rs.deploy-rs
          ];
        # sops 用的是 age 身份，本仓库的 age 密钥就是从 ssh key 来的。
        # 现算（不落盘）比维护一份 ~/.config/sops/age/keys.txt 副本更省事，
        # `sops edit secrets/klchen/...` 直接可用。
        # 用脚本包一层：sops 执行 SOPS_AGE_KEY_CMD 时是自己按空格切分后 exec，
        # 不过 shell，所以命令里不能有 $HOME 这种待展开的东西。
        # 注：故意不在 shellHook 中强制注入 config.pre-commit.installationScript，
        # 以免每次 `nix develop` 拉入整套 Python pre-commit 闭包；日常质量门禁统一走
        # `just test` / `just lint`（需要时可按需运行 `nix build .#checks.<sys>.pre-commit`）。
        shellHook = ''
          export SOPS_AGE_KEY_CMD=${sopsAgeKey}
        '';
      };
    };
}
