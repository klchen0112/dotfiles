# Architecture Optimization Plan

## Context
- **Started**: 2026-12-16
- **Mode**: `skills-installed`（所有核心阶段依赖的技能均已安装于 `/home/klchen/.gemini/config/skills/`）
- **System & Stack**: Nix Flakes（`flake-parts`、`den` v0.20+ 且已完成 `#694` 迁移、`flake-file`、`import-tree`、`home-manager`、`nix-darwin`、`disko`、`impermanence`、`sops-nix`、`deploy-rs`）；共管理 8 个主机目标（`a99r50`、`a2700`、`i12400`、`sanjiao`、`wsl-nixos`、`init`、`initIso`、`mbp-m1`）；`modules/` + `pkgs/` + `lib/` 共 150 个 `.nix` 文件（9,737 行），`flake.nix` 含 51 个根 inputs。
- **Intake Pain Points (Q1 = A, B, C, D)**:
  - **A**：`klchen.nix` `includes` + host `roles` 双开关带来的高心智负担与配置漂移；
  - **B**：历史死模块与冗余 flake inputs 过多；
  - **C**：跨主机大量复制粘贴（4 份 `disko.nix`、host 重复声明等）导致漏改/Bug 漂移；
  - **D**：未经测量的 `nix eval` / rebuild 耗时与闭包体积开销（`cudaSupport`、3 套 nixpkgs、51 个 inputs）。
- **Hot Paths & Modules in Scope**: `modules/den.nix`、`modules/defaults.nix`、`modules/users/klchen.nix`、`modules/hosts/*`（含 `disko.nix` 与 `init/*`）、`modules/pkgs.nix`、`modules/nix/*`、`modules/llm/*`、`Justfile`、`modules/devshell.nix`、`modules/fmt.nix`、`scripts/*`、`README.org`。
- **Carried-over Items from `docs/OPTIMIZATION-PLAN.md` (2026-11-14)**:
  - Hermes 激活脚本 `dry-run` 仍追加写入 `.env` 缺陷；
  - `scripts/iso-burn.sh` 与 `scripts/create-subvolumes.sh` 设备/挂载安全校验；
  - `Justfile`（`disko/latest` 未锁定、`lint` 会改文件、`gen` 旧路径、`deploy --skip-checks`）与 `modules/devshell.nix` / `modules/fmt.nix` 检查链路；
  - 远程构建平台声明缺陷（`a99r50`/`i12400` 的 `nix-builder` 用调用端平台）；
  - SSH `ControlPath` 缺失端口标识（`%C`）与 `.ssh/cm` 目录创建；
  - `init-base` 与 `init-storage` 拆分（去除 `initIso` 的 `mkForce` 与占位挂载）；
  - 本地推理服务 preset/缺模型容错与激活时机说明；
  - 过时的 `README.org` 与未经测量的 `cudaSupport`/inputs 审计。

## Phase Status
| Phase | Skill | Status | Artifact | Date |
|---|---|---|---|---|
| 1 | working-with-legacy-code | done | TESTING.md, TECH-DEBT.md, PERFORMANCE.md | 2026-12-16 |
| 2 | clean-architecture | done | ARCHITECTURE.md | 2026-12-16 |
| 3 | software-design-philosophy | done | TECH-DEBT.md | 2026-12-16 |
| 4 | refactoring-patterns | done | TECH-DEBT.md, TESTING.md | 2026-12-16 |
| 5 | system-design | done | PERFORMANCE.md, ARCHITECTURE.md | 2026-12-16 |
| 6 | ddia-systems | skipped: 本仓库为 Nix 声明式配置，无数据库/存储引擎/事务隔离层 | ARCHITECTURE.md, PERFORMANCE.md | 2026-12-16 |
| 7 | release-it | done | RELIABILITY.md | 2026-12-17 |
| 8 | pragmatic-programmer | done | PERFORMANCE.md, TECH-DEBT.md, TESTING.md | 2026-12-17 |
Statuses: pending · in-progress · awaiting-evidence · done · deferred: <reason> · skipped: <reason>
A phase parked at `awaiting-evidence` carries a Next Actions row naming the evidence owed, its owner,
and the date — otherwise the next session cannot tell what it is waiting for.

