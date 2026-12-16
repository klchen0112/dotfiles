{
  den.aspects.julia.homeManager =
    { pkgs, ... }:
    {
      home.packages = with pkgs; [
        julia
      ];
    };
}
