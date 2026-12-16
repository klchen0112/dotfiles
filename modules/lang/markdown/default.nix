{
  den.aspects.markdown.homeManager =
    { pkgs, ... }:
    {
      home.packages = with pkgs; [
        python312Packages.grip
      ];
    };
}