## Key Decisions
| Date | Phase | Decision | Rationale |
|---|---|---|---|
| 2026-12-16 | Intake | Q1 = A, B, C, D（四类痛点全部纳入范围） | 同时存在双开关心智负担、历史死模块/inputs、跨主机重复配置与求值/闭包成本问题，需先建安全网与基线再系统治理 |
| 2026-12-16 | Intake | Q2 = 选项 1（将 `klchen.nix` `includes` + host `roles` 双开关收敛为单一真源） | 消除双重登记与静默漂移；基础配置归入默认层，按主机开关功能仅在 host 侧声明一次（具体方案在 Phase 2 确定） |
| 2026-12-16 | Intake | Q3 = 选项 2（保守清理死模块：仅删除确认损坏/彻底废弃文件，其余保留或隔离归档） | 降低误删仍在偶发使用或参考配置的模块风险；具体清理与隔离清单在 Phase 3 确认 |
| 2026-12-16 | Intake | Q4 = 选项 1（执行 Phase 1→4 → 视数据做 Phase 5 → 精简版 Phase 7 → Phase 8；跳过 Phase 6；合并 `docs/OPTIMIZATION-PLAN.md` 遗留有效条目） | 在保持架构瘦身主线的同时，闭环脚本安全、远程构建、SSH 复用与 CI 护栏，避免两份计划并行 |
| 2026-12-16 | Intake | Q5 = 先提交工作树既有的 3 项未提交改动（`zen`、`google`、`flake.lock`） | 保持工作树干净，便于后续按阶段产生清晰、可回滚的原子提交 |
| 2026-12-16 | Phase 1 | D1 = 选项 1：6 台可离线 Linux 主机 + `mbp-m1` 系统级作为即刻安全网；`wsl-nixos` 与 `mbp-m1` HM 进 Characterization Backlog | 避免被未缓存 GitHub 401 阻塞结构阶段，同时锁定 7 个核心目标的行为 |
| 2026-12-16 | Phase 1 | D2 = 选项 1：以 `scripts/check-characterization.sh` + `check-flake-file` + `nix path-info` 为基准工具并采纳阶段预算（`a99r50` ≤25s, `sanjiao`/`initIso` ≤6s, warnings→0, 极简机剥离冗余服务, 重构期快照 diff=0） | 所有优化前后数据可复现、可比对，未改善基线的改动一律回退 |
| 2026-12-16 | Phase 1 | D3 = 选项 1：13 项既有缺陷原样锁定并记入 `TECH-DEBT.md`，不混入 Phase 1 修复；落地 3 份文档与只读快照脚本 | 遵循 `working-with-legacy-code` 的 cover-and-modify 原则，结构与行为变更分离 |
| 2026-12-16 | Phase 2 | P2-D1=1, P2-D2=1, P2-D3=1, P2-D4=1（详见 `ARCHITECTURE.md`） | 用原生 `users.<user>.includes` + `.homeManager` 消除双开关；剥离极简机重型服务、移除静默失效 `flatpak`；拆分纯结构（2A）与边界修复（2B）两批原子提交 |
| 2026-12-16 | Phase 2 | 桌面与 GPU 解耦：`niri` 剥离 NVIDIA 变量，抽取 GPU 无关 `linux-desktop-home` 供 `a99r50` 与 AMD `i12400` 共享 | 消除 `niri` 对 NVIDIA 硬件的隐式耦合及 `LIBVA_RIVER_NAME` 拼写错，`i12400` 保持当前等价并可两行启用 AMD Wayland 桌面 |
| 2026-12-16 | Phase 3 | P3-D0=1, P3-D1=1, P3-D2=1, P3-D3=1, P3-D4=1（详见 `TECH-DEBT.md` 与 `ARCHITECTURE.md`） | 用 `lib/mk-btrfs-impermanence.nix` 消除 4 份 `disko.nix` 重复并修复 `#3`/`#4`；保守删除 24 个破损/告警文件、归档历史配置至 `archive/`；拆分 `modules/llm/{serving,agents}` 并以 keyed module 收口 `llm-agents` overlay（`google.nix`/`twist.nix` WIP 保持原样未动） |
| 2026-12-16 | Phase 4 | P4-D1=1, P4-D2=1, P4-D3=1, P4-D4=1, P4-D5=1（详见 `TECH-DEBT.md` 与 `TESTING.md`） | 归位 `google.nix` 与清理各主机重复基线；修复 `#2` 远程构建平台、`#6` SSH `ControlPath`、`#7` 重复缓存、`#9` 漂移、`#11` Hermes `dry-run`/原子写入；通过 `nvtop` 与 `enableReleaseChecks = false` 将 `#10` 求值告警降为 `0` |
| 2026-12-16 | Phase 5 | 移除 `pkgs.nix` `perSystem` CUDA/死 overlay；删 4 个零消费 input 与收敛纯元依赖 `follows`；`emacs-twist`（~19.7s）保留在上游 `.emacs.d`（System Design 评分 `5/10 -> 9/10`） | 消融证实主瓶颈在 `.emacs.d` 上游求值（占桌面 HM 约八成），本仓通过保缓存收敛把 `flake.lock` 重复节点 `37 -> 19`、零漂移提速无桌面节点 `~21.8%` |
| 2026-12-17 | Phase 7 | 加固 `iso-burn.sh` 与 `create-subvolumes.sh`（`#12`）、补齐 11 项离线模拟测试 `scripts/test-scripts.sh`，并为 `vllm`/`strata`/`llama-cpp` 推理服务增加 `ConditionPathExists` 与 `StartLimitBurst` 熔断（`release-it` 评分 `4/10 -> 8.5/10`） | 在不改变现有正常推理服务行为与跨主机快照的前提下，消除误写系统盘/无 `subvolid=5`/忽略 `umount` 失败隐患并防止缺模型时的无限重启风暴 |
| 2026-12-17 | Phase 8 | 完成 `#13` 工具链与文档闭环：修复 `devshell.nix` 嵌套列表告警并加入 `jq`/`shellcheck`/`nixfmt`/`deploy-rs`、加固 `fmt.nix` 与 `Justfile`（只读 `lint` / `test` 门禁 / `--inputs-from` 锁定 `disko` / `gen` 新路径 / `deploy` 前置检查）、统一既有 5 文件格式、重写 `README.org` 并确立 `TECH-DEBT.md` 零告警与损坏即修治理纪律（`pragmatic-programmer` 评分 `4/10 -> 9/10`） | 让安全检查、只读 linting、文档与新主机脚手架真正变成日常低摩擦护栏，避免在 `devShell` 拉入重型 Python `pre-commit` 闭包的前提下保持全仓库 8 目标求值零告警与 `treefmt` 一次通过 |

