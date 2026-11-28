{ den, ... }:
{
  flake-file.inputs = {
    llm-agents = {
      url = "github:numtide/llm-agents.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };
  # 这个方面只负责缓存与通用依赖；`pkgs.llm-agents` 的 overlay 由真正用它的
  # 方面（codex / chatgpt / pi）各自带上——它是个*子方面*，只能靠 host 的 role
  # 激活，放在这里等于要求每个 host 都写 role "llm-agents"，漏一个就 eval 失败。
  den.aspects.llm-agents = {
    llm-agents = { pkgs, ... }: {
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
