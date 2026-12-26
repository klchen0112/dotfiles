{ ... }:
let
  owner = "klchen";
  serviceUser = "pyroclast";
  serviceGroup = "pyroclast";
  stateDir = "/var/lib/pyroclast";
  modelDir = "${stateDir}/models/qwen4-35b-a3b";
  modelFile = "${modelDir}/Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf";
  port = 8080;
  allowedHosts = [
    "i12400.klchen.duckdns.org"
    "192.168.0.199"
  ];
  # Headless host: lower the default 4 GiB desktop VRAM reserve to 2 GiB.
  reserve = 2;
  ctx = 262144;
in
{
  den.aspects.llm-pyroclast.nixos =
    {
      pkgs,
      ...
    }:
    let
      pyroclast-gfx1100 = pkgs.local.pyroclast.override {
        chips = [ "gfx1100" ];
      };
    in
    {
      environment.systemPackages = [
        pyroclast-gfx1100
      ];

      users.groups.${serviceGroup} = { };
      users.users.${serviceUser} = {
        isSystemUser = true;
        group = serviceGroup;
        home = stateDir;
        createHome = true;
        extraGroups = [
          "render"
          "video"
        ];
      };

      users.users.${owner}.extraGroups = [
        serviceGroup
        "render"
        "video"
      ];

      systemd.tmpfiles.rules = [
        "d ${stateDir}/models 2775 ${serviceUser} ${serviceGroup} -"
        "d ${modelDir} 2775 ${serviceUser} ${serviceGroup} -"
      ];

      networking.firewall.allowedTCPPorts = [
        port
        8082
        8083
      ];

      systemd.services.pyroclast = {
        description = "Pyroclast: local ROCm LLM inference server (Qwen4 35B-A3B UD-Q4_K_XL)";
        after = [ "network-online.target" ];
        wants = [ "network-online.target" ];
        wantedBy = [ "multi-user.target" ];
        unitConfig = {
          ConditionPathExists = modelFile;
          StartLimitIntervalSec = 300;
          StartLimitBurst = 5;
        };
        serviceConfig = {
          Type = "simple";
          User = serviceUser;
          Group = serviceGroup;
          SupplementaryGroups = [
            "render"
            "video"
          ];
          WorkingDirectory = modelDir;
          # Explicit --draft points to the model's built-in 4-bit MTP head so Pyroclast
          # does not auto-pick an incompatible Q8_0 mtp-*.gguf if placed in the same directory.
          ExecStart = "${pyroclast-gfx1100}/bin/pyroclast serve --model ${modelFile} --draft ${modelFile} --bind 0.0.0.0 --port ${toString port} --hosts ${builtins.concatStringsSep "," allowedHosts} --reserve ${toString reserve} --ctx ${toString ctx}";
          Restart = "on-failure";
          RestartSec = 5;
          TimeoutStartSec = 0;
          # Required for HIP page-locked host memory (hipHostRegister / hipHostMalloc).
          LimitMEMLOCK = "infinity";
          # Allows src/cpu.rs setpriority(-5) for low-jitter expert threads.
          AmbientCapabilities = [ "CAP_SYS_NICE" ];
          CapabilityBoundingSet = [ "CAP_SYS_NICE" ];
          NoNewPrivileges = true;
          PrivateTmp = true;
          ProtectSystem = "strict";
          ProtectHome = true;
          ReadOnlyPaths = [ stateDir ];
        };
      };
    };
}
