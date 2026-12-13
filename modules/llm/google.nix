{
  den,
  inputs,
  ...
}:
{
  den.aspects.google.google =
    {
      pkgs,
      ...
    }:
    {
      nixpkgs.overlays = [
        inputs.llm-agents.overlays.shared-nixpkgs
      ];
      home.packages = [
        pkgs.llm-agents.antigravity-cli
        pkgs.llm-agents.antigravity-hub
      ];
      programs.agent-skills.targets.antigravity = {
        enable = true;
        structure = "copy-tree"; # Antigravity 目录扫描可能跳过目录级 symlink，使用实体拷贝
      };
    };
}
