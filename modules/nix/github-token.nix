{
  # GitHub token 给 nix 本体用（`nix flake update`、`builtins.fetchGit`、
  # `fetchFromGitHub` 的 api.github.com 限流）。
  #
  # 不用 `nix.settings.access-tokens`：那会把明文 token 写进 world-readable 的
  # /etc/nix/nix.conf 并且进 /nix/store。这里让 sops-nix 在激活时渲染一个 0440
  # 的文件，再由 nix.conf 里的 `!include` 引进来。
  #
  # `!include` 指向不存在的文件时会被静默忽略，所以第一次 switch（此时
  # sops 还没跑过）不会先把 nix 卡死。
  den.aspects.nix-github-token.nixos =
    { config, ... }:
    {
      sops.secrets.github-token = {
        sopsFile = ../../secrets/klchen/github.yaml;
        format = "yaml";
      };

      sops.templates."nix-access-tokens" = {
        path = "/etc/nix/access-tokens.conf";
        owner = "root";
        # root 读：nix-daemon 与 `nixos-rebuild`（经 sudo）；klchen 读：自己的 nix。
        group = "wheel";
        mode = "0440";
        content = ''
          access-tokens = github.com=${config.sops.placeholder."github-token"}
        '';
      };
    };
}
