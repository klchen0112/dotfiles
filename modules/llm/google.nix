{
  den,
  inputs,
  ...
}:
{
  # OpenAI Codex CLI（https://github.com/openai/codex），由 llm-agents.nix 打包。
  #
  # `pkgs.llm-agents` 来自 llm-agents 的 shared-nixpkgs overlay。这个 overlay
  # 由本方面自己带上：它原先只住在 den.aspects.llm-agents 里，而那个是子方面
  # （`den.aspects.llm-agents.llm-agents`），只有 host 的 roles 写了
  # "llm-agents" 才生效；includes 里写 `<llm-agents>` 是空转。结果是没写这个
  # role 的 host（sanjiao/wsl/init）在 codex 这里 eval 直接报
  # `attribute 'llm-agents' missing`。
  #
  # 凭证与配置交给 codex 自己管理（$CODEX_HOME，默认 ~/.codex 下）。
  # 记忆服务的 stdio 桥由 Emacs 的 mcp-server-lib 提供，不单独打包。
  den.aspects.google.homeManager =
    {
      lib,
      pkgs,
      ...
    }:
    let
    in
    {
      nixpkgs.overlays = [
        inputs.llm-agents.overlays.shared-nixpkgs
      ];
      home.packages = [
        pkgs.llm-agents.antigravity-cli 
      ];
    };
}
