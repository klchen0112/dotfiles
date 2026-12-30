# 调研：拷贝本地编译的 Nix Package 到远程主机执行测试

> 问题：Nix 生态中是否有项目可以直接运行命令、将本地编译好的 package 拷贝到远程主机并调用执行测试？

## 核心结论

Nix 生态中**没有**像 `xxh` 那样单一主导的、专门负责“一键拷贝本地包并在远程执行测试”的独立 CLI 工具。实际选型按**远程主机是否安装了 Nix** 分为两条路线：

- **远程已安装 Nix**
  - **临时单包测试（最简单）**：组合内置的 `nix copy --to ssh-ng://...` 与 `ssh`，封装成一个约 8 行的 shell 函数即可一键调用。
  - **可重复测试 / 带回滚**：[`serokell/deploy-rs`](https://github.com/serokell/deploy-rs) 是最接近需求的独立项目——支持非 NixOS 主机和非 root 用户，可用 `activate.custom` 拷贝单个 derivation 并在远程执行任意命令，附带自动/魔法回滚（注：本仓库 [flake.nix](file:///home/klchen/dotfiles/flake.nix#L77-L84) 已声明 `deploy-rs` input）。
- **远程未安装 Nix**
  - 按优先级选择：**`pkgsStatic`**（musl 静态二进制，`scp` 即跑）→ **[`3noch/nix-bundle-exe`](https://github.com/3noch/nix-bundle-exe)**（最通用的无 root / 无 userns 方案）→ **[`nix bundle`](https://nix.dev/manual/nix/latest/command-ref/new-cli/nix3-bundle.html) / [`nix-community/nix-bundle`](https://github.com/nix-community/nix-bundle)**（完整 closure 单文件，需 Linux 开启 `CLONE_NEWUSER`）→ **[`nlewo/nix2container`](https://github.com/nlewo/nix2container) / `pkgs.dockerTools`**（远程有 Docker/Podman 时）。

---

## 场景一：远程机器已安装 Nix

### A1. 原生 `nix copy` + `ssh`（临时单包测试首选）

官方文档：
- `nix copy`：<https://nix.dev/manual/nix/latest/command-ref/new-cli/nix3-copy.html>
- `ssh-ng` store：<https://nix.dev/manual/nix/latest/store/types/ssh-ng-store.html>
- 经典 `nix-copy-closure`：<https://nix.dev/manual/nix/latest/command-ref/nix-copy-closure.html>

#### 基本命令流程

```bash
# 1. 本地构建并获取 store path
out=$(nix build --no-link --print-out-paths .#my-pkg)

# 2. 通过 ssh-ng 协议拷贝 closure 到远程
#    -s (--substitute-on-destination): 让远程优先从自己的二进制缓存拉取公共依赖
#    --no-check-sigs: 本地自建的 store path 默认无签名
nix copy --to ssh-ng://user@remote -s --no-check-sigs "$out"

# 3. 通过 ssh 直接执行
ssh user@remote -- "$out/bin/my-bin" --help
```

#### 可复用的 `nix-remote-run` Shell 函数

```bash
nix-remote-run() {
  local host="$1" pkg="$2"; shift 2
  local out
  out=$(nix build --no-link --print-out-paths "$pkg") || return 1
  nix copy --to "ssh-ng://$host" -s --no-check-sigs "$out" || return 1
  ssh "$host" -- "$out/bin/$(basename "${pkg#*#}")" "$@"
}
```

> **提示**：上述函数默认二进制名与 flake 属性名一致（例如 `.#hello` 对应 `$out/bin/hello`）。如果可执行文件名与包属性名不同，可将第 3 个参数改为显式的二进制名/相对路径（如 `bin/foo`），再将剩余参数透传给远程命令。

#### 经典与备选传输方式

- **`nix-copy-closure`**：
  ```bash
  nix-copy-closure --to -s user@remote ./result
  ```
- **SSH 管道 `nix-store --export` / `--import`**（SSH store 协议不可用时的兜底方案；必须配合 `nix-store -qR` 以包含完整运行时依赖）：
  ```bash
  nix-store --export $(nix-store -qR ./result) | bzip2 | ssh user@remote 'bunzip2 | nix-store --import'
  ```

#### 关键踩坑（一手文档与 GitHub Issue 验证）

1. **未签名本地构建与 `trusted-users`**：本地编译的包没有 `cache.nixos.org` 签名。如果远程 SSH 用户不在远程 `/etc/nix/nix.conf` 的 `trusted-users` 列表中（例如 `trusted-users = root your-user` 并重启 `nix-daemon`），`--no-check-sigs` 会被忽略或拒绝，报错 `error: cannot add path '...' because it lacks a valid signature`。另一做法是在本地用 `nix store sign` 签名，并将公钥加入远程 `trusted-public-keys`。
2. **非 NixOS 远程 `PATH` 问题（[`NixOS/nix#7508`](https://github.com/NixOS/nix/issues/7508)）**：`ssh-ng://` 在非交互式 SSH shell 中拉起 `nix-daemon --stdio`，在 Ubuntu/Debian/Arch 等发行版上经常因未加载 `/etc/profile` 而报 `nix-daemon: command not found`。可通过 URI 查询参数显式指定路径：
   ```text
   ssh-ng://user@remote?remote-program=/nix/var/nix/profiles/default/bin/nix-daemon
   ```
   其他常用查询参数包括 `ssh-key`、`compress`、`max-connections`；自定义 SSH 参数也可通过 `NIX_SSHOPTS` 环境变量传入。
3. **`-s` / `--substitute-on-destination`**：自 Nix 2.20 起，`ssh-ng://` 一致遵循该参数，让远程直接从公共缓存下载依赖，本地 SSH 只传自建部分。
4. **Fish 默认登录 shell 问题（[`NixOS/nix#11010`](https://github.com/NixOS/nix/issues/11010)）**：如果远程默认登录 shell 是 Fish，通过 SSH 调用远程 store 命令可能失败。

#### 常见误区澄清：`nix run --store ssh-ng://...` 并不会在远程执行

根据 `NixOS/nix` 源码（`src/nix/run.cc`）与相关 Issue，`nix run` 在**本地**调用 `execvp(...)` 并要求本地文件系统 store（`LocalFSStore`）。指定 `--store ssh-ng://...` 只会把远程 store 用于构建/存储，**不会**在远程启动进程（且即使 `nix build --store ssh-ng://...` 也常需配合 `--eval-store auto`）。要在远程主机真正执行二进制，必须通过 `ssh` 调用。

---

### A2. `serokell/deploy-rs`（最接近需求的独立项目）

- 仓库：<https://github.com/serokell/deploy-rs>
- 定位：基于 Flake 的多 profile 部署工具，同时支持 **NixOS 与非 NixOS**（只要远程有 Nix），且**不要求 root**。
- 与本仓库关系：[flake.nix](file:///home/klchen/dotfiles/flake.nix#L77-L84) 已引入 `deploy-rs` input。

与只面向完整系统的工具不同，`deploy-rs.lib.<system>.activate` 支持部署单个 derivation 并执行自定义命令：

- `activate.custom <drv> "<cmd>"`：拷贝 `<drv>` 闭包，在远程以该 store path 为工作目录和 `$PROFILE` 执行 `<cmd>`。
- `activate.profile <drv>`：将包或 `buildEnv` 安装到远程用户的 Nix profile。
- `activate.noop <drv>`：只拷贝闭包并更新 profile 链接，不执行激活脚本。
- 其他：`activate.nixos`、`activate.home-manager`、`activate.darwin`。

最小 Flake 配置示例：

```nix
deploy.nodes.test-box = {
  hostname = "192.168.1.50";
  sshUser = "ubuntu"; # 支持非 root
  user = "ubuntu";
  autoRollback = true;
  magicRollback = true; # SSH 确认失败时自动回滚
  profiles.my-test = {
    path = deploy-rs.lib.x86_64-linux.activate.custom pkgs.hello "./bin/hello";
  };
};
```

调用命令：

```bash
nix run github:serokell/deploy-rs -- .#test-box
```

**权衡**：需要编写 `deploy.nodes` 样板配置，非常适合可重复的测试/预发部署（尤其是带回滚保护）；对一次性临时测试则略显繁琐。

---

### A3. 其他远程部署工具的边界说明

下列工具面向**系统配置或服务级**部署，而非临时单包测试：

- **[`numtide/system-manager`](https://github.com/numtide/system-manager)**：在**非 NixOS 的 systemd Linux** 发行版上声明式管理 `/etc` 与 systemd unit（`nix run github:numtide/system-manager -- switch --flake .#host --target-host user@remote --use-remote-sudo`），要求远程有 Nix（开启 flakes）和 systemd。适合测试打包好的 systemd 服务。
- **`nixos-rebuild` / `nixos-rebuild-ng`**：NixOS 整机部署（`--target-host` / `--build-host`；`nixos-rebuild-ng` 默认不分配 PTY，需配合 `--sudo` / `--ask-sudo-password`）。
- **[`zhaofengli/colmena`](https://github.com/zhaofengli/colmena)**：无状态 NixOS 集群部署工具，提供 `colmena exec` 跨节点执行命令，但目标节点必须是 NixOS。
- **`nh`（`nh os switch --target-host`）、[`nlewo/comin`](https://github.com/nlewo/comin)、[`DBCDK/morph`](https://github.com/DBCDK/morph)、[`clan`](https://git.clan.lol/clan/clan-core)**：均面向完整 NixOS 系统配置。

---

## 场景二：远程机器未安装 Nix

常规 Nix 动态链接二进制会在 ELF 的 `PT_INTERP`（`/nix/store/.../ld-linux-*.so.2`）和 `RPATH`/`RUNPATH` 中硬编码 `/nix/store`，直接 `scp` 到非 Nix 主机无法运行。

### B1. `pkgsStatic`（Nixpkgs 内置静态编译）

- 文档：<https://nixos.org/manual/nixpkgs/stable/>
- 原理：使用 `musl` 静态链接生成零运行时依赖的单个二进制。

```bash
# 同架构静态构建
nix build nixpkgs#pkgsStatic.hello

# 跨架构示例（x86_64-linux -> aarch64-linux）
nix build nixpkgs#pkgsCross.aarch64-multiplatform.pkgsStatic.hello

# 传输并运行
scp ./result/bin/hello user@remote:/tmp/hello && ssh user@remote /tmp/hello
```

- **远程前置条件**：仅需匹配 Linux 内核与 CPU 架构；**无需 Nix、root、user namespaces 或 Docker**。
- **局限**：并非所有包都能静态编译（尤其是重型 C++、强依赖 glibc、动态插件或解释型程序）。

### B2. `3noch/nix-bundle-exe`（最通用的无 root / 无 userns 方案）

- 仓库：<https://github.com/3noch/nix-bundle-exe>
- 原理：收集可执行文件及运行时共享库到独立可重定位目录（`bin/` + `lib/`），通过 `patchelf`（Linux）或 Mach-O 重定位（macOS）消除对 `/nix/store` 的路径依赖。

经典用法：

```bash
nix-build -E 'with import <nixpkgs> {}; callPackage ./. {} "${gzip}/bin/gzip"'
```

Flake 用法（将 `nix-bundle-exe` 作为 `flake = false` input 引入）：

```nix
bundleExe = drv: pkgs.callPackage nix-bundle-exe {} drv;
```

构建后使用 `rsync`/`scp` 同步产物目录到远程并执行 `./bin/<exe>`。

- **远程前置条件**：匹配架构的 POSIX 环境（支持 **Linux 与 macOS**）；**无需 Nix、root 或 Linux user namespaces（`CAP_SYS_USER_NS`）**。
- **局限**：仅处理可执行文件及其共享库；如果程序运行时读取硬编码 `/nix/store/...` 的数据文件、脚本或其他外部资源，仍可能失败。

### B3. `nix bundle`（`NixOS/bundlers`）与 `nix-community/nix-bundle`（完整 Closure 单文件）

- 官方文档：<https://nix.dev/manual/nix/latest/command-ref/new-cli/nix3-bundle.html>
- `NixOS/bundlers`：<https://github.com/NixOS/bundlers>（实验性，可用 `nix flake show github:NixOS/bundlers` 查看可用 bundler）
- `nix-community/nix-bundle`：<https://github.com/nix-community/nix-bundle>
- AppImage 方案：[`ralismark/nix-appimage`](https://github.com/ralismark/nix-appimage)

原理：将**完整的 `/nix/store` 运行时闭包**（含二进制、库、数据文件、解释器）打包为自解压单文件（`arx`），运行时通过 `nix-user-chroot` 借助 Linux 非特权用户命名空间（`CLONE_NEWUSER`）挂载 `/nix/store` 并执行目标程序。

```bash
# 默认生成单文件自解压可执行程序（使用 github:NixOS/bundlers）
nix bundle .#my-pkg
scp ./my-pkg user@remote:/tmp/my-pkg && ssh user@remote /tmp/my-pkg

# 其他 bundler 目标
nix bundle --bundler github:NixOS/bundlers#toArx .#my-pkg
nix bundle --bundler github:NixOS/bundlers#toDockerImage .#my-pkg
nix bundle --bundler github:NixOS/bundlers#toDEB .#my-pkg
nix bundle --bundler github:NixOS/bundlers#toRPM .#my-pkg
```

（`nix-community/nix-bundle` 的传统脚本用法：`./nix-bundle.sh hello /bin/hello` 或 `./nix2appimage.sh emacs`。）

- **远程前置条件**：**仅限 Linux**，内核需开启**非特权 user namespaces（`CLONE_NEWUSER`）**；**无需 Nix、root**。
- **局限**：`nix bundle` 仍属实验性 CLI；在禁用非特权 userns 的加固服务器、部分容器或 HPC 集群上会失败；每次启动有解压开销。

### B4. 容器镜像：`nlewo/nix2container` 与 `pkgs.dockerTools`

- 仓库：<https://github.com/nlewo/nix2container>
- 原理：
  - `pkgs.dockerTools.streamLayeredImage` 或 `nix bundle --bundler github:NixOS/bundlers#toDockerImage` 生成容器镜像 tarball，可通过管道直接 `ssh user@remote docker load` 后运行。
  - `nix2container` 生成轻量 JSON manifest，通过自定义 Skopeo `nix:` transport 增量推送到 registry（`nix run .#my-image.copyTo -- docker://registry/repo:tag`），跳过已存在的层。
- **远程前置条件**：远程已安装 Docker 或 Podman（无需 Nix）。

### B5. `DavHau/nix-portable`（无 root 便携 Nix 及其局限）

- 仓库：<https://github.com/DavHau/nix-portable>
- 原理：单个静态二进制，通过 `bubblewrap`（支持 userns 时）或 `proot`（回退方案，性能损耗较大）在 `$HOME/.nix-portable` 提供无 root 的 Nix 环境。
- **不适合直接推送的原因**：由于它是在用户空间虚拟化 `/nix/store`，而非运行标准系统 `nix-daemon`，本地直接通过 SSH `nix copy` / `nix-copy-closure` 推送到远程 `nix-portable` **无法开箱即用**。文档化的常见工作流是先推到二进制缓存（如 Cachix），再由远程 `nix-portable` 拉取。

### B6. 常见误区澄清：`Mic92/nix-ld` 与 `thiagokokada/nix-alien`

- [`Mic92/nix-ld`](https://github.com/Mic92/nix-ld) 与 [`thiagokokada/nix-alien`](https://github.com/thiagokokada/nix-alien) 解决的是**反向问题**：在 NixOS / Nix 环境下运行*非 Nix* 的动态链接二进制。它们不能用于将 Nix 编译好的包放到非 Nix 的远程 Linux 主机上运行（`nix-ld` 也不应用于普通 Linux 发行版）。

---

## 跨架构 / 跨平台构建简要说明

目标二进制必须与远程主机的 OS 和 CPU 架构一致（如 `x86_64-linux`、`aarch64-linux`）：

- **Linux `x86_64` → Linux `aarch64`**：
  - 使用 `pkgsCross.aarch64-multiplatform.<pkg>` 本地交叉编译（可叠加 `.pkgsStatic`），或在 NixOS 上开启 `boot.binfmt.emulatedSystems = [ "aarch64-linux" ]` 模拟构建。
- **macOS（`aarch64-darwin` / `x86_64-darwin`）→ Linux 远程**：
  - macOS 本机无法直接编译 Linux ELF。使用 `nix-darwin` 时可启用 `nix.linux-builder.enable = true`（Apple Silicon 上可配置 `package = pkgs.darwin.linux-builder-vz;` 并结合 Rosetta 加速 `x86_64-linux` 与 `aarch64-linux` 构建），再执行 `nix build .#packages.x86_64-linux.my-pkg` 获取产物后拷贝或打包到远程。
  - 也可通过 `--builders`（`ssh://...`）直接委托给远程 Linux builder 构建。

---

## 选型决策速查表

| 远程环境 | 推荐方案 | 远程前置条件 | 一键测试体验 | 支持完整数据文件/解释器 |
|---|---|---|---|---|
| 有 Nix（临时测试） | `nix copy --to ssh-ng://... -s --no-check-sigs` + `ssh`（封装 shell 函数） | Nix、SSH、`trusted-users`（或本地签名） | 是（~8 行函数） | 是（完整 closure） |
| 有 Nix（可重复/带回滚） | `serokell/deploy-rs`（`activate.custom` / `activate.profile`） | Nix、SSH（无需 root） | 是（需 Flake 配置） | 是（完整 closure） |
| 有 Nix + systemd（服务测试） | `numtide/system-manager` | Nix + flakes、systemd、SSH | 是（`--target-host`） | 是（systemd / `/etc`） |
| 无 Nix（适合静态编译的二进制） | `pkgsStatic` + `scp`/`ssh` | 匹配 Linux 架构 | 是（2 步命令） | 否（仅单二进制） |
| 无 Nix（通用 ELF/Mach-O 程序） | `3noch/nix-bundle-exe` + `rsync`/`ssh` | POSIX（Linux/macOS），无需 root/userns | 构建 + 同步 + 执行 | 仅共享库（不含硬编码 `/nix/store` 数据） |
| 无 Nix（完整 closure，Linux+userns） | `nix bundle`（`NixOS/bundlers`）/ `nix-community/nix-bundle` | Linux + `CLONE_NEWUSER` | 构建 + `scp` + 执行 | 是（`nix-user-chroot`） |
| 无 Nix（有 Docker/Podman） | `nlewo/nix2container` / `pkgs.dockerTools` / `toDockerImage` | Docker 或 Podman | 流式加载/推送 + `run` | 是（完整 OCI 镜像） |
