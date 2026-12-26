{
  inputs,
  lib,
  withSystem,
  ...
}:
{
  flake-file.inputs = {
    pkgs-by-name-for-flake-parts = {
      url = "github:drupol/pkgs-by-name-for-flake-parts";
    };
    # Determinate Systems' weekly-updated nixpkgs (NixOS Weekly): one bump per week,
    # each revision adopted only after a 7-day cooldown. Published on FlakeHub.
    nixpkgs.url = "https://flakehub.com/f/DeterminateSystems/nixpkgs-weekly/0.1"; # Nix Packages
    nixpkgs-unstable.url = "git+https://github.com/nixos/nixpkgs?shallow=1&ref=nixpkgs-unstable"; # Nix Packages
    nixpkgs-stable.url = "git+https://github.com/nixos/nixpkgs?shallow=1&ref=release-26.05"; # Nix Packages
    # AMD TheRock ROCm 10.2.0 native Nix builds.
    # Do NOT add `inputs.*.follows`: `overlays.default` uses ROCn's own nixpkgs
    # pin so packages hit https://nix-cache.clhodapp.dev.
    rocn.url = "github:clhodapp/rocn";
  };
  imports = [
    inputs.pkgs-by-name-for-flake-parts.flakeModule
  ];

  perSystem =
    {
      system,
      ...
    }:
    {
      _module.args.pkgs = import inputs.nixpkgs {
        inherit system;
        config = {
          allowUnfree = true;
          allowUnsupportedSystem = false;
          # lutris 0.5.22's FHS env still pulls gtk2, which nixpkgs now flags as
          # broken (removal planned for NixOS 27.05). Keep evaluating until lutris
          # drops it: https://github.com/NixOS/nixpkgs/issues/410814
          problems.handlers."gtk+".broken = "warn";
        };
        overlays = [
          inputs.deploy-rs.overlays.default
        ]
        ++ lib.optionals (system == "x86_64-linux") [
          inputs.rocn.overlays.default
        ];
      };
      pkgsDirectory = ../pkgs/by-name;
      pkgsNameSeparator = "-";
    };
  flake = {
    overlays.default =
      _final: prev:
      withSystem prev.stdenv.hostPlatform.system (
        { config, ... }:
        {
          local = config.packages;
        }
      );
  };
}
