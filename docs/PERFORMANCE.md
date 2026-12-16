# Performance

## Baselines & Budgets
基线采集日期：**2026-12-16**（对应提交 `3904e01a`，测量条件：本地离线热缓存 `nix eval --offline` / `nix path-info -Sh`）。

| Metric (p50/p95, throughput, cost) | Baseline (2026-12-16) | Budget | Gate |
|---|---|---|---|
| `a99r50` `config.system.build.toplevel.drvPath` 离线求值耗时 | `30,044 ms`（`30.0s`） | `≤ 25,000 ms`（当前上游 `.emacs.d` twist 占 ~19.7s，不以牺牲 cachix 命中为代价强拆） | `nix eval --offline` / `just test` |
| `sanjiao` `config.system.build.toplevel.drvPath` 离线求值耗时 | `7,948 ms`（`7.9s`） | `≤ 7,000 ms`（实测稳定 ~6.2–6.5s） | `nix eval --offline` / `just test` |
| `initIso` `config.system.build.isoImage.drvPath` 离线求值耗时 | `7,400 ms`（`7.4s`） | `≤ 7,000 ms`（实测稳定 ~6.6–6.7s） | `nix eval --offline` / `just test` |
| `mbp-m1` Darwin 系统级部分属性求值耗时（Linux 端） | `3,666 ms`（`3.7s`） | `≤ 4,000 ms` | `nix eval --offline` |
| `devShells.x86_64-linux.default.drvPath` 离线求值耗时 | `4,303 ms`（`4.3s`，含 nested list 告警） | `≤ 4,500 ms` 且零告警（Phase 8 实测 `4,146 ms` / 0 告警） | `nix eval --offline` |
| `a99r50` 系统闭包体积（`/run/current-system` / `./result`） | `27.2 GiB` / `28.2 GiB` | 记录并防止无故膨胀（不强降 CUDA/桌面核心功能） | `nix path-info -Sh` |
| 极简机（`initIso` / `init` / `sanjiao`）HM 包数与常驻服务 | `59` HM pkgs / `99` skills / `org-wiki-mcp = true` | 默认移除 `org-wiki-mcp` 与 99 skills，仅保留极简基础环境（现 `57` / `0` / `false`） | `just test`（[check-characterization.sh](file:///home/klchen/dotfiles/scripts/check-characterization.sh)） |
| 全仓可离线目标 + `devShell` 求值 warnings 总数 | `12` 条 + `devShell` 1 条 | `0` 条（强制零告警门禁） | `just lint` + `just test` 门禁 |
| `flake.lock` 重复节点 / 总节点 / 根 inputs | `37` 重复 / `128` 总节点 / `51` 根 inputs | `19` 重复 / `108` 总节点 / `47` 根 inputs（保缓存收敛） | `jq` 锁统计 |
| 结构重构期与提交流程快照 diff | `0`（基线 `3904e01a`） | `0`（结构与格式提交严格为 0；`just deploy` 前置强制检查） | `just test` |

## Load Reality
本系统为多主机、跨平台个人基础设施与开发工作站配置仓库（非高并发在线 Web 服务），其“负载特征”体现为求值规模、闭包传播与维护变更频率：
- **配置规模**：`modules/` + `pkgs/` + `lib/` 经清理与抽取深模块后由 **150 个 `.nix` 文件 / 9,737 行** 收敛至 **93 个文件 / 6,970 行**（文件数 `-38.0%`、代码行 `-28.4%`）；[flake.nix](file:///home/klchen/dotfiles/flake.nix) 从 **51 -> 47 个根 inputs**，[flake.lock](file:///home/klchen/dotfiles/flake.lock) 从 **128 -> 108 节点**（重复节点 `37 -> 19`）。
- **目标主机矩阵（8 个目标）**：
  - 主力 CUDA 桌面工作站：`a99r50`（`x86_64-linux`，218 system pkgs / 104 HM pkgs，闭包 `27.2–28.2 GiB`）
  - 辅助服务器/节点：`a2700`（181 sys / 77 HM）、`i12400`（175 sys / 80 HM）、`sanjiao`（176 sys / 59 HM）
  - 特殊环境：`init`（137 sys / 59 HM）、`initIso`（131 sys / 59 HM）、`wsl-nixos`、`mbp-m1`（`aarch64-darwin`，21 Homebrew casks）
- **变更频率**：每周跟随 `nixpkgs-weekly`（及 GitHub Action 自动更新 `flake.lock`），高频增改 `modules/llm/`（AI Agents、Skills、本地推理容器）与工作站桌面配置。

## Profile Findings
| Hotspot | Evidence (profiler/APM) | Suspected cause | Fix | Status |
|---|---|---|---|---|
| `a99r50` 求值耗时远高于无桌面主机 | 消融实测：`a99r50` OS/kernel `4,350 ms` vs HM `25,716 ms`（`home.packages` 占 `21,120 ms`）；`a2700` 非 Emacs 72 包仅 `5,061 ms`，而 5 个 Emacs/twist 包高达 `19,749 ms`；无 Emacs 的 `sanjiao` 现为 `6,217 ms` | Amdahl 定律定位主瓶颈在上游 [emacs-config](https://github.com/klchen0112/.emacs.d) 的 `emacs-twist` 依赖求解（占桌面工作站总耗时 ~50–65%），非本仓模块/overlays 所致 | 保持本仓不擅动上游；触发条件：若后续需将 `a99r50` 压至 `≤ 25s`，需在上游 `.emacs.d` 优化或预锁定 `twist` | analyzed-upstream |
| 极简/服务器主机携带过多 HM 负载 | `initIso`、`init`、`sanjiao` 实测均有 `hmPkgCount = 59`、`skillsCount = 99`、`orgWikiMcp = true` | [klchen.nix](file:///home/klchen/dotfiles/modules/users/klchen.nix#L138-L190) 将 `<skill>`、`<org-wiki-mcp>`、`<utils>` 等无条件作为普通 `.homeManager` class include，穿透到所有带 `klchen` 的主机 | Phase 2 拆分“全主机极简基线”与“工作站/Agent 按需组合”（已剥离 `skill`/`org-wiki-mcp`，`skills=0`、`orgWikiMcp=false`、`hmPkg=57`） | done（Phase 2，2026-12-16） |
| `flake.lock` 存在大量重复节点 | `128 -> 108` 总节点、`51 -> 47` 根 inputs、`37 -> 19` 重复节点 | 删除 4 个零消费 input（`flake-utils`、`emacs-overlay`、`noctalia-shell`、归档 `flatpak` 对应 `nix-flatpak`）并为 `hermes-agent`/`llama-cpp*`/`llm-agents`/`nix-cachyos-kernel`/`paneru`/`stylix`/`emacs-config` 补齐纯元依赖 `follows`（`flake-parts`/`systems`/`import-tree`） | 在不给 `deepseek-harness`/`nix-cachyos-kernel`/`nixos-hardware` 加 `nixpkgs.follows` 保缓存的前提下离线收敛，所有主机 `drvPath` 零漂移 | done（Phase 5，2026-12-16） |
| `modules/pkgs.nix` 中 `stable`/`unstable` overlay 与 `cudaSupport` 范围 | `grep` 实测全库 `pkgs.stable` / `pkgs.unstable` 引用为 **0**；`perSystem` 原全局带 `cudaSupport = true` | 仅 `a99r50` 需 CUDA；`nixpkgs-stable`/`nixpkgs-unstable` 仍供 `nix.nix` `nix-path` 与 `niri` `follows` 使用，但 `perSystem` 的两套 `pkgs` overlay 无消费者 | Phase 5 移除 `perSystem` 的 `cudaSupport`/`cudaVersion` 与 `stable`/`unstable` overlay，所有主机 `diff=0` | done（Phase 5，2026-12-16） |
| `brew-nix` 是否为死依赖 | 全库 `grep` 实测 [ghostty/default.nix](file:///home/klchen/dotfiles/modules/terminal-emulator/ghostty/default.nix#L17) 正在消费 `pkgs.brewCasks.ghostty` | **推翻此前猜测**：`brew-nix` 仍在 Darwin 下被活跃使用，不可删除 | 保留 `brew-nix`（仅注意隔离/清理不用的 `hammerspoon` 对它的引用） | verified-keep |
| `hmPlatforms` 转发层（`hmLinux`/`hmDarwin`） | 全库 `grep` 实测 `hmLinux` / `hmDarwin` 出现 **0** 次 | 已被各模块直接写 `pkgs.stdenv.hostPlatform.isDarwin` 取代 | Phase 2/3 删除 [den.nix](file:///home/klchen/dotfiles/modules/den.nix#L25-L42) 中的死转发层 | done（Phase 2，2026-12-16） |
| `pkgs/by-name/` 冗余本地包 | 10 个包中 `graphify`（触发 `__structuredAttrs` 告警）、`Jigmo`、`pragmasevka-nerd`、`sf-mono-liga`、`SF-Pro`、`sf-symbols` 为 **0 引用**；`hammerspoons`、`sketchybarhelper` 仅被未引用模块引用 | 历史字体与实验包未随模块停用一起清理 | Phase 3 已删除告警死包 `graphify`，并将 7 个 0 引用历史包归档至 `archive/pkgs/by-name/`（保留 `org-reminders` 与 `rime-combo-snow-pinyin`） | done（Phase 3，2026-12-16） |

## Optimization Ledger
> Phase 1 仅完成基线采集；自 Phase 3–5 起，所有性能优化改动必须登记改动前/后实测数据，未改善基线的改动一律回退。

| Change | Before | After | Verdict (keep/revert) | Date |
|---|---|---|---|---|
| 清理 0 引用死包 `graphify`、替换 `nvtopPackages` → `nvtop` 并配置 `stylix.enableReleaseChecks = false`（Phase 3–4） | 6 台可离线 NixOS 主机共 `12` 条求值警告 | `0` 条 `evaluation warning:`（6 台 NixOS `toplevel` + `initIso.isoImage` + `mbp-m1` 实测） | keep | 2026-12-16 |
| Phase 2–4 架构收敛与死模块清理对全仓离线求值耗时累计影响 | `a99r50` `30,044 ms`、`sanjiao` `7,948 ms`、`initIso` `7,400 ms`、`mbp-m1` `3,666 ms`、`devShell` `4,303 ms` | `a99r50` `28,961 ms`（-3.6%）、`sanjiao` `6,370 ms`（-19.9%）、`initIso` `6,597 ms`（-10.9%）、`mbp-m1` `3,464 ms`（-5.5%）、`devShell` `4,030 ms`（-6.3%） | keep | 2026-12-16 |
| Commit 5A：移除 [pkgs.nix](file:///home/klchen/dotfiles/modules/pkgs.nix) `perSystem` `cudaSupport` 与 0 引用 `stable`/`unstable` overlay | `devShell` `4,030 ms`（全局带无效 CUDA 与两套 `nixpkgs` 入口） | `devShell` `4,149 ms`，全主机快照 `PASS (diff=0)` | keep | 2026-12-16 |
| Commit 5B：清理 4 个零消费 flake input 并收敛纯元依赖 `follows` | `51` 根 inputs / `128` 节点 / `37` 重复节点；`sanjiao` `6,370 ms` | `47` 根 inputs / `108` 节点 / `19` 重复节点；`a99r50` `29,406 ms`、`sanjiao` `6,217 ms`、`initIso` `6,595 ms`、`mbp-m1` `3,462 ms`、`devShell` `4,025 ms`、`diff=0` | keep | 2026-12-16 |
| Phase 7–8 终版全量复测（[devshell.nix](file:///home/klchen/dotfiles/modules/devshell.nix) 去嵌套列表 + `deploy-rs`/`jq`/`shellcheck`/`nixfmt`；[vllm.nix](file:///home/klchen/dotfiles/modules/llm/serving/vllm.nix) 等服务韧性 + 格式收敛） | Phase 1 初期 `150` 文件 / `9,737` 行；`devShell` 含 nested-list 告警（`4,303 ms`）；主机 warnings `12` 条 | `93` 文件 / `6,970` 行；`a99r50` `30,265 ms`、`a2700` `22,311 ms`、`i12400` `22,804 ms`、`sanjiao` `6,506 ms`、`init` `6,597 ms`、`initIso` `6,696 ms`、`mbp-m1` `3,504 ms`、`devShell` `4,146 ms`（全 8 目标均 **`0` warnings**）；只读 `treefmt` + `shellcheck` + `just test` 全绿 | keep | 2026-12-17 |
