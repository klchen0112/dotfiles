# Performance

## Baselines & Budgets
基线采集日期：**2026-12-16**（对应提交 `3904e01a`，测量条件：本地离线热缓存 `nix eval --offline` / `nix path-info -Sh`）。

| Metric (p50/p95, throughput, cost) | Baseline (2026-12-16) | Budget | Gate |
|---|---|---|---|
| `a99r50` `config.system.build.toplevel.drvPath` 离线求值耗时 | `30,044 ms`（`30.0s`） | `≤ 25,000 ms`（`≤ 25s`，不以牺牲 cachix 命中为代价） | 本地 benchmark（Phase 5/8） |
| `sanjiao` `config.system.build.toplevel.drvPath` 离线求值耗时 | `7,948 ms`（`7.9s`） | `≤ 6,000 ms`（`≤ 6s`） | 本地 benchmark（Phase 5/8） |
| `initIso` `config.system.build.isoImage.drvPath` 离线求值耗时 | `7,400 ms`（`7.4s`） | `≤ 6,000 ms`（`≤ 6s`） | 本地 benchmark（Phase 5/8） |
| `mbp-m1` Darwin 系统级部分属性求值耗时（Linux 端） | `3,666 ms`（`3.7s`） | `≤ 4,000 ms` | 本地 benchmark |
| `devShells.x86_64-linux.default.drvPath` 离线求值耗时 | `4,303 ms`（`4.3s`） | `≤ 4,000 ms` | 本地 benchmark |
| `a99r50` 系统闭包体积（`/run/current-system` / `./result`） | `27.2 GiB` / `28.2 GiB` | 记录并防止无故膨胀（不强降 CUDA/桌面核心功能） | `nix path-info -Sh` |
| 极简机（`initIso` / `init` / `sanjiao`）HM 包数与常驻服务 | `59` HM pkgs / `99` skills / `org-wiki-mcp = true` | 默认移除 `org-wiki-mcp` 与 99 skills，仅保留极简基础环境 | [check-characterization.sh](file:///home/klchen/dotfiles/scripts/check-characterization.sh) |
| 6 台可离线 NixOS 主机求值 warnings 总数 | `12` 条（Stylix ×9、`graphify` ×1、`nvtopPackages` ×2） | `0` 条 | `nix eval` stderr 检查（Phase 8） |
| `flake.lock` 重复节点 / 总节点 / 根 inputs | `37` 重复 / `128` 总节点 / `51` 根 inputs | 在不破坏上游 cachix 命中的前提下消除死 input 与无副作用重复 | `jq` 锁统计（Phase 5） |
| 结构重构期非预期主机快照 diff | `0`（基线 `3904e01a`） | `0`（Phase 2–3 纯结构调整严格保持为 0） | [check-characterization.sh](file:///home/klchen/dotfiles/scripts/check-characterization.sh) |

## Load Reality
本系统为多主机、跨平台个人基础设施与开发工作站配置仓库（非高并发在线 Web 服务），其“负载特征”体现为求值规模、闭包传播与维护变更频率：
- **配置规模**：`modules/` + `pkgs/` + `lib/` 共 **150 个 `.nix` 文件 / 9,737 行**；[flake.nix](file:///home/klchen/dotfiles/flake.nix) 含 **51 个根 inputs**，[flake.lock](file:///home/klchen/dotfiles/flake.lock) 共 **128 个节点**（含 37 个带 `_[0-9]+` 后缀的重复实例）。
- **目标主机矩阵（8 个目标）**：
  - 主力 CUDA 桌面工作站：`a99r50`（`x86_64-linux`，218 system pkgs / 104 HM pkgs，闭包 `27.2–28.2 GiB`）
  - 辅助服务器/节点：`a2700`（181 sys / 77 HM）、`i12400`（175 sys / 80 HM）、`sanjiao`（176 sys / 59 HM）
  - 特殊环境：`init`（137 sys / 59 HM）、`initIso`（131 sys / 59 HM）、`wsl-nixos`、`mbp-m1`（`aarch64-darwin`，21 Homebrew casks）
- **变更频率**：每周跟随 `nixpkgs-weekly`（及 GitHub Action 自动更新 `flake.lock`），高频增改 `modules/llm/`（AI Agents、Skills、本地推理容器）与工作站桌面配置。

## Profile Findings
| Hotspot | Evidence (profiler/APM) | Suspected cause | Fix | Status |
|---|---|---|---|---|
| `a99r50` 求值耗时远高于无桌面主机 | `a99r50` `30,044 ms` vs `sanjiao` `7,948 ms`（约 3.8×） | 同时叠加 CUDA `nixpkgs` 实例化、`emacs-twist`、`zen-browser`、`niri`、`agent-skills`（99 skills）、`vllm` OCI 与 `llm-agents` | Phase 5 对重型模块做消融计时并清理死 input/冗余 overlay | open |
| 极简/服务器主机携带过多 HM 负载 | `initIso`、`init`、`sanjiao` 实测均有 `hmPkgCount = 59`、`skillsCount = 99`、`orgWikiMcp = true` | [klchen.nix](file:///home/klchen/dotfiles/modules/users/klchen.nix#L138-L190) 将 `<skill>`、`<org-wiki-mcp>`、`<utils>` 等无条件作为普通 `.homeManager` class include，穿透到所有带 `klchen` 的主机 | Phase 2 拆分“全主机极简基线”与“工作站/Agent 按需组合”（已剥离 `skill`/`org-wiki-mcp`，`skills=0`、`orgWikiMcp=false`、`hmPkg=57`） | done（Phase 2，2026-12-16） |
| `flake.lock` 存在大量重复节点 | `128` 总节点中含 `37` 个重复节点（`flake-parts` ×10、`systems` ×9、`nixpkgs-lib` ×6、`nixpkgs` ×4、`treefmt-nix` ×4、`flake-compat` ×4 等） | 部分根 input 缺少安全 `follows`，且包含已被停用或 0 引用的根 input（如 `flake-utils` 等） | Phase 5 逐一盘点消费者与 cachix 约束后收敛（注意 `deepseek-harness` 故意不 follows `nixpkgs` 以保缓存） | open |
| `modules/pkgs.nix` 中 `stable`/`unstable` overlay 与 `cudaSupport` 范围 | `grep` 实测全库 `pkgs.stable` / `pkgs.unstable` 引用为 **0**；非 CUDA 主机 `cudaSupport` 实测全为 **`false`** | `cudaSupport = true` 仅作用于 `perSystem` 输出及显式开启的 `a99r50`，未泄漏到其他 NixOS 主机；但 `stable`/`unstable` 仍各实例了一套 `nixpkgs` | Phase 5 验证无隐式消费后精简无用 `pkgs.stable`/`pkgs.unstable` overlay | open |
| `brew-nix` 是否为死依赖 | 全库 `grep` 实测 [ghostty/default.nix](file:///home/klchen/dotfiles/modules/terminal-emulator/ghostty/default.nix#L17) 正在消费 `pkgs.brewCasks.ghostty` | **推翻此前猜测**：`brew-nix` 仍在 Darwin 下被活跃使用，不可删除 | 保留 `brew-nix`（仅注意隔离/清理不用的 `hammerspoon` 对它的引用） | verified-keep |
| `hmPlatforms` 转发层（`hmLinux`/`hmDarwin`） | 全库 `grep` 实测 `hmLinux` / `hmDarwin` 出现 **0** 次 | 已被各模块直接写 `pkgs.stdenv.hostPlatform.isDarwin` 取代 | Phase 2/3 删除 [den.nix](file:///home/klchen/dotfiles/modules/den.nix#L25-L42) 中的死转发层 | done（Phase 2，2026-12-16） |
| `pkgs/by-name/` 冗余本地包 | 10 个包中 `graphify`（触发 `__structuredAttrs` 告警）、`Jigmo`、`pragmasevka-nerd`、`sf-mono-liga`、`SF-Pro`、`sf-symbols` 为 **0 引用**；`hammerspoons`、`sketchybarhelper` 仅被未引用模块引用 | 历史字体与实验包未随模块停用一起清理 | Phase 3 已删除告警死包 `graphify`，并将 7 个 0 引用历史包归档至 `archive/pkgs/by-name/`（保留 `org-reminders` 与 `rime-combo-snow-pinyin`） | done（Phase 3，2026-12-16） |

## Optimization Ledger
> Phase 1 仅完成基线采集；自 Phase 3–5 起，所有性能优化改动必须登记改动前/后实测数据，未改善基线的改动一律回退。

| Change | Before | After | Verdict (keep/revert) | Date |
|---|---|---|---|---|
| 清理 0 引用死包 `graphify`、替换 `nvtopPackages` → `nvtop` 并配置 `stylix.enableReleaseChecks = false`（Phase 3–4） | 6 台可离线 NixOS 主机共 `12` 条求值警告 | `0` 条 `evaluation warning:`（6 台 NixOS `toplevel` + `initIso.isoImage` + `mbp-m1` 实测） | keep | 2026-12-16 |
