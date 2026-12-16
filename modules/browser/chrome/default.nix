{
  den.aspects.chrome.homeManager =
    {
      pkgs,
      ...
    }:
    {
      programs.google-chrome = {
        enable = pkgs.stdenv.hostPlatform.isLinux;
      };
    };
}
