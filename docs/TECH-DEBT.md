# Technical Debt

## Debt Ledger
以下 13 项均为 Phase 1 实测/静态排查确认的既有缺陷或怪癖，按 `working-with-legacy-code` 原则在 Phase 1 **原样锁定并建账**（不在 Phase 1 顺手修改），后续在对应阶段以独立 commit 逐项消除。

| Item | Location | Type | Risk | Effort | Priority | Status |
|---|---|---|---|---|---|---|
| 1. `a99r50` 上 `flatpak` 静默失效（实测 `hm.flatpak = false`：主机 `includes` 写入 `flatpak`，但模块只定义了 `.homeManager`） | [flatpak/default.nix](file:///home/klchen/dotfiles/modules/flatpak/default.nix#L6), [a99r50/default.nix](file:///home/klchen/dotfiles/modules/hosts/a99r50/default.nix#L190) | Bug / Boundary | Medium | S | P1 | done（Phase 2，2026-12-16：按 P2-D3 移除静默无效的 host include） |
| 2. `mbp-m1` 远程 Linux 构建器平台错求值为 `aarch64-darwin`（`a99r50` 与 `i12400` 的 `nix-builder` 使用调用端 `hostPlatform.system`） | [a99r50/default.nix](file:///home/klchen/dotfiles/modules/hosts/a99r50/default.nix#L141-L158), [i12400/default.nix](file:///home/klchen/dotfiles/modules/hosts/i12400/default.nix#L38-L55) | Bug | High | S | P1 | done（Phase 4，2026-12-16：显式固定 `system = "x86_64-linux"`） |
| 3. `a2700` 与 `i12400` 的 `my-btrfs-backup` 回滚脚本缺失 `btrfs subvolume delete -R`（与 `a99r50`/`init` 修复漂移，嵌套子卷会导致回滚静默失败） | [a2700/disko.nix](file:///home/klchen/dotfiles/modules/hosts/a2700/disko.nix), [i12400/disko.nix](file:///home/klchen/dotfiles/modules/hosts/i12400/disko.nix) | Bug / DRY Drift | High | S | P1 | done（Phase 3，2026-12-16：收敛至 `lib/mk-btrfs-impermanence.nix`，全主机统一 `-R`） |
| 4. 4 份 `disko.nix` 在 `subvolumes."/swap"` 与外层 `content.swap` 重复声明 `swapfile`；且 `init-base` 绑定磁盘使 `initIso` 需用 6 处 `mkForce` 与假 `/persist` 占位反向抵消 | [mk-btrfs-impermanence.nix](file:///home/klchen/dotfiles/lib/mk-btrfs-impermanence.nix), [init/default.nix](file:///home/klchen/dotfiles/modules/hosts/init/default.nix) | Architecture / DRY | Medium | M | P1 | done（Phase 3，2026-12-16：已移除重复外层 `content.swap`，4 机仅挂载 `/.swapvol/swapfile`；已存在的 `/partition-root/swapfile` 待 switch 后手工删除回收空间） |
| 5. `a99r50` NixOS 环境变量拼写错 `"LIBVA_RIVER_NAME"`（漏了 `D`），且与 `niri-home` 重复声明 Wayland/NVIDIA 变量 | [niri/default.nix](file:///home/klchen/dotfiles/modules/de/niri/default.nix#L23) | Bug | Medium | XS | P2 | done（Phase 2，2026-12-16：修正拼写并将 NVIDIA 变量解耦至 `modules/hardware/nvidia.nix`） |
| 6. SSH `ControlPath` 缺少端口标识（`%r@%h` 改为 `%C` 或含 `%p`）且未声明创建 0700 的 `.ssh/cm` 目录 | [ssh/default.nix](file:///home/klchen/dotfiles/modules/ssh/default.nix#L8-L35) | Bug / Ops | Medium | XS | P2 | done（Phase 4，2026-12-16：改用 `%C` 并添加跨平台 `ensureSshControlMasterDir` 0700 激活） |
| 7. `extra-substituters` 与 `extra-trusted-public-keys` 均重复声明两次 `cuda-maintainers.cachix.org` 及公钥 | [caches.nix](file:///home/klchen/dotfiles/modules/nix/caches.nix#L28-L42), [flake.nix](file:///home/klchen/dotfiles/flake.nix#L10-L23) | Config Smell | Low | XS | P2 | done（Phase 4，2026-12-16：已去重并通过 `check-flake-file`） |
| 8. 极简/服务器主机（`initIso`、`init`、`sanjiao`）无条件拉入 `org-wiki-mcp` 常驻守护进程、99 个 AI skills + `bun` 与 59 个 HM 包 | [klchen.nix](file:///home/klchen/dotfiles/modules/users/klchen.nix), [org-wiki-mcp.nix](file:///home/klchen/dotfiles/modules/llm/agents/org-wiki-mcp.nix#L8), [skill/default.nix](file:///home/klchen/dotfiles/modules/llm/agents/skill/default.nix#L33) | Architecture / Bloat | Medium | M | P1 | done（Phase 2，2026-12-16：从 `klchen` 通用基线剥离 `skill`/`org-wiki-mcp`，`initIso`/`init`/`sanjiao` 均降为 `skills=0`、`orgWikiMcp=false`、`hmPkg=57`） |
| 9. Role/Include/组名漂移：`chatgpt` 留于 host roles 但 `<chatgpt>` 已注释；`dsh` 留于 `a99r50` host roles；`game`/`emacs-twist`/`noctalia-shell` 跨层误放；`init` 的 `AllowUsers` 重复；各机 `klchenGroups` 重复 `wheel`/`networkmanager` 并带 `hermes` 组；`home.username` 含前导空格 `" klchen"` | [klchen.nix](file:///home/klchen/dotfiles/modules/users/klchen.nix), [init/default.nix](file:///home/klchen/dotfiles/modules/hosts/init/default.nix) | Config Drift | Medium | M | P1 | done（Phase 4，2026-12-16：已移除 `init` 重复 `AllowUsers`、去重 `klchenGroups`、修正 `home.username` 前导空格并清理 `agentHosts`） |
| 10. 6 台可离线 NixOS 主机求值共产生 12 条警告（Stylix 版本不匹配 ×9、未使用 `graphify` 的 `__structuredAttrs` ×1、废弃 `nvtopPackages.nvidia`/`amd` ×2） | [stylix/base.nix](file:///home/klchen/dotfiles/modules/stylix/base.nix#L53-L58), [vllm.nix](file:///home/klchen/dotfiles/modules/llm/serving/vllm.nix#L109-L111), [llama-cpp.nix](file:///home/klchen/dotfiles/modules/llm/serving/llama-cpp.nix), [i12400/default.nix](file:///home/klchen/dotfiles/modules/hosts/i12400/default.nix#L74-L78) | Warning / Deprecation | Low | S | P2 | done（Phase 4，2026-12-16：替换为 `nvtop` 并配置 `stylix.enableReleaseChecks = false`，6 台主机实测告警 `12 -> 0`） |
| 11. Hermes 激活脚本 `hermesEnvAfterSops` 不遵守 `dry-run`（仅 `install` 带 `$DRY_RUN_CMD`，重定向 `>>` 仍修改 `.env`，且缺原子写入） | [hermes-agent.nix](file:///home/klchen/dotfiles/modules/llm/agents/hermes-agent.nix#L38-L71) | Bug / Activation | High | S | P1 | done（Phase 4，2026-12-16：改为 `writeShellScript` 原子 `mktemp`/`mv` 并受 `run` `$DRY_RUN_CMD` 控制；自动化测试脚本保留至 Phase 7） |
| 12. 磁盘脚本安全校验缺失：`iso-burn.sh` 用 `|| true` 忽略卸载失败且放行分区路径；`create-subvolumes.sh` 缺 `subvolid=5` 与来源校验且写固定测试文件名 | [iso-burn.sh](file:///home/klchen/dotfiles/scripts/iso-burn.sh#L33-L110), [create-subvolumes.sh](file:///home/klchen/dotfiles/scripts/create-subvolumes.sh#L48-L168) | Reliability / Safety | High | M | P1 | done（Phase 7，2026-12-17：已完成整盘/系统挂载点/严格卸载、`subvolid=5`/`findmnt` 来源与 `mktemp` 加固，并建立 11 项模拟测试 [test-scripts.sh](file:///home/klchen/dotfiles/scripts/test-scripts.sh)） |
| 13. 工具链与文档脱节：本机 `/etc/nix/access-tokens.conf` 过期报 401（阻断未缓存 GitHub tarball）；`Justfile` 中 `lint` 改文件/`disko/latest` 未锁定/`gen` 路径不存在/`deploy --skip-checks`；`devshell.nix` 缺 pre-commit hook 与 `deploy-rs`；`README.org` 过时 | [Justfile](file:///home/klchen/dotfiles/Justfile#L12-L72), [devshell.nix](file:///home/klchen/dotfiles/modules/devshell.nix#L29-L54), [fmt.nix](file:///home/klchen/dotfiles/modules/fmt.nix#L23-L51), [README.org](file:///home/klchen/dotfiles/README.org#L16-L163) | Tooling / Docs | Medium | M | P2 | open（Phase 8 + user `just switch`） |

## Smell Inventory
以下结构坏味道将在 Phase 2–4 中逐项命名并治理（Phase 1 先建账）：

| Smell | Location | Refactoring | Status |
|---|---|---|---|
| 双开关（`klchen.nix` `includes` + host `roles`）导致信息泄漏与双处同步负担 | [den.nix](file:///home/klchen/dotfiles/modules/den.nix), [klchen.nix](file:///home/klchen/dotfiles/modules/users/klchen.nix), `modules/hosts/*` | 收敛为原生 `users.klchen.includes` 单一真源 + `.homeManager` | done（Phase 2，2026-12-16） |
| 0 引用的 `hmPlatforms` 转发层与 user 作用域空转 `mutual-provider` | [den.nix](file:///home/klchen/dotfiles/modules/den.nix) | 删除死转发代码与冗余 `mutual-provider`（`den.nix` 降至 27 行） | done（Phase 2，2026-12-16） |
| 4 份高度重复的 `disko.nix`（合计 720 行） | `modules/hosts/{a99r50,a2700,i12400,init}/disko.nix` | 抽取深模块构造器 [mk-btrfs-impermanence.nix](file:///home/klchen/dotfiles/lib/mk-btrfs-impermanence.nix)（各 `disko.nix` 收敛至 ~10–20 行） | done（Phase 3，2026-12-16） |
| `import-tree` 无差别加载大量未引用/破损旧模块及 0 引用本地包 | `modules/de/*`, `modules/lang/*`, `modules/k8s/*`, `modules/editor/emacs/default.nix`, `modules/darwin/default.nix`, `config.nix`, `pkgs/by-name/*` | 保守删除 24 个破损/告警文件（含 `graphify`），将 0 引用历史模块/7 个本地包移入 `archive/` | done（Phase 3，2026-12-16） |
| 多台主机重复声明 `defaults.nix` 基线选项及冗余 `klchen = { };` | `modules/hosts/{a99r50,a2700,i12400,sanjiao,wsl,init}/default.nix` | 移除冗余基线覆写与空块，修正 `klchen.nix` 闲置变量与前导空格 | done（Phase 4，2026-12-16） |
| `modules/llm/` 混放本地推理服务、Agent CLI、命令式 activation 脚本与 Skills | `modules/llm/{serving,agents}/*` | 已拆 `serving/` 与 `agents/`、以 keyed module 收口 `llm-agents` overlay、补齐 `strata` 依赖与 `V7` 单点归属，并在 Phase 7 为全部推理服务补齐 `ConditionPathExists` 与 `StartLimitBurst` 熔断 | done（Phase 3 + Phase 7，2026-12-17） |

## Sprout / Wrap Register
- [check-characterization.sh](file:///home/klchen/dotfiles/scripts/check-characterization.sh)：在现有模块图之外以“外接特征求值探测脚本”方式建立零侵入安全网（不修改任何生产 `.nix` 模块）。Phase 8 将评估把核心求值断言正式并入 `Justfile` / `flake.checks`。

## Debt Budget & Broken-Windows Policy
- **待 Phase 8 与用户最终敲定**：在本优化旅程期间约定“单阶段只做单一类型的提交”——结构重构、Bug 修复与性能优化严格拆分提交，不在结构提交中顺手改行为。

## Adopted Conventions
1. **先锁定后修改（Cover & Modify，Phase 1 约定）**：Phase 2–4 对核心模块做任何结构调整前，必须先运行 `bash scripts/check-characterization.sh` 验证黄金快照；结构提交与行为修复提交严格分离，新发现的既有 Bug 先原样锁定并登记到 `TECH-DEBT.md`。
2. **存储深模块构造器（Phase 3 约定）**：新增使用 Btrfs + `@root` 滚动回滚 + Impermanence 的主机统一调用 [mk-btrfs-impermanence.nix](file:///home/klchen/dotfiles/lib/mk-btrfs-impermanence.nix)，仅声明 `device`/`swapSize`/`extraSubvolumes`；禁止复制整份 `disko.nix`，新增 `extraSubvolumes` 顶层键会自动在 initrd 回滚阶段补建。
3. **归档隔离（`archive/`，Phase 3 约定）**：暂时停用但需保留参考的历史模块/本地包移入 `archive/modules/` 或 `archive/pkgs/by-name/`（已在 [fmt.nix](file:///home/klchen/dotfiles/modules/fmt.nix) 排除扫描），避免被 `import-tree` 与 `pkgs-by-name` 无条件求值。
4. **`modules/llm/` 分域与去重 overlay（Phase 3 约定）**：系统级/容器推理定义放在 `modules/llm/serving/`，用户级 Agent CLI / Skills / MCP 放在 `modules/llm/agents/`；共享 `llm-agents` overlay 统一通过 `den.aspects.llm-agents`（带 `key = "dotfiles/llm-agents-hm"` 模块去重）由各 agent aspect 显式 `includes`，禁止在多个 agent 文件中各自复制 `nixpkgs.overlays`。
5. **跨平台远程构建器显式声明 `system`（Phase 4 约定）**：被 Darwin 或其他异构架构引入的 `nix-builder` aspect 必须硬编码构建机自身平台（如 `system = "x86_64-linux"`），禁止写调用端 `pkgs.stdenv.hostPlatform.system`。
6. **求值零告警门禁（Phase 4 约定）**：核心 NixOS/Darwin 目标求值 stderr 中的 `evaluation warning:` 计数必须保持 `0`（已集成至 [TESTING.md](file:///home/klchen/dotfiles/docs/TESTING.md) `## CI Gates`）。
7. **激活脚本遵循 `dry-run` 与原子写入（Phase 4 约定）**：Home Manager `home.activation` 中需要写入配置或 `.env` 的脚本必须封装并通过 `run ...`（或 `$DRY_RUN_CMD`）调用，且写文件采用同目录 `mktemp` + `chmod` + `mv -f` 原子替换。
