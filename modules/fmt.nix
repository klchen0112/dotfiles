{ inputs, ... }:
{
  flake-file.inputs = {
    flake-compat = {
      url = "github:edolstra/flake-compat";
      flake = false;
    };
    flake-utils = {
      url = "github:numtide/flake-utils";
      inputs.systems.follows = "systems";
    };
    git-hooks = {
      inputs.flake-compat.follows = "flake-compat";
      inputs.nixpkgs.follows = "nixpkgs";
      url = "github:cachix/git-hooks.nix";
    };
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };
  imports = [
    inputs.treefmt-nix.flakeModule
    inputs.git-hooks.flakeModule
  ];
  perSystem =
    {
      pkgs,
      ...
    }:
    {
      pre-commit.settings = {
        hooks.nixfmt.enable = true;
      };
      treefmt = {
        projectRootFile = "flake.nix";
        enableDefaultExcludes = true;
        programs.nixfmt.enable = true;
        programs.nixfmt.package = pkgs.nixfmt;
        programs.shellcheck.enable = true;
        programs.stylua.enable = true;
        programs.toml-sort.enable = true;
        programs.jsonfmt.enable = true;
        programs.yamlfmt.enable = true;
        programs.clang-format.enable = true;
        programs.just.enable = true;

        programs.ruff-format.enable = true;
        settings.global.excludes = [
          "archive/**"
          "*.org"
          "*.png"
          "*.conf"
          "*rc"
          "*/makefile"
          "*.age"
          "secrets/**"
          "docs/baselines/**"
          "*.md"
          "**/.gitignore"
          ".vscode/settings.json"
        ];
        settings.global.on-unmatched = "warn";
      };
    };
}
