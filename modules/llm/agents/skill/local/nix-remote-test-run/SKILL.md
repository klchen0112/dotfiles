---
name: nix-remote-test-run
description: >-
  Execute a deploy-rs test profile to copy a locally built Nix package to a
  remote host and run it. Use when running, iterating, or cleaning up a remote
  deploy-rs package test (远程测试执行, 拷贝本地包, 远程执行).
metadata:
  keywords: "nix, deploy-rs, remote-test, run, execute, ssh, rollback, 远程测试执行, 拷贝本地包, 远程执行"
  tags: "nix, deploy-rs, testing"
  category: "nix"
---

# Nix Remote Test Run (deploy-rs)

Run a configured `deploy-rs` test profile (`.#<node>.<profile>`), diagnose transfer/activation failures, and clean up temporary profiles when done.

## 1. Deploy and run only the test profile

Always target `.#<node>.<profile>` so the host's `system` profile is not touched:

```bash
# If `deploy` is in PATH (e.g. inside devShell)
deploy --skip-checks .#<node>.<profile>

# Otherwise
nix run github:serokell/deploy-rs -- --skip-checks .#<node>.<profile>
```

Runtime flags:
- `--skip-checks` — skip pre-deployment flake checks for fast iteration.
- `--magic-rollback false` — optional for pure one-shot test commands where SSH canary rollback is unnecessary.
- `-i` / `--interactive` — preview the resolved deployment TOML before applying.
- `--remote-build` — build on the target host instead of locally.

## 2. Fix common transfer/activation failures

- **Unsigned local build rejected** (`cannot add path ... because it lacks a valid signature`): add `sshUser` to `trusted-users` in remote `/etc/nix/nix.conf` and restart `nix-daemon`, or sign locally (`nix store sign`) and add the public key to remote `trusted-public-keys`.
- **Non-NixOS remote `nix-daemon` missing from non-interactive SSH `PATH`** (`NixOS/nix#7508`): ensure `/nix/var/nix/profiles/default/bin` is reachable in non-interactive SSH sessions.

## 3. Report and clean up

- Report the remote command output, exit status, and whether rollback triggered.
- Remove temporary test profiles from the flake once testing finishes unless the user asks to keep them.

**Done when:** remote output and exit status are reported and temporary test profiles are cleaned up (or intentionally kept).
