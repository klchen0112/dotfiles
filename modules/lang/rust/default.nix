{
  den.aspects.rust.homeManager =
    { pkgs, ... }:
    {
      home.packages = with pkgs; [
        rust-analyzer
        cargo # rust package manager
        rustfmt
      ];
    };
}
