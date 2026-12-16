# Architecture

## System Context
本仓库是基于 Nix Flakes 与 `den`（v0.20+）的多主机、跨平台声明式基础设施与工作站配置系统，统一管理 `NixOS`（`x86_64-linux`）、`nix-darwin`（`aarch64-darwin`）、`Home Manager`、`Disko` + `Impermanence`、`sops-nix`、`deploy-rs` 与本地 LLM 推理/Agent 工具链。

- **核心外部集成**：`DeterminateSystems/nixpkgs-weekly`（主包集）、`nixos-hardware`、`srvos`、`nix-cachyos-kernel`、`niri-flake`、`emacs-config`（twist）、`agent-skills-nix`、`llm-agents.nix`、`stylix`、`brew-nix`、`sops-nix`、`disko`、`impermanence`。
- **规模与负载特征**：参见 [PERFORMANCE.md](file:///home/klchen/dotfiles/docs/PERFORMANCE.md) 中的 `## Load Reality`。

## Layer Map & Dependency Rule
采用 4 层同心圆依赖模型（**依赖方向严格由外向内：`Layer 3 → Layer 2 → Layer 1 → Layer 0`**，内层不得直接假设或写死外层具体主机/具体用户；Phase 2 完成后 Clean Architecture 评分由 **2 / 10** 提升至 **9 / 10**）：

- **Layer 0（核心 Schema 与 Fleet 基线）**：[den.nix](file:///home/klchen/dotfiles/modules/den.nix)、[defaults.nix](file:///home/klchen/dotfiles/modules/defaults.nix)、[pkgs.nix](file:///home/klchen/dotfiles/modules/pkgs.nix) —— 定义 `den` 实体转发、无用户假设的 OS/HM 基线与包集入口。
- **Layer 1（可复用能力 Aspects）**：OS 能力（`niri`、`desktop`、`nvidia`、`game`、`k3s*`、`init-storage`、`nix`、`sops`、`font`、`stylix`、`homebrew`、`llm-vllm` 等）与用户 HM 能力（统一采用标准 `.homeManager` class，以及组合型 `linux-desktop-home`），按能力域自包含。
- **Layer 2（用户身份与通用极简基线）**：[klchen.nix](file:///home/klchen/dotfiles/modules/users/klchen.nix)、[root.nix](file:///home/klchen/dotfiles/modules/users/root.nix) —— 仅承载用户账号定义、`provides.to-hosts` 宿主级投递以及所有主机通用的最小终端环境。
- **Layer 3（组合根 Composition Root）**：`modules/hosts/<host>/`、[deploy-rs.nix](file:///home/klchen/dotfiles/modules/deploy-rs.nix) —— 每台主机在单一位置显式声明自身的 OS `includes` 与 `users.<user>.includes`。

| Violation | Location | Fix | Status |
|---|---|---|---|
| **V1**：`klchen.nix` `includes` + host `roles` 双开关反转与信息泄漏 | [den.nix](file:///home/klchen/dotfiles/modules/den.nix), [klchen.nix](file:///home/klchen/dotfiles/modules/users/klchen.nix), `modules/hosts/*` | 删去 `roleClass`/`rolesOption`，全部能力统一使用 `.homeManager` class 并由主机 `users.klchen.includes` 单点开关 | done（2026-12-16） |
| **V2**：0 引用死胶水 `hmPlatforms` 与 user 作用域空转 `mutual-provider` | [den.nix](file:///home/klchen/dotfiles/modules/den.nix) | 删除 `hmPlatforms` 与 user 作用域冗余 `mutual-provider`，保留 `defaults.nix` 中的 `<den/mutual-provider>` | done（2026-12-16） |
| **V3**：跨层误放（`a99r50` host `includes` 含纯 HM 的 `flatpak`/`noctalia-shell`/`emacs-twist`，user `roles` 含 `game` 及残留 `dsh`/`chatgpt`） | [a99r50/default.nix](file:///home/klchen/dotfiles/modules/hosts/a99r50/default.nix), [mbp-m1/default.nix](file:///home/klchen/dotfiles/modules/hosts/mbp-m1/default.nix) | 按 OS/HM 归属归位，移除静默失效的 `flatpak` 与失效注释/残留 role | done（2026-12-16） |
| **V4**：极简/服务器主机（`init`/`initIso`/`sanjiao`）无条件拉入 `org-wiki-mcp` 与 `skill`（99 skills + `bun`） | [klchen.nix](file:///home/klchen/dotfiles/modules/users/klchen.nix), `modules/hosts/{a99r50,a2700,i12400,mbp-m1,wsl}` | 从 `klchen.nix` 必装基线剥离 `skill` 与 `org-wiki-mcp`，仅在工作站/AI/Emacs 主机按需引入 | done（2026-12-16） |
| **V5**：`init/disko.nix` 绑定到 `init-base` 导致 `initIso` 用 4 处 `mkForce` + 假 `/persist` + `btrfs-scrub` 抵消 | [init/disko.nix](file:///home/klchen/dotfiles/modules/hosts/init/disko.nix), [init/default.nix](file:///home/klchen/dotfiles/modules/hosts/init/default.nix) | 拆出独立 `init-storage` aspect 仅由 `init` 引入；`initIso` 移除反向覆盖与 `btrfs-scrub` | done（2026-12-16） |
| **V6**：`mbp-m1` 组合根分裂在 `osConfigurations.nix` 与 `mbp-m1/default.nix`，`defaults.nix` 硬编码 `klchen` Darwin 主目录 | [osConfigurations.nix](file:///home/klchen/dotfiles/modules/osConfigurations.nix), [defaults.nix](file:///home/klchen/dotfiles/modules/defaults.nix), [klchen.nix](file:///home/klchen/dotfiles/modules/users/klchen.nix) | 收拢 `mbp-m1` 配置回 `mbp-m1/default.nix`，Darwin `homeDirectory` 迁至 `klchen.provides.to-hosts.darwin` | done（2026-12-16） |
| **V7**：`modules/llm/` 推理服务硬编码 `/home/klchen/...` 与 `users.users.klchen`，`llm-strata` 隐式依赖 `k3s-nvidia` | [vllm.nix](file:///home/klchen/dotfiles/modules/llm/serving/vllm.nix), [strata.nix](file:///home/klchen/dotfiles/modules/llm/serving/strata.nix), [llama-cpp.nix](file:///home/klchen/dotfiles/modules/llm/serving/llama-cpp.nix) | Phase 3 已拆分 `serving/` 与 `agents/`、为 `vllm`/`strata` 抽出单点 `owner` 配置、补齐 `strata` 显式依赖并修复 `rocm` 硬编码路径（缺模型激活/启动容错留待 Phase 7） | done（Phase 3，2026-12-16） |
| **V8**：`niri`/`niri-home` 与 NVIDIA 专属环境变量耦合（含 `LIBVA_RIVER_NAME` 拼写错） | [niri/default.nix](file:///home/klchen/dotfiles/modules/de/niri/default.nix), [nvidia.nix](file:///home/klchen/dotfiles/modules/hardware/nvidia.nix) | 将 NVIDIA 变量迁至 `nvidia.nix` 并修正拼写；抽离 GPU 无关的 `niri` + `linux-desktop-home` 供 `a99r50` 与 AMD `i12400` 复用 | done（2026-12-16） |

## Bounded Contexts & Context Map
- **OS Platform Context**：按主机硬件与角色组合的 NixOS / nix-darwin 系统服务（`nix`、`sops`、`nvidia`、`k3s`、`homebrew`、`init-storage`、`niri`）。
- **Home Manager Context**：通过 `den` 原生 `users.<user>.includes` 与 `den.schema.home.includes` 投递的用户级配置；拆分为通用终端最小集（`klchen.nix`）与可组合能力包（如 GPU 无关的 `linux-desktop-home`）。
- **Desktop & GPU Hardware Context**：[niri/default.nix](file:///home/klchen/dotfiles/modules/de/niri/default.nix)（Wayland compositor + `linux-desktop-home`）只管理 GPU 无关桌面会话；NVIDIA 专属环境变量收口至 [nvidia.nix](file:///home/klchen/dotfiles/modules/hardware/nvidia.nix)，使 `a99r50`（NVIDIA）与 `i12400`（AMD）共享同一套桌面层而互不污染。
- **LLM & Agent Context**：`modules/llm/` 含推理容器/服务（`vllm`、`strata`、`llm-deploy-*`）与 Agent CLI / Skills（`pi`、`google`、`skill`、`org-wiki-mcp`、`hermes`、`dsh`），需与主机通用基线隔离并明确运行时依赖（见 `TECH-DEBT.md`）。
- **Repo Tooling Context**：[Justfile](file:///home/klchen/dotfiles/Justfile)、[devshell.nix](file:///home/klchen/dotfiles/modules/devshell.nix)、[fmt.nix](file:///home/klchen/dotfiles/modules/fmt.nix)、[check-characterization.sh](file:///home/klchen/dotfiles/scripts/check-characterization.sh)（待 Phase 8 闭环）。

## Domain Glossary (Ubiquitous Language)
| Term | Meaning | Code name |
|---|---|---|
| Entity（实体） | 拥有独立配置实例的主体（主机、用户或独立 home） | `den.hosts.*` / `den.hosts.*.users.*` / `den.homes.*` |
| Aspect（方面） | 按能力域封装配置片段的最小可复用单元，可含多个 class 分支 | `den.aspects.<name>` |
| Class（类） | 目标配置评估器域；用户级能力统一使用 `homeManager`，系统级使用 `nixos`/`darwin` | `.homeManager` / `.nixos` / `.darwin` / `.user` |
| Composition Root（组合根） | 唯一决定“某主机启用哪些系统与用户能力”的声明入口 | `modules/hosts/<host>/default.nix` |
| 宿主投递（`provides.to-hosts`） | 用户 aspect 向其所在主机显式投递的系统级前提配置（遵循 `den` `#694` 边界） | `den.aspects.klchen.provides.to-hosts` |
| Bundle Aspect（组合包） | 仅通过 `includes` 聚合多个关联 aspects 的轻量能力包（如桌面用户组合） | `den.aspects.linux-desktop-home` |

## Data & Storage Decisions
- **Btrfs + Impermanence 持久化边界**：根子卷 `@root` 每次开机由 initrd `my-btrfs-backup`（统一使用 `btrfs subvolume delete -R`）滚动快照重建，状态目录显式挂载 `/persist`。4 台 Btrfs 主机已在 Phase 3 收敛至深模块构造器 [mk-btrfs-impermanence.nix](file:///home/klchen/dotfiles/lib/mk-btrfs-impermanence.nix)（仅声明 `device`/`swapSize`/`extraSubvolumes` 并移除重复外层 `swapfile`）；Live ISO（`initIso`）与无磁盘声明主机（`sanjiao`/`wsl-nixos`）完全不引入持久化与 `disko` 模块。
- **Secrets 管理边界**：静态密钥由 `sops-nix` 基于宿主机 SSH host key / 用户 `~/.ssh/id_ed25519` 派生 age 身份在激活期解密（例如 `/etc/nix/access-tokens.conf` 通过 `!include` 隔离明文不进 `/nix/store`）。
- **外部大体积数据**：模型权重与路由环境变量（如 `/home/klchen/model`、`~/.config/litellm/router.env`、`Strata-data`）留在 Git 仓库与 Nix store 之外，仅通过声明式配置挂接。

## Decision Log
| Date | Decision | Why | Alternatives rejected |
|---|---|---|---|
| 2026-12-16 | P2-D1：采用 `den` 原生 `users.klchen.includes` + 统一 `.homeManager` class（删除自定义 `roleClass` 与 `hmPlatforms`） | 消除双表同步心智负担与静默漂移；拼错 aspect 名立即在求值期报错；零自定义转发代码 | 保留字符串 `roles` + `.X.X` 自定义 class 并在 `den.nix` 中直接查 `den.aspects.${role}`（仍维持两套 class 且拼错静默失效） |
| 2026-12-16 | P2-D2：从 `klchen.nix` 剥离 `skill` 与 `org-wiki-mcp` 至 AI/Emacs 主机（`init`/`initIso`/`sanjiao` 卸下 99 skills 与空转守护进程） | 避免极简机与纯服务端主机无条件携带 99 个 AI skill 与无 Emacs 时空转的 `org-wiki-mcp` | 同时剥离 `k8s`，或保持极简机全量继承不变 |
| 2026-12-16 | P2-D3：从 `a99r50` 移除长期静默失效的 `flatpak` | 实测 `hm.flatpak` 原本即为 `false`，移除不改变实际行为且避免无意拉入额外 Flatpak 运行时 | 将 `flatpak` 迁入 `a99r50.users.klchen.includes` 强制启用 |
| 2026-12-16 | P2-D4：拆为纯结构等价迁移（Commit 2A）与定向边界修复（Commit 2B）两批原子提交，并将 `V7` 记入 Phase 3/7 | 先在语义零变化的前提下换掉双开关，再用黄金快照 diff 精确审计每项边界清理 | 将结构迁移、边界修改与业务修复混入单次提交 |
| 2026-12-16 | 解耦 `niri`/`niri-home` 与 NVIDIA 环境变量，并抽取 `linux-desktop-home` 供 `a99r50` 与 AMD `i12400` 共享 | 消除 `niri` 对 NVIDIA 硬件的隐式绑定与 `LIBVA_RIVER_NAME` 拼写错，为 `i12400` 提供开箱即用的 AMD Wayland 桌面复用入口 | 在 `niri` 中针对 GPU 型号写条件分支 |
| 2026-12-16 | Phase 5：移除 [pkgs.nix](file:///home/klchen/dotfiles/modules/pkgs.nix) 中 `perSystem` `cudaSupport` 与 0 引用 `stable`/`unstable` overlay；清理 4 个零消费 input 并收敛纯元依赖 `follows`（`flake.lock` 节点 `128 -> 108`、重复 `37 -> 19`） | 在不改变任何主机 derivation hash 的前提下削减冗余评估上下文与锁文件膨胀 | 给 `deepseek-harness`/`nix-cachyos-kernel`/`nixos-hardware` 强制加 `nixpkgs.follows`（会破坏上游 cachix 二进制缓存命中）；启用 `home-manager.useGlobalPkgs = true`（会破坏独立 `den.homes` 与模块级 `nixpkgs.overlays`） |
| 2026-12-16 | Phase 5：将 `a99r50` 剩余 `emacs-twist` 求值热点（~19.7s）保留在上游 `.emacs.d`（触发条件：需突破 `≤ 25s` 时再赴上游优化） | Amdahl 消融实测显示非 Emacs 包总求值仅 `~5.1s`、OS/内核仅 `~4.4s`；问题不在本仓架构而在上游依赖求解，强行在本仓绕过会增加维护耦合 | 在本仓重写独立 Emacs 打包或回退 `emacs-twist` 架构 |
