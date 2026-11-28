let
  nix_settings = {
    allow-import-from-derivation = true;
    accept-flake-config = true;
    auto-optimise-store = true;
    use-xdg-base-directories = true;

    substituters = [
      "https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store"
      "https://mirrors.cernet.edu.cn/nix-channels/store"
      "https://nix-community.cachix.org"
      "https://cache.nixos.org"
      "https://cache.lantian.pub/lantian"
    ];
    trusted-public-keys = [
      "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "lantian:WVGO7vsRMSEN+h7Lp7kv6SAmrkEXgUGbbXm7jMDjBuQ="
    ];
    trusted-substituters = [
      "https://mirrors.cernet.edu.cn/nix-channels/store"
      "https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store"
      "https://mirror.sjtu.edu.cn/nix-channels/store"
      "https://cache.nixos.org"
      "https://nix-community.cachix.org"
      "https://niri.cachix.org"
    ];
    extra-substituters = [
      "https://cuda-maintainers.cachix.org"
      "https://cache.numtide.com"
      "https://niri.cachix.org"
      "https://klchen0112.cachix.org"
      "https://cuda-maintainers.cachix.org"
      "https://deepseek-harness-nix.cachix.org"
    ];
    extra-trusted-public-keys = [
      "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
      "cache.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
      "cuda-maintainers.cachix.org-1:0dq3bujKpuEPMCX6U4WylrUDZ9JyUG0VpVZa7CNfq5E="
      "niri.cachix.org-1:Wv0OmO7PsuocRKzfDoJ3mulSl7Z6oezYhGhR+3W2964="
      "cuda-maintainers.cachix.org-1:0dq3bujKpuEPMCX6U4WylrUDZ9JyUG0VpVZa7CNfq5E="
      "deepseek-harness-nix.cachix.org-1:5NrkwLN9veNMhiINtU5ZeV4isXFhFsOwn6Ms7J1M+TA="
    ];

  };

  # GitHub token 由 sops 渲染到 /etc/nix/access-tokens.conf（见 github-token.nix），
  # 这里只引用路径，明文不进 /nix/store 和 world-readable 的 nix.conf。
  # 文件不存在时 `!include` 被静默忽略，所以首次激活前也能正常求值。
  extraOptions = ''
    !include /etc/nix/access-tokens.conf
  '';

in
{
  den.aspects.nix-home.homeManager = {
    nix.settings = nix_settings;
    nix.extraOptions = extraOptions;
  };
  den.aspects.nix = {
    darwin = {
      nix.settings = nix_settings;
      nix.extraOptions = extraOptions;
    };
    nixos = { pkgs, ... }: {
      nix.settings = nix_settings;
      nix.extraOptions = extraOptions;
      programs.nix-ld.enable = true;
      programs.nix-ld.libraries = with pkgs; [
        stdenv.cc.cc
        # zlib, glib, etc.
      ];

    };
  };
  flake-file.nixConfig = nix_settings // {
    lazy-trees = true;
    submodules = true;
  };
}
