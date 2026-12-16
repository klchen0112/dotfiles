# Testing

## Test Strategy
本仓库采用面向 NixOS / nix-darwin / Home Manager 的分层校验金字塔，在重构前先在收敛接缝（Pinch Point）建立特征快照，再逐层推进：

1. **静态与格式校验（毫秒–秒级）**：`bash -n`、`shellcheck`、`nix fmt` / `treefmt` 检查脚本语法与 Nix/JSON/Shell 格式。
2. **Flake 生成一致性（秒级）**：`nix build --offline --no-link .#checks.x86_64-linux.check-flake-file` 校验 [flake.nix](file:///home/klchen/dotfiles/flake.nix) 与各模块 `flake-file.inputs` / `nixConfig` 完全一致。
3. **特征测试黄金快照（Pinch-point Golden Master）**：通过 [check-characterization.sh](file:///home/klchen/dotfiles/scripts/check-characterization.sh) 在离线环境下求值 `nixosConfigurations`（6 台可达主机）与 `darwinConfigurations.mbp-m1`（系统级），将核心选项与 `toplevel.drvPath` 锁定到 [phase1-snapshot.json](file:///home/klchen/dotfiles/docs/baselines/phase1-snapshot.json)。
   - **纯结构重构（Phase 2–3）**：要求无预期变更主机的快照 diff 严格为 `0`（或使用 `--semantic-only` 辅助区分仅 `.drvPath` 变化与语义变化）。
   - **定向行为/Bug 修复（Phase 4 / Phase 7）**：每步独立提交，并在更新对应快照字段后复核其他主机零漂移。
4. **目标构建与实机验证**：对核心代表主机（如 `a99r50`、`initIso`）执行按需构建或真机 `just switch`。

- **Benchmark / 度量基准工具**：[check-characterization.sh](file:///home/klchen/dotfiles/scripts/check-characterization.sh)（`nix eval --offline`）、`nix build --offline --no-link .#checks.x86_64-linux.check-flake-file`、`nix path-info -Sh`。
- **Legacy 安全网评分**：Phase 1 前为 **3 / 10**；建立本黄金快照安全网后达到 **8 / 10**（待补全 Backlog 与接入 CI 门禁后目标 **9 / 10+**）。

## Safety Net Map
| Module | Pinned behaviors | Test files | Gaps |
|---|---|---|---|
| `nixosConfigurations.{a99r50,a2700,i12400,sanjiao,init,initIso}` | 系统核心选项（`hostName`, `system`, `stateVersion`, `cudaSupport`, `kernelAttr`, `systemdBoot`, `mutableUsers`, `allowUsers`, `trustedUsers`, `substituters`, `buildMachines`, `disko`, `btrfsRollback`, `persistDirs`, `niri`, `nvidia`, `k3s`, `ociContainers`, `sessionVariables`, `sysPkgCount`, `toplevel.drvPath`）及 `klchen` Home Manager 状态（各角色开关、`skillsCount`, `orgWikiMcp`, `sshControlPath`, `hmPkgCount`, `activationNames`） | [check-characterization.sh](file:///home/klchen/dotfiles/scripts/check-characterization.sh)、[phase1-snapshot.json](file:///home/klchen/dotfiles/docs/baselines/phase1-snapshot.json) | 仅覆盖求值期配置与 derivation 拓扑，未实际在目标机器/VM 中启动运行 `activation` 或 systemd 服务 |
| `darwinConfigurations.mbp-m1`（系统级） | `primaryUser`, `stateVersion`, `distributedBuilds`, `buildMachines`, `homebrewCasksCount` | [check-characterization.sh](file:///home/klchen/dotfiles/scripts/check-characterization.sh)、[phase1-snapshot.json](file:///home/klchen/dotfiles/docs/baselines/phase1-snapshot.json) | 在 Linux 宿主机受 `paneru` 未缓存与 `init.el` 跨平台限制，尚未覆盖 `mbp-m1` 的 Home Manager 子树求值 |
| `flake.nix` 自动生成（`flake-file`） | [flake.nix](file:///home/klchen/dotfiles/flake.nix) 与模块内 `flake-file.inputs` / `nixConfig` 的等价性 | `.#checks.x86_64-linux.check-flake-file`（已集成于 [check-characterization.sh](file:///home/klchen/dotfiles/scripts/check-characterization.sh)） | 暂未自动检查 `flake.lock` 孤立/冗余节点或未消费 input |

## Characterization Backlog
- [ ] `wsl-nixos` 全量求值快照接入安全网 (high risk, P1, user + agent — 当前因本地 `/etc/nix/access-tokens.conf` 过期导致 GitHub 401 且 `nixos-wsl` tarball 未缓存而受阻；待本机执行 `just switch` 应用提交 `4b6edf4c` 并拉取缓存后补齐)
- [ ] `mbp-m1` Home Manager 子树求值快照在 macOS 实机补齐 (high risk, P2, user — 在 Linux 端受 `paneru` 未缓存与 `init.el` 平台不匹配限制)
- [ ] `scripts/iso-burn.sh` 模拟命令安全测试：覆盖分区路径、系统关键盘挂载、忙碌设备卸载失败与正常目标四类场景 (high risk, P1, agent — 计划于 Phase 7 落地)
- [ ] `scripts/create-subvolumes.sh` 模拟/干跑测试：覆盖错误设备、`subvolid=5` 校验、幂等重跑与 `DRY_RUN=1` 零写入 (high risk, P1, agent — 计划于 Phase 7 落地)
- [ ] [hermes-agent.nix](file:///home/klchen/dotfiles/modules/llm/agents/hermes-agent.nix) `hermesEnvAfterSops` 激活脚本测试：覆盖 `dry-run` 零写入、幂等覆盖与缺文件保留旧 `.env` (medium risk, P2, agent — `dry-run`/原子写入修复已于 Phase 4 落地，自动化脚本验证留待 Phase 7)

## CI Gates
- **仓库现有 `checks.x86_64-linux`**：`check-flake-file`（已验证通过）、`pre-commit`、`treefmt`（当前 `Justfile` 的 `deploy` 使用 `--skip-checks`，`lint` 直接改写文件且本地 `devShell` 未串联 hook）。
- **Phase 1 新增本地护栏**：重构期每次提交前必须执行 `bash scripts/check-characterization.sh`（同时跑通黄金快照对比与 `check-flake-file`）；在 Phase 8 将其及格式只读校验接入 `Justfile` 与标准 `nix flake check` 流程。
- **Phase 4 新增零告警门禁**：6 台可离线 NixOS 主机（`a99r50`、`a2700`、`i12400`、`sanjiao`、`init`、`initIso` + `isoImage`）与 `darwinConfigurations.mbp-m1` 求值 stderr 中的 `evaluation warning:` 数量必须保持 **`0`**。
