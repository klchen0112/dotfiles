{
  inputs,
  den,
  ...
}:
{
  flake-file.inputs = {
    den.url = "github:vic/den";
    flake-file.url = "github:vic/flake-file";
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
    };
    systems.url = "github:nix-systems/default";
    flake-utils = {
      url = "github:numtide/flake-utils";
    };
  };
  imports = [
    (inputs.flake-file.flakeModules.dendritic or { })
    (inputs.den.flakeModules.dendritic or { })
  ];
  # A standalone user@host home inherits the same per-host user includes.
  den.schema.home.includes = [
    ({ home, ... }: { includes = home.user.includes or [ ]; })
  ];

  den.migrations.user-host-content.acknowledged = true;
  _module.args.__findFile = den.lib.__findFile;
}