## Next Actions
- [ ] 用户侧在方便时执行 `just switch` 刷新 `/etc/nix/access-tokens.conf`，再顺手补充 `wsl-nixos` 到特征快照（消除唯一本地 GitHub 401 阻断） (user, optional)
- [ ] 用户侧在下次 `just switch` / 重启并确认 `swapon --show` 只剩 `/.swapvol/swapfile` 后，手动执行 `sudo rm /partition-root/swapfile` 回收旧重复 swapfile 磁盘空间（`a99r50` 48G / `a2700` & `i12400` 32G） (user, optional)
- [ ] 按需为 `i12400` 开启 AMD Wayland 桌面（仅需在 [i12400/default.nix](file:///home/klchen/dotfiles/modules/hosts/i12400/default.nix) 中取消注释 `niri` 与 `linux-desktop-home`） (user, optional)
- [ ] 如后续需要将 `a99r50` 离线求值耗时从 ~30s 进一步压至 `≤ 25s`，可赴上游 [emacs-config](https://github.com/klchen0112/.emacs.d) 优化或预锁定 `emacs-twist` (user, optional)
- [ ] 如需补全 Darwin User 层快照，在 `mbp-m1` macOS 实机上运行离线 HM 求值并扩展 [check-characterization.sh](file:///home/klchen/dotfiles/scripts/check-characterization.sh) (user, optional)
