{ den, inputs, ... }:
{
  flake-file.inputs = {
    llm-agents = {
      url = "github:numtide/llm-agents.nix";
      inputs.flake-parts.follows = "flake-parts";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.systems.follows = "systems";
    };
  };
  # 统一承接 `llm-agents` 的 shared-nixpkgs overlay 与通用运行时依赖（如 `bun`）。
  # 采用带 `key` 的模块写法，保证被多个 agent aspects（pi/codex/chatgpt）同时 include 时去重不叠加；
  # `cache.numtide.com` 已在 `modules/nix/caches.nix` 的 `nix-home` 全局声明，不在此重复。
  den.aspects.llm-agents.homeManager = {
    key = "dotfiles/llm-agents-hm";
    imports = [
      (
        { pkgs, ... }:
        {
          nixpkgs.overlays = [
            inputs.llm-agents.overlays.shared-nixpkgs
          ];
          home.packages = with pkgs; [
            bun
          ];
        }
      )
    ];
  };
}
