{ den, ... }:
{
  flake-file.inputs = {
    llm-agents = {
      url = "github:numtide/llm-agents.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };
  # 这个方面只负责缓存与通用依赖；`pkgs.llm-agents` 的 overlay 由真正用它的
  # 方面（codex / chatgpt / pi / google）各自带上，避免未启用 llm-agents 的主机 eval 失败。
  den.aspects.llm-agents = {
    homeManager = { pkgs, ... }: {
      nix.settings = {
        extra-substituters = [
          "https://cache.numtide.com"
        ];
        extra-trusted-public-keys = [
          "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
          "cache.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
        ];
      };
      home.packages = with pkgs; [
        bun
        #llm-agents.dsh
        # graphify
        # hermes-agent is provided by programs.hermes-agent (home-manager module) above
        # opencode
      ];
    };
  };
}
