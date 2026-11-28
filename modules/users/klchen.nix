{
  den,
  inputs,
  lib,
  # deadnix: skip # enable <den/brackets> syntax for demo.
  __findFile,
  ...
}:
let
  # codex CLI / ChatGPT 桌面应用目前只装在 a99r50 / mbp-m1 上
  agentHosts = [
    "a99r50"
    "mbp-m1"
  ];
  keys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAGszCNQqxT1/s6sYjj1aewvCjaa3D7UwoOM7UD5K+ha klchen0112@mbp-m1"
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKx1SNaQZ6v1onDSGz1wNX1W3zIf2KkTERjKGC+k157D klchen@sanjiao"
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAII/c10VIo81cztYJza3e+l1JlwsTJQk1lhBOypGhYn3T klchen@a3400g"
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEG8gTw2jmEZ5Qs/KprEb5lWzYjflOQlmA6vjXqnq8Bu klchen@i12400"
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBxpox++VSFrTqPj8+Ixt99DdCeS5jDVpeX5rZ9fz5Il klchen@a99r50"
  ];
in
{
  den.aspects.klchen = {
    # 只有「这台机器上有 klchen」时才需要这些 host 级配置：
    # 用 `provides.to-hosts` 点名投递（den 0.19 是核心能力；0.20 起由
    # `den.batteries.mutual-provider` 负责接收，本仓库在 `den.default.includes`
    # 里已经 include 了 `<den/mutual-provider>`）。
    # 这样不会假定「所有 host 都有 klchen」。
    provides.to-hosts.nixos = {
      services.openssh.settings.AllowUsers = [
        "klchen"
        "remotebuild"
      ];
      # klchen 的公钥同时也是各 host root 的登录密钥（deploy-rs / 远程构建都用它）。
      users.users.root.openssh.authorizedKeys.keys = keys;
      nix.settings.trusted-users = [ "klchen" ];
      programs.bash.enable = true;
      # `home-manager.*` 是“有 HM 用户才存在”的 option：跟着这个投递走，
      # 没有 HM 用户的 host 就不会碰到它。
      home-manager.backupFileExtension = "hmbp";

      # 账号字段留在 nixos 类而不是 den 的 `user` 类：`user` 类同样会路由进
      # nix-darwin 的 users.users.<name>，那里没有 isNormalUser / extraGroups。
      users.users.klchen = {
        isNormalUser = true;
        initialHashedPassword = "$y$j9T$WX1yl8edHz32y77s640GV.$M1U0keGszxKa9efTMnTG/VJAIOqtDj0mPEToL6cBF13";
        extraGroups = [
          "audio"
          "input"
          "networkmanager"
          "sound"
          "tty"
          "wheel"
          "hermes"
          "docker"
        ];
      };
    };

    user = {
      createHome = true;
      openssh.authorizedKeys.keys = keys;
    };
    homeManager =
      {
        pkgs,
        lib,
        ...
      }:
      {
        nixpkgs.overlays = [
          inputs.self.overlays.default
        ];
        nixpkgs.config.allowUnfree = true;
        nix.settings.trusted-users = [ "klchen" ];
        home.username = lib.mkDefault " klchen";
        home.homeDirectory = lib.mkForce (
          if pkgs.stdenvNoCC.hostPlatform.isDarwin then "/Users/klchen" else "/home/klchen"
        );

        # npm global prefix (see ~/.npmrc: prefix=/home/klchen/.npm-global)
        home.sessionPath = [ "$HOME/.npm-global/bin" ];
        programs.git.settings.user = {
          name = "klchen0112";
          email = "klchen0112@gmail.com";
        };
        # hermes 默认关闭（见下方 includes 里的 <hermes>）：secret 只为它的
        # .env 服务，关了就不再往 ~/.config/sops-nix 渲染 token。
        # sops.secrets.hermes-env = {
        #   sopsFile = ../../secrets/klchen/hermes.yaml;
        #   format = "yaml";
        # };
      };
    provides.a99r50 = {
      homeManager = { ... }: {
        # sops.secrets.hermes-telegram-env = {
        #   sopsFile = ../../secrets/klchen/hermes-telegram.env;
        #   format = "dotenv";
        # };
        # sops.secrets.hermes-discord-env = {
        #   sopsFile = ../../secrets/klchen/hermes-discord.env;
        #   format = "dotenv";
        # };

        #programs.hermes-agent = {
        #  desktop.enable = true;
        #};
        #  services.hermes-agent = {
        #    enable = true;
        #    backend = {
        #      mode = "dashboard";
        #    };
        #    environmentFiles = [
        #      config.sops.secrets."hermes-telegram-env".path
        #      config.sops.secrets."hermes-discord-env".path
        #      config.sops.secrets."hermes-env".path
        #    ];
        #    settings.platforms = {
        #      telegram = {
        #        enabled = true;
        #      };
        #      discord = {
        #        enabled = true;
        #      };
        #    };
        #  };
      };
    };

    # 这里只放“写进来就生效”的方面：payload 挂在 class 键上
    # （homeManager / nixos / darwin / user…）。
    #
    # 写成 `den.aspects.X.X = {...}` 的则是子方面，只有 host 的
    # users.klchen.roles 里写了 "X"（经 den.schema.user.includes 的
    # roleClass forward）才会生效；在这里写 <X> 是空转。
    # kitty / ghostty / zsh / noctalia-shell 曾经就是这样“看着开了其实没开”
    # （i12400 的 includes 写了它们，但 programs.ghostty.enable 仍是 false）。
    # 想让某台机器用，去 modules/hosts/<host>/default.nix 的 roles 里加。
    includes = [

      <den/define-user>
      <den/primary-user>
      #      (den.provides.user-shell "nu")
    ]
    ++ [
      # <hmPlatforms>
      <stylix-home>
      <nushell>
      <bash>
      <starship>
      <utils>
      <git>
      <ssh>
      <nix-index>
      <nix-home>
      <skill>
      <k8s>
      <font-home>
      <sops-home>
      # llm-agents 的 overlay 由 codex / chatgpt / pi 各自带上，不靠 role。
      <codex>
      <org-wiki-mcp>
      <obsidian>
    ];
  };
}
