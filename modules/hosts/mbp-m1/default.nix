let
  machine = "mbp-m1";
in
{
  inputs,
  den,
  ...
}:
{
  #  sshKey = [    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIC9ZvdIrZP9su70iBKgCB0QOY0kL9Z9qu3B9Of05VS5a"];
  den.hosts.aarch64-darwin.${machine} = {
    users.klchen.includes = with den.aspects; [
      emacs-twist
      ghostty
      kitty
      vscode
      inputmethod
      zen
      paneru
      zsh
      python
      syncthing
      aria2
      # hermes 默认关闭，需要时再打开
      # hermes
      pi
      llm-agents
      skill
      org-wiki-mcp
      # chatgpt
      dsh
    ];
  };

  den.homes.aarch64-darwin."klchen@${machine}".includes = [
    {
      homeManager =
        { lib, pkgs, ... }:
        {
          nix.package = lib.mkDefault pkgs.nix;
        };
    }
  ];

  den.aspects.${machine} = {
    includes = with den.aspects; [
      homebrew
      stylix
      nix
      a99r50.nix-builder
      i12400.nix-builder
    ];
    darwin =
      { pkgs, lib, ... }:
      {
        system.primaryUser = "klchen";
        homebrew.casks = [ "chatgpt" ];
        ids.gids.nixbld = 30000;
        imports = [
          inputs.srvos.darwinModules.mixins-terminfo

        ];
      };
  };
}
