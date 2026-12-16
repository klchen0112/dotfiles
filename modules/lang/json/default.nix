{
  den.aspects.json.homeManager =
    { pkgs, ... }:
    {
      home.packages = with pkgs; [
        jq
      ];
    };
}
