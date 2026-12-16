{
  den.aspects.yaml.homeManager =
    { pkgs, ... }:
    {
      home.packages = with pkgs; [
        yaml-language-server
      ];
    };
}
