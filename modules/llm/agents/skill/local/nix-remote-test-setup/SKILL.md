---
name: nix-remote-test-setup
description: >-
  Generate an isolated deploy-rs test profile in a Nix flake for a local
  package (activate.custom / activate.profile / activate.noop). Use when
  adding or editing remote test config on NixOS or non-NixOS hosts
  (生成远程测试配置, deploy-rs 配置, 单包部署配置).
metadata:
  keywords: "nix, deploy-rs, remote-test, setup, config, activate.custom, activate.profile, activate.noop, 生成远程测试配置, 单包部署配置"
  tags: "nix, deploy-rs, config"
  category: "nix"
---

# Nix Remote Test Setup (deploy-rs)

Add an isolated `deploy-rs` test profile to a Nix flake so a locally built package can be deployed and tested without touching `profiles.system`.

## 1. Inspect target and flake

- Identify `hostname`, `sshUser`, `user`, and target system (`x86_64-linux`, `aarch64-linux`, etc.).
- Locate existing `deploy.nodes` definitions (e.g. `flake.nix` or `modules/deploy-rs.nix`).
- Confirm local build system matches target OS/arch (use `pkgsCross`, `boot.binfmt.emulatedSystems`, or `nix.linux-builder`, or plan to pass `--remote-build` when running).

## 2. Declare an isolated test profile

Add a dedicated profile under `deploy.nodes.<node>.profiles.<profile>`. Works on NixOS and non-NixOS hosts with Nix installed, including non-root users.

Activation helpers under `deploy-rs.lib.<system>.activate`:
- `activate.custom <drv> "<cmd>"` — copy closure and execute `<cmd>` remotely with cwd and `$PROFILE` set to the store path (default for test binaries).
- `activate.profile <drv>` — install a package or `buildEnv` into the remote user's Nix profile.
- `activate.noop <drv>` — copy closure and update the profile link without running a command.

```nix
deploy.nodes.test-box = {
  hostname = "remote-host";
  sshUser = "user";
  user = "user";
  autoRollback = true;
  magicRollback = true;
  profiles.my-test.path =
    deploy-rs.lib.x86_64-linux.activate.custom pkgs.my-pkg "./bin/my-bin";
};
```

## 3. Verify evaluation only

```bash
nix eval .#deploy.nodes.<node>.profiles.<profile>.path.drvPath
```

**Done when:** the test profile evaluates cleanly to a derivation path and existing `profiles.system` entries are untouched.
