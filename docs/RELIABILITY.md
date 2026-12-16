# Reliability

- **Release-It 成熟度评分**：`4 / 10 -> 8.5 / 10`（已完成 Phase 7 外部状态路径 fail-fast、systemd 重启熔断、破坏性脚本与激活脚本安全加固及 11 项离线模拟测试；受限于无本地真机服务容器与外部磁盘，容器内部 `/health` 探针与实盘演练按实际运行环境边界标注）。

## Integration-Point Audit
| Integration Point | Location | Failure Mode | Hardening Applied | Verification |
|---|---|---|---|---|
| vLLM / Reranker / AgentGateway Docker 服务 | [vllm.nix](file:///home/klchen/dotfiles/modules/llm/serving/vllm.nix#L204-L237) | 本地模型目录或 `~/.config/litellm/router.env` 缺失时 `Restart=always` 无上限空转崩溃循环 | 通过 `serviceGuards` 为 `docker-vllm`（`~/.cache/modelscope`）、`docker-vllm-reranker`（`reranker.modelDir`）、`docker-agentgateway`（`router.env`）统一注入 `unitConfig.ConditionPathExists`、`StartLimitIntervalSec = 300`、`StartLimitBurst = 5`（保留 `TimeoutStartSec = 0`、`Restart = lib.mkForce "always"`、`RestartSec = 15`） | `nix eval --offline` 验证 `a99r50` 三项 `unitConfig` + `check-characterization.sh` `PASS` |
| Strata 本地容器推理服务 | [strata.nix](file:///home/klchen/dotfiles/modules/llm/serving/strata.nix#L71-L82) | 本地 `/home/klchen/Strata-data` 尚未 checkout 或 `strata` 镜像未构建时持续重启 | `systemd.services."docker-strata".unitConfig` 添加 `ConditionPathExists = /home/klchen/Strata-data`、`StartLimitIntervalSec = 300`、`StartLimitBurst = 5` | `nix-instantiate --parse` + Phase 3 显式化 Docker/CDI/端口依赖 |
| `llama-server`（CUDA / ROCm / Vulkan）用户级服务 | [llama-cpp.nix](file:///home/klchen/dotfiles/modules/llm/serving/llama-cpp.nix#L12-L197) | 权重 GGUF 或 `.ini` 预设文件缺失时用户服务反复失败 | 抽取共享 `mkLlamaUnit` 统一配置 `ConditionPathExists`（分别指向 `.gguf`、`Ornith-35B.ini`、`llama-models.ini`）、`StartLimitIntervalSec = 300`、`StartLimitBurst = 5`（`Restart = "on-failure"`、`RestartSec = 5`） | `nix-instantiate --parse` + `llama-cpp.nix` 零重复 `[Unit]` 模板 |
| Hermes Sops 环境合成 | [hermes-agent.nix](file:///home/klchen/dotfiles/modules/llm/agents/hermes-agent.nix#L39-L73) | `--dry-run` 误写 `.env`、中断损坏文件或缺失密钥文件崩坏激活 | 使用 HM `run ${writeHermesEnv}` 封装、`umask 077`、`mktemp` + `chmod 0600` + `mv -f` 原子替换；缺文件仅打印 WARNING 而不破坏写入原子性 | [test-scripts.sh](file:///home/klchen/dotfiles/scripts/test-scripts.sh) 3 项契约测试通过 |
| USB Live ISO 烧录脚本 | [iso-burn.sh](file:///home/klchen/dotfiles/scripts/iso-burn.sh#L33-L110) | 误传分区/系统盘、`|| true` 吞掉卸载失败后带挂载 `dd` 毁盘 | `readlink -f` 解析规范路径、校验 `-b`、`lsblk TYPE == "disk"` 拒收分区、拦截 `/`/`/boot`/`/nix`/`/persist`/`/home`/`/partition-root`/`/.swapvol`/`[SWAP]`、显示 `MODEL/SIZE/TRAN`、仅卸载已挂载子分区且卸载失败立即中止于 `dd` 前、支持 `DRY_RUN=1` | [test-scripts.sh](file:///home/klchen/dotfiles/scripts/test-scripts.sh) 4 项模拟测试通过 |
| Btrfs 子卷创建脚本 | [create-subvolumes.sh](file:///home/klchen/dotfiles/scripts/create-subvolumes.sh#L48-L168) | 非块设备、已挂载 `$TOP` 缺 `subvolid=5` 或来源设备不匹配、固定 `.subvol-compression-test` 残留 | 强制 `-b "$DEV"`（`ALLOW_FILE_DEV=1` 仅作测试覆盖）、未挂载时用 `-o subvolid=5`、已挂载时用 `findmnt` 校验 `FSTYPE=btrfs` + 源设备一致 + `,subvolid=5,`、改用 `mktemp` + `EXIT` trap 清理 | [test-scripts.sh](file:///home/klchen/dotfiles/scripts/test-scripts.sh) 4 项模拟测试通过 |
| GitHub Token（`sops-nix`）与跨平台远程构建器 | [default.nix](file:///home/klchen/dotfiles/modules/hosts/a99r50/default.nix#L141-L158), [ssh/default.nix](file:///home/klchen/dotfiles/modules/ssh/default.nix) | 本地 `/etc/nix/access-tokens.conf` 过期触发 401；SSH 多路复用缺失端口区分与 `.ssh/cm` 目录 | Phase 4 已修复 `system = "x86_64-linux"` 与 `%C` `ControlPath` + `0700` 目录激活；过期 token 需用户侧执行 `just switch` 刷新 | 线下可离线构建 7 目标零失败；`wsl-nixos` 待 `just switch` 后补齐 |

## Query & Resource Findings
- **`nix-daemon` 内存舱壁（Bulkhead）**：[build-machines.nix](file:///home/klchen/dotfiles/modules/nix/build-machines.nix#L19-L36) 已设置 `MemoryAccounting = true`、`MemoryMax = "90%"`、`OOMScoreAdjust = 500`、`nrBuildUsers = 64`，防止大型 C++/CUDA 编译把桌面系统彻底打死。
- **自动 GC 阈值观察**：同一文件设置 `min-free = 10 * 1024 * 1024`（10 MiB）与 `max-free = 200 * 1024 * 1024`（200 MiB），对包含 CUDA / ISO 的构建偏保守；本阶段保持原值不改行为，后续可按磁盘余量调大（如 `1 GiB / 5 GiB`）。
- **GPU 与存储资源隔离**：
  - `vllm-reranker` 通过 `--gpu-memory-utilization 0.50` 与主模型共享/限制显存占用；
  - `/var/lib/docker` 在 [create-subvolumes.sh](file:///home/klchen/dotfiles/scripts/create-subvolumes.sh#L26) 中挂载为 `noatime,nodatacow` 独立子卷，既避免 Btrfs CoW 写放大，也隔离于 `@root` 开机回滚之外；
  - `a99r50` / `a2700` / `i12400` / `init` 的 `@root` 回滚已通过 [mk-btrfs-impermanence.nix](file:///home/klchen/dotfiles/lib/mk-btrfs-impermanence.nix) 统一使用 `btrfs subvolume delete -R`，并收敛为单份 `/.swapvol/swapfile`。

## Health Checks & Metrics
- **提交/切换前离线检查**：
  - `bash scripts/test-scripts.sh`：验证 11 项高风险脚本安全边界与 `hermesEnvAfterSops` 契约。
  - `bash scripts/check-characterization.sh`：验证 6 台离线 NixOS 主机 + `mbp-m1` 系统级黄金快照与 `check-flake-file`（要求 `diff=0` 与 0 `evaluation warning:`）。
- **目标主机运行时核验指令**：
  - 推理容器状态：`systemctl status docker-vllm docker-vllm-reranker docker-agentgateway llm-network`（缺失本地模型目录或 `router.env` 时应呈 `inactive (dead)` 且日志提示 `ConditionPathExists` 未满足，而非重启风暴）。
  - 用户级 `llama-server`：`systemctl --user status llama-server llama-server-rocm llama-server-vulkan`。
  - Swap 与 Btrfs 子卷稳态：`swapon --show`（确认仅挂载 `/.swapvol/swapfile`）与 `sudo btrfs subvolume list /partition-root`。

## Deploy vs Release
- **构建与激活分离**：通过 `nix build` / `nixos-rebuild build`（预编译验证 Closure）-> `nixos-rebuild test` / `boot` -> `just switch`（`nixos-rebuild switch --sudo --flake .#<host>`）实现可逆发布。
- **远程灰度与自动回滚**：[deploy-rs.nix](file:///home/klchen/dotfiles/modules/deploy-rs.nix) 为 `a99r50`、`sanjiao`、`i12400`、`a2700` 提供 `deployLib.activate.nixos` 激活与 magic rollback；Phase 8 将在 [Justfile](file:///home/klchen/dotfiles/Justfile) 为 `deploy` 接入前置 `just test` 门禁。
- **启动级故障恢复**：所有支持 Impermanence 的 Btrfs 主机每次重启自动从只读 `@root-blank` / 快照拓扑重建清洁根文件系统，结合 `systemd-boot` 多代菜单实现秒级回退。
