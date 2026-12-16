{
  den.aspects.csharp.homeManager =
    { pkgs, ... }:
    {
      home.packages = with pkgs; [ dotnet-runtime_8 ];
    };
}
