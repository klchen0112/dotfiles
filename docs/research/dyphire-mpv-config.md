# 调研：dyphire/mpv-config 架构、画质策略与本仓库落地评估

> 问题：[`dyphire/mpv-config`](https://github.com/dyphire/mpv-config) 的配置架构、渲染画质与着色器策略、自动 Profile、音频/字幕/网络设置以及 Lua 脚本生态具体是如何组织的？在当前 `dotfiles`（`mpv 0.42.0` + Wayland/Niri + AMD/NVIDIA 双显卡 + 远程 Jellyfin / `embyToLocalPlayer` + Home Manager 声明式管理）下应如何分层借鉴并避坑？

## 核心结论

- **仓库定位与时效性**：检视 commit `8d822867822464142325c60cb9961dcdac99175d`（2026-12-28，`禁用实验性运动补偿功能`），[`dyphire/mpv-config`](https://github.com/dyphire/mpv-config) 是面向 **Windows**（`portable_config` / `%APPDATA%/mpv/`）的高度整合型中文 mpv 配置集，已跟进 **mpv 0.42.0** 的 `vo=gpu-next` 新色调映射参数与 `libcurl` 网络后端。
- **不可整包照抄，但非常适合“拆解借鉴”**：仓库大量强耦合 Windows 特性（`gpu-api=d3d11`、`ao=wasapi`、`input-ipc-server=\\.\pipe\mpvsocket`、`window-corners`、`snap-window`、`display-info.dll`、PowerShell 脚本及分号 `;` 路径分隔符），且存在 Linux 大小写敏感路径错配（`Ani4K` vs `Ani4k`）以及个别 `mpv 0.42.0` 参数默认值注释偏差。
- **与当前环境的关键契合点**：
  - 本仓库锁定的 `nixpkgs`（`a349d4b3ce421fa2a68b233bf13609665ebf0884`）已提供 **`mpv 0.42.0`**（`libplacebo v7.387.0`、`FFmpeg 9.0.2`），并原生收录了仓库中的核心 UI 与工具脚本（如 `uosc`、`thumbfast`、`quality-menu`、`autoload`、`mpv-playlistmanager`、`evafast`、`chapterskip`、`eisa01.simplehistory`、`eisa01.simplebookmark`、`eisa01.undoredo`、`blacklistExtensions`、`dynamic-crop`、`uosc-danmaku` 等）。
  - 对于 **Niri**（截至 2026 年仍无原生 HDR 与 `wp_color_management` 协议支持），`[HDR-PASS]` 与 `[SDR2HDR]` 暂无法生效，应保持 `HDR2SDR` 色调映射路径。
  - 对于 **远程 Jellyfin + `embyToLocalPlayer`**，最值得优先吸收的是适度放大 `demuxer-max-bytes` / `demuxer-readahead-secs`、沿用 mpv 0.42.0 的 `libcurl` 后端调优、以及精细化的中文音轨/字幕优先级；同时必须规避 `input-ipc-server`、`autoload`（含 `uosc` 内置 `autoload`）、`watch_later` 进度冲突和 `try_ytdl_first=yes`。

> **调研基准**
> - 上游仓库：`https://github.com/dyphire/mpv-config` @ `8d822867822464142325c60cb9961dcdac99175d`（2026-12-28T20:53:06+08:00）
> - 官方手册：<https://mpv.io/manual/master/> / <https://mpv.io/manual/stable/>（关键选项同时通过本地 `mpv 0.42.0 --list-options` 实测校验）
> - 本地仓库参照：[modules/media/default.nix](file:///home/klchen/dotfiles/modules/media/default.nix)、[modules/media/emby-to-local-player.nix](file:///home/klchen/dotfiles/modules/media/emby-to-local-player.nix)、[modules/hosts/a99r50/default.nix](file:///home/klchen/dotfiles/modules/hosts/a99r50/default.nix)、[modules/de/niri/default.nix](file:///home/klchen/dotfiles/modules/de/niri/default.nix)

---

## 1. 项目定位与整体架构

### 1.1 基本信息与平台边界

- **目标平台**：`README.md:5-11` 明确说明该配置面向 Windows，放入 `mpv.exe` 同级 `portable_config` 或 `%APPDATA%/mpv/`，编码须为 **UTF-8 + Unix LF**（`script-opts/README.md:7` 亦强调部分脚本及 conf 不支持 CRLF，且禁止在激活参数后写行尾注释或添加无意义空格）。
- **分支与上游**：中文主分支之外提供 `eng` 英文分支和 `mpvnet` 分支（`README.md:1,22`）；Windows 端推荐 shinchiro、zhongfly 或作者维护的 `dyphire_mpv` 补丁构建版（`README.md:17-20`）。
- **mpv 版本定位**：主配置已针对 **mpv 0.42.0** 更新，典型特征包括：
  - 标注 `vo=gpu-next` 已为当前版本默认（`mpv.conf:11`）；
  - 为 `gpu-next` 启用了 0.42.0 新增的 `--tone-mapping-*` 细粒度参数并注明 `--tone-mapping-param` 不再作用于 `gpu-next`（`mpv.conf:269-285,819-833`）；
  - 新增 `libcurl` 网络后端参数组（`mpv.conf:588-595`）；
  - 注明 `ytdl_hook` 的 `all_formats` 在 0.42.0 默认变为 `yes`（`mpv.conf:571`、`script-opts/ytdl_hook.conf:13-15`）；
  - 预留了实验性 `--interpolation=motion`（`0.42.0-303+ / 0.43.0`，`mpv.conf:329,761-778`），并在本次最新 commit 中未默认启用。

### 1.2 目录结构与模块拆分

**关键结构特点**：与许多教程型配置不同，**仓库没有独立的 `profiles.conf`**，所有常规配置组与条件自动配置组（`profile-cond`）均内联在 `mpv.conf` 后半部分（`mpv.conf:704-1127`；仅在 `mpv.conf:666` 保留了注释掉的 `#include="~~/profiles.conf"`）。

```text
dyphire/mpv-config/
├── mpv.conf                     # 主配置（1127 行）：基础/OSD/视频/音频/字幕/截图/脚本滤镜/常规及条件 Profile
├── input.conf                   # 键位绑定 + uosc 右键菜单定义（352 行，含 #menu: 语法）
├── inputevent_key.conf          # inputevent.lua 单击/双击/长按条件触发绑定（29 行）
├── menu.conf                    # 留空，避免与 dyn_menu.lua 冲突
├── manager.json                 # manager.lua 上游脚本/着色器拉取清单
├── script-opts/                 # 41 个 .conf/.json 配置 + file-browser/ 子目录 + README.md
├── scripts/                     # 35 个顶层 .lua + 4 个目录（autosubsync/file-browser/simple-mpv-webui/uosc/uosc_danmaku）+ display-info.dll
├── script-modules/
│   └── file-browser-addons/     # favourites / filter-paths / iso-loader / sort / url-decode / winsort
├── shaders/                     # 7 个子目录，共 113 个 .glsl 文件
├── fonts/                       # 内置 Inter / NotoSansCJK-Bold / NotoSerifCJK-Bold / uosc & modernz 图标字体
├── icc/                         # DCI-P3 / ITU-R BT.2020(beta) / BT.709 通用 ICC 文件
├── osc-style/                   # ModernGlass（含 modernz.lua + thumbz.lua）与 ModernZ 备选皮肤
└── archive/                     # 已停用但存档保留的旧脚本与配置（如 sub-select / changerefresh / trakt-scrobble）
```

> 注：经本地检视 `mpv.conf:598` 启用了 `input-default-bindings=no`，意味着该仓库假定用户**完整采用其 `input.conf`**。

---

## 2. 视频渲染与画质优化

以下表格对比 `dyphire/mpv-config` 的**实际启用值**、本地 **`mpv 0.42.0` 默认值**以及针对 Linux/Wayland 的差异说明：

| 维度 | `dyphire/mpv-config` 实际值 | 源码位置 | `mpv 0.42.0` 默认值 | 平台/版本说明 |
| :--- | :--- | :--- | :--- | :--- |
| 视频输出 `vo` | `gpu-next` | `mpv.conf:11` | `gpu-next` | 基于 `libplacebo`（本地 `v7.387.0`），支持 RPU 杜比视界解析映射（<https://mpv.io/manual/master/#options-vo>） |
| 图形 API `gpu-api` | `d3d11` | `mpv.conf:15` | 自动 | **Windows 专用**；注释明确 Linux 推荐 `vulkan`（`gpu-context=waylandvk`） |
| 硬解 `hwdec` | `auto-copy-safe` | `mpv.conf:30` | `no` | 优先保障滤镜与着色器兼容性；但跨卡/高帧率 4K60+ 有拷贝开销 |
| 默认色彩管理 | `[Target]`：`icc-profile=""`, `icc-profile-auto=no`, `target-prim=auto`, `target-contrast=auto` | `mpv.conf:676,726-734` | 无 ICC | 仓库内置 `[ICC]`/`[ICC+]`（`mpv.conf:711-724`），但未默认启用 |
| 抖动 `dither` | `[Dither]`：`dither-depth=auto`, `dither=fruit`, `dither-size-fruit=6` | `mpv.conf:677,736-739` | `fruit` / `auto` / `6` | 备选 `[Dither+]` 为 `error-diffusion` + `floyd-steinberg`（更耗 GPU） |
| 放大/色度/缩小 `[HQ]` | `scale=ewa_lanczossharp`, `cscale=bilinear`, `dscale=lanczos`, `scale-antiring=0.5`, `dscale-antiring=0.5`, `sigmoid-upscaling=yes`, `correct-downscaling=yes`, `linear-downscaling=no`, `linear-upscaling=no` | `mpv.conf:682,780-791` | `scale=lanczos`, `dscale=hermite` | 注意并非直接调用 mpv 内置 `profile=high-quality`；色度保保守 `bilinear`，线性缩小关以配合 `SSimDownscaler.glsl` |
| 去色带 `[DeBand-low]` | `deband=no`（主开关关），参数 `iterations=1`, `threshold=48`, `range=16`, `grain=16` | `mpv.conf:683,791-798` | `deband=no` | 实际由条件组 `[Deband]` 对 `<24 bpp` 非 8K 源自动开启；备选 `DeBand-medium`(2/64/16/24) 与 `DeBand-high`(3/64/16/24) |
| HDR→SDR `[HDR2SDR]` | `tone-mapping=auto`, `gamut-mapping-mode=auto`, `hdr-contrast-recovery=0.30`, `hdr-compute-peak=auto`, `hdr-peak-percentile=99.995`, `hdr-peak-decay-rate=20`, `hdr-scene-threshold-low=1.0`, `hdr-scene-threshold-high=3.0`, `allow-delayed-peak-detect=no` | `mpv.conf:686,814-840` | `hdr-contrast-recovery=0`, `hdr-peak-percentile=0` | `mpv 0.42.0` 中 `--tone-mapping-param` 不再作用于 `gpu-next`，改用 `--tone-mapping-knee-*` / `--hdr-film-strength` 等；参见下文偏差说明 |
| 帧同步与插值 `[Tscale]` | `video-sync=display-resample`, `interpolation`（`yes`）, `tscale=oversample` | `mpv.conf:679,746-751` | `video-sync=audio`, `interpolation=no` | 类 Smooth Motion；备选 `[Tscale+]` 使用 `tscale=sphinx` + `tscale-blur=0.65` |
| 运动估计插值 `[Tscale-motion]` | 默认未启用（`interpolation=motion`, `motion-algo=gather`, `motion-trace-steps=3`） | `mpv.conf:681,761-778` | release `0.42.0` 无此选项 | 仅 `0.42.0-303+ / 0.43.0` 可用；**当前 nixpkgs 的 `mpv 0.42.0` 实测不支持** |
| 软件缩放备选 `[SWscaler]` | 默认未启用（`sws-allow-zimg=no`, `sws-scaler=bicublin`, `zimg-fast=no`） | `mpv.conf:689,855-869` | `sws-allow-zimg=yes` | 仅在格式转换回退软件路径时生效 |

> **Primary-Source 校验发现（默认值偏差）**：
> `mpv.conf:273` 与 `mpv.conf:822` 写有 `tone-mapping-knee-adaptation=0.3` 并注释“默认 0.3”；但在本地 `mpv 0.42.0 --list-options` 实测中，该项默认值为 **`0.4`**（`Float (0 to 1) (default: 0.4)`）。另外 `mpv.conf:820` 注释将 `--tone-mapping-knee-offset` 设 `1.0` 称与默认一致（实测确实为 `1.0`）。

---

## 3. 着色器（GLSL Shaders）与自动 Profile 策略

### 3.1 内置着色器集合与 Profile 映射

`shaders/` 共收录 **113 个 `.glsl` 文件**：`Ani4k` (4)、`Anime4K` (49)、`AnimeJaNai` (2)、`igv` (8)、`nnedi3` (20)、`other` (20)、`ravu` (10)。其中 `mpv.conf:872-913` 定义了 10 个互斥的着色器常规 Profile（默认启用 `profile=NNEDI3`，`mpv.conf:693`）：

| Profile 名 | 实际加载的 GLSL（顺序） | 适用场景 | 性能开销评估 | 备注 |
| :--- | :--- | :--- | :--- | :--- |
| **`NNEDI3`**（默认） | `nnedi3/nnedi3-nns32-win8x4.glsl` + `igv/SSimDownscaler.glsl` | 通用实拍与动画 | 中 | 仓库推荐默认，抑锯齿/振铃均衡 |
| `NNEDI3+` | `nnedi3/nnedi3-nns64-win8x4.glsl` + `igv/SSimDownscaler.glsl` | 通用高质量 | 高（开销倍增） | `win8x6` 变体更重 |
| `ravu-zoom` | `ravu/ravu-zoom-ar-r3.glsl` + `igv/SSimDownscaler.glsl` | 通用放大（≤4×） | 中 | 超过 4× 放大不如内置 EWA |
| `FSRCNNX` | `igv/FSRCNNX_x2_8-0-4-1.glsl` + `igv/SSimDownscaler.glsl` | 高清源（≥1.2× 触发） | 中高 | 低清源易引入瑕疵 |
| `FSRCNNX+` | `igv/FSRCNNX_x1_16-0-4-1_distort.glsl` + `igv/SSimDownscaler.glsl` | 标清/低清去伪影 | 中高 | **会被 `[SD]` 条件组自动触发** |
| `AnimeJaNai` | `AnimeJaNai/AnimeJaNaiV3L1_HD_x2.glsl` + `igv/SSimDownscaler.glsl` | 动画超分（4019 行） | 很高 | 观感偏锐、有涂抹感 |
| `Ani4K` | `Ani4K/Ani4Kv2_ArtCNN_C4F32_i2.glsl` + `igv/SSimDownscaler.glsl` | 动画高质量超分（4046 行） | 极高 | **Linux 路径大小写 Bug**（实际目录 `Ani4k`） |
| `AniSD` | `Ani4K/AniSD_ArtCNN_C4F32_i4.glsl` + `igv/SSimDownscaler.glsl` | SD 动画超分（4046 行） | 极高 | **Linux 路径大小写 Bug**（实际目录 `Ani4k`） |
| `Anime4K` | `igv/KrigBilateral.glsl` + `Anime4K/glsl/Restore/Anime4K_Restore_CNN_Soft_M.glsl` + `Anime4K_Clamp_Highlights.glsl` + `igv/SSimDownscaler.glsl` | 动画去伪影抗锯齿 | 中低 | 注意仓库 `manager.json:116` 误写 `Anime4k`（实际 `Anime4K`） |
| `SSIM` | `igv/SSimSuperRes.glsl` + `igv/SSimDownscaler.glsl` | 4K 或低性能设备 | 低 | 仅修正内置缩放器，不与 CNN 超分混用 |

`mpv.conf:638-654` 注释区还列出并随库分发了若干可按需追加的辅助着色器：`other/PixelClipper.glsl`（抗振铃，186 行）、`other/JointBilateral.glsl`（仅 `gpu-next`，轻量色度升频，165 行）、`other/nlmeans_luma.glsl`（仅 `gpu-next`，高开销降噪，1035 行）、`igv/KrigBilateral.glsl`（色度升频，213 行）、`igv/adaptive-sharpen.glsl`（自适应锐化，不适合缩小场景）、`other/colorlevels.glsl`（RGB 电平调整）。

> **Linux 路径大小写陷阱（已核实）**：
> `shaders/` 实际目录名为 `Ani4k` 与 `Anime4K`，而 `mpv.conf:648,899,904` 使用了 `~~/shaders/Ani4K/...`，`manager.json:116` 使用了 `~~/shaders/Anime4k`。在 Windows NTFS 上无感，在 Linux Btrfs/ext4 下会直接找不到着色器文件。

### 3.2 条件自动 Profile（`profile-cond`）

官方机制说明：<https://mpv.io/manual/master/#conditional-auto-profiles>。仓库在 `mpv.conf:938-1127` 中**实际启用**了 17 个条件 Profile：

| Profile | 触发条件 `profile-cond` | `profile-restore` | 核心动作 | 源码行 |
| :--- | :--- | :--- | :--- | :--- |
| `[SD]` | `height <= 720 or width <= 720` | `copy` | 套用 `profile=FSRCNNX+` | `mpv.conf:938-942` |
| `[Deband]` | `get("video-params/average-bpp") < 24 and not (w > 7000 or h > 3000)` | `copy` | `deband=yes`（<10bit YUV420 开启，8K 禁用） | `mpv.conf:944-948` |
| `[hdr-2390]` | `p.tone_mapping == "bt.2390" and p.current_vo == "gpu-next"` | `copy` | `tone-mapping-knee-offset=2.0` | `mpv.conf:950-953` |
| `[peak-percentile]` | `get("video-params/avg-pq-y") < 0.21 and p.current_vo == "gpu-next"` | `copy` | `hdr-peak-percentile=99.8`（压制暗场孤立高光闪烁） | `mpv.conf:961-964` |
| `[SDR-gamut]` | `primaries ~= "bt.709" and gamma == "bt.1886"` | `copy` | `gamut-mapping-mode=clip` | `mpv.conf:966-970` |
| `[SDR-target]` | `gamma == "bt.1886" and not get("inverse-tone-mapping") and current_vo == "gpu-next"` | `copy` | `target-colorspace-hint=no` | `mpv.conf:972-976` |
| `[HDR]` | `get("video-params/max-luma") > 203` | `copy` | 切 `target-colorspace-hint=auto`、`hdr-reference-white=100`、`blend-subtitles=no`、`deband=no`、`vf=""` | `mpv.conf:987-997` |
| `[HDR-PASS]` | `max-luma > 203 and video-target-params/max-luma > 203 and gpu-next` | `copy` | 清空 ICC、启用 HDR 直通、禁用反向映射 | `mpv.conf:999-1014` |
| `[video-sync]` | 音视频速率修正超出 `[0.96, 1.04]` 且非高帧/高刷 | `copy-equal` | `video-sync=display-tempo`（防止变调） | `mpv.conf:1016-1020` |
| `[motion-sp]` | `width * height >= 2400 * 1200` | `copy` | `motion-scale=0.5`（仅 `interpolation=motion` 有效） | `mpv.conf:1022-1026` |
| `[8k-fix]` | `w > 7000 or h > 3000` | `copy` | `hwdec=auto-safe`、`video-sync=audio`、清空着色器与 `vf`、关 `deband` | `mpv.conf:1035-1043` |
| `[pgs-fix]` | `get("video-params/aspect") > 16 / 9` | `copy` | `stretch-image-subs-to-screen=yes`（应对宽银幕内封 PGS 错位） | `mpv.conf:1045-1049` |
| `[pause]` | `pause` | `copy` | `ontop=no` | `mpv.conf:1064-1068` |
| `[maximized]` | `window_maximized and vid and not albumart` | `copy-equal` | `auto-window-resize=no` | `mpv.conf:1076-1080` |
| `[minimized]` | `window_minimized and vid and not albumart` | `copy-equal` | `pause` | `mpv.conf:1082-1086` |
| `[end]` | `idle_active` | — | `no-fullscreen` + `no-window-maximized` | `mpv.conf:1088-1092` |
| `[media-title]` | `path:find('://') ~= nil or path:find('^magnet:') ~= nil` | `copy` | 窗口标题与列表改用 `${media-title}` | `mpv.conf:1094-1100` |

另有被注释掉的可选示例：`[VCB-Studio]`、`[hdr-spline]`、`[RTX-HDR]`（依赖 `d3d11vpp`，仅 Windows+NVIDIA）、`[fps-fix]`、`[deinterlace]`、`[audio-filter]`（`dynaudnorm`）、`[image]`、`[audio]`、`[TV]`（依赖 Windows `display-info.dll`）。

---

## 4. 音频、字幕与本地化优化

### 4.1 音频配置

- **设备与驱动**：`audio-device=auto`、`ao=wasapi`（`mpv.conf:411,417`；**Linux 须改为 `pipewire,pulse,alsa` 或保持默认**）、`audio-channels=7.1,5.1,stereo`（`mpv.conf:412`；作者指出避免 `auto-safe` 下混丢声道，但 Linux PipeWire 环境应实测确认）。
- **播放行为**：`gapless-audio=no`（`mpv.conf:433`）。
- **外挂音轨匹配**：`audio-file-auto=fuzzy`（`mpv.conf:437`）、`audio-file-paths=audio;audios;audio 5.1;audios 5.1;audio 7.1;audios 7.1;音轨`（`mpv.conf:441`——**注意 Linux 分隔符必须把 `;` 改为 `:`**）。
- **语言优先级**：`alang=japanese,jpn,jap,ja,jp,english,eng,en`（`mpv.conf:443`；偏向原声动画/英文内容）。
- **音量归一化 / 滤镜（注释示例）**：`mpv.conf:607-627` 提供了按需开启的 `lavfi=[dynaudnorm=...]` 与 `lavfi=[loudnorm=...]` 模板，以及 `scaletempo` / `scaletempo2` / `rubberband` 对比说明（当前默认已为 `scaletempo2`）。

### 4.2 字幕与中文字体本地化

- **编码与匹配**：`sub-codepage=gb18030`（`mpv.conf:461`；优先 UTF-8，回退时对文本字幕使用 GB18030）、`sub-auto=fuzzy`（`mpv.conf:465`）、`sub-file-paths=sub;subs;subtitles;字幕`（`mpv.conf:468`——**Linux 须改用冒号 `:`**）。
- **语言优先级**：`slang=chs,sc,zh-Hans,zh-CN,cht,tc,zh-Hant,zh-HK,zh-TW,chi,zho,zh`（`mpv.conf:471`）；并辅以 `script-opts/trackselect.conf` 按元数据关键字（排除 `sing/song/comment/danmaku/xml/弹幕`，偏好双语/简繁/特效）做更精细的自动选轨。
- **HDR 与图形字幕**：`image-subs-hdr-peak=sdr`（`mpv.conf:486`；避免 HDR 场景下 PGS 字幕刺眼）；`[HDR]` 中关闭 `blend-subtitles=no`（`mpv.conf:995`）；`[pgs-fix]` 对 `aspect > 16/9` 自动开 `stretch-image-subs-to-screen=yes`（`mpv.conf:1045-1049`）。
- **无内置样式文本字幕外观**：`sub-font="Noto Sans CJK SC"`、`sub-font-size=50`、`sub-bold=yes`、`sub-outline-size=0.5`、`sub-shadow-offset=0.5`、`sub-color="#FFFFFF"`、`sub-outline-color="#000000"`、`sub-back-color="#000000"`（`mpv.conf:508-516`）。
- **ASS 兼容性备选（注释/快捷键切换）**：`mpv.conf:453-504` 与 `input.conf:200-217` 覆盖了 `sub-ass-override`、`sub-ass-vsfilter-color-compat`、`sub-ass-use-video-data`、`sub-ass-style-overrides=ScaledBorderAndShadow=no`、`sub-fix-timing`（官方说明：<https://mpv.io/manual/master/#options-sub-fix-timing>）、`sub-vsfilter-bidi-compat`、`sub-ass-force-margins` 等。
- **字体自动发现**：随库提供 `scripts/sub-fonts-dir-auto.lua`，在播放本地文件时自动探测同级 `Fonts`/`fonts` 目录并写入 `file-local-options/sub-fonts-dir`。

---

## 5. 缓存、网络流媒体与起播体验

### 5.1 实际配置项

| 选项 | `dyphire/mpv-config` 状态 | 本地 `mpv 0.42.0` 默认值 | 说明 |
| :--- | :--- | :--- | :--- |
| `demuxer-max-bytes` | **注释掉**（示例 `500MiB`，`mpv.conf:136`） | `150.000 MiB` | 默认启用自动缓存（`cache=auto`） |
| `demuxer-readahead-secs` | **注释掉**（示例 `20`，`mpv.conf:137`） | `1` 秒 | 影响预读时长与抗网络抖动能力 |
| `curl-enabled` | `yes`（`mpv.conf:589`） | `yes` | mpv 0.42.0 新增 libcurl 后端，支持 HTTP/2、HTTP/3 与连接复用 |
| `curl-http-version` | `auto`（`mpv.conf:590`） | `auto` | 自动协商 HTTP/2 等 |
| `curl-connect-timeout` | `10`（`mpv.conf:591`） | `30` 秒 | 缩短无效地址卡死等待 |
| `curl-max-retries` | `3`（`mpv.conf:592`） | `5` 次 | 可寻址流可恢复错误透明重试 |
| `tls-verify` | `yes`（`mpv.conf:593`） | `yes` | 0.42.0 起默认校验证书 |
| `curl-max-request-size` | 注释掉（示例 `64MiB`，`mpv.conf:594`） | `0 B`（不拆分） | 拆分为 Range 请求可规避长连接限速/断流 |
| `curl-buffer-size` | 注释掉（示例 `4MiB`，`mpv.conf:595`） | `4.000 MiB` | 生产者环形缓冲 |
| `ytdl_hook`：`try_ytdl_first` | `yes`（`script-opts/ytdl_hook.conf:4`） | `no` | 配合常见扩展名 `exclude` 黑名单 |
| `hr-seek` / `hr-seek-framedrop` | `yes` / `no`（`mpv.conf:111,113`） | `default` / `yes` | 精确跳转利于声画同步，但远程高码率拖进度条开销更大 |

### 5.2 结合远程 Jellyfin + `embyToLocalPlayer` 的分析

本仓库 [emby-to-local-player.nix](file:///home/klchen/dotfiles/modules/media/emby-to-local-player.nix#L10-L76) 通过本地 HTTP 桥接向 `mpv` 传递 `https://jellyfin.klchen.duckdns.org` 的流地址。针对该公网 HTTPS 流媒体场景：

1. **建议显式放大缓冲**：将 `demuxer-max-bytes=500MiB`（或视内存设为 `300MiB–500MiB`）和 `demuxer-readahead-secs=60`（而非仅 1 秒默认），能明显降低公网波动导致的卡顿；若出现反代长连接断开或单连接限速，可测试 `curl-max-request-size=64MiB`。
2. **保留 `curl-enabled=yes` 与 `tls-verify=yes`**：与公网 HTTPS 域名完美契合，`curl-connect-timeout=10` 可加快失败反馈；但 `curl-max-retries` 可维持默认 `5`（不降到 `3`）以增强公网抗断连。
3. **不要抄 `try_ytdl_first=yes`**：Jellyfin/Emby 的直链 URL 常为无文件后缀的 API 路径（如 `/Videos/<id>/stream?...`），无法被 `ytdl_hook.conf:8` 的后缀黑名单排除，启用 `try_ytdl_first=yes` 会导致每次起播先等待 `yt-dlp` 探测失败，显著拖慢起播。
4. **维持 `thumbfast` 的 `network=no`**（`script-opts/thumbfast.conf:20`）：避免悬停进度条时对远程 Jellyfin 发起并发额外连接和解码负载。

---

## 6. 核心 Lua 脚本与 `nixpkgs.mpvScripts` 核验矩阵

已对本仓库锁定 `nixpkgs`（`a349d4b3ce421fa2a68b233bf13609665ebf0884`）执行 `nix eval` 核验所有 `pkgs.mpvScripts`（及 `eisa01` / `occivink` 子集合）属性名与版本：

| 脚本（`scripts/`） | 配套 `script-opts/` | 功能定位 | `nixpkgs.mpvScripts` 对应包 | 差异与 Linux 兼容性 |
| :--- | :--- | :--- | :--- | :--- |
| `uosc/` | `uosc.conf` | 现代 OSC/右键菜单 UI | `uosc` (`5.13.0`) | 通用；注意 `uosc.conf` 中 `controls` 引用了未收录脚本，`default_directory={drives}`（Unix 回退 `/`），`refine=sorting` 仅 Windows |
| `thumbfast.lua` | `thumbfast.conf` | 进度条预览缩略图 | `thumbfast` (`0-unstable-2026-06-28`) | 通用；**须去掉 `direct_io=yes`**（仅 Windows） |
| `autoload.lua` | `autoload.conf` | 同目录自动加入播放列表 | `autoload` (`0.42.0`) | 通用；`etlp` 会传 `autoload-disabled=yes` 自动禁用 |
| `playlistmanager.lua` | `playlistmanager.conf` | 增强播放列表管理 | `mpv-playlistmanager` (`0-unstable-2026-03-16`) | 仓库用 `dyphire` `dev` fork；通用（仅目录创建分支含 PowerShell） |
| `quality-menu.lua` | `quality-menu.conf` | yt-dlp 清晰度/音轨菜单 | `quality-menu` (`4.2.1`) | 版本一致；仅看流媒体视频站时有用 |
| `evafast.lua` | `evafast.conf` | 右键单击快进/长按倍速 | `evafast` (`0-unstable-2024-02-09`) | 仓库用 `po5/evafast` `rewrite` 分支；通用 |
| `chapterskip.lua` | `chapterskip.conf` | 片头/片尾/静音跳过 | `chapterskip` (`0-unstable-2022-09-08`) | **差异较大**：仓库用 `dyphire` fork（`v.2026-04-30`），新增 `enable_position_inference`、`button_*`、`silence_*`、`history_path`；nixpkgs 为上游旧版 |
| `blacklist-extensions.lua` | `blacklist_extensions.conf` | 按扩展名过滤播放列表 | `blacklistExtensions` (`0-unstable-2025-11-01`) | 通用 |
| `dynamic-crop.lua` | `dynamic_crop.conf` | 自动黑边裁剪 | `dynamic-crop` (`0-unstable-2024-09-14`) | 需 `hwdec=no` 或 `-copy` |
| `sponsorblock_minimal.lua` | `sponsorblock_minimal.conf` | YouTube/B站赞助段跳过 | `sponsorblock-minimal` (`0-unstable-2025-12-21`) | 通用 |
| `simplehistory.lua` | `simplehistory.conf` | 历史记录与恢复菜单 | `eisa01.simplehistory` | 仓库用 `dyphire` `dev` fork；通用 |
| `simplebookmark.lua` | `simplebookmark.conf` | 书签列表 | `eisa01.simplebookmark` | 仓库用 `dyphire` `dev` fork；通用 |
| `undoredo.lua` | — | 跳转撤销/重做 | `eisa01.undoredo` | 仓库用 `dyphire` `dev` fork；通用 |
| `autosubsync/` | `autosubsync.conf` | 字幕轴自动对齐 | `autosubsync-mpv` (`0-unstable-2024-10-29`) | 仓库用 `dyphire` fork；示例 conf 写死 `.exe` 路径，Linux 改指向 `ffmpeg`/`ffsubsync`/`alass` |
| `simple-mpv-webui/` | `webui.conf` | Web 远程控制 | `simple-mpv-webui` (`3.0.0`) | 通用（按需） |
| `uosc_danmaku/` | `uosc_danmaku.conf` | 在线弹幕（dandanplay） | `uosc-danmaku` (`2.1.0`) | 通用；`uosc_danmaku.conf:44` 字体需从 `Microsoft YaHei` 改 Linux 中文字体 |
| `osc-style/ModernGlass` | — | 备选现代皮肤（非默认） | `modernz` (`0.3.3`) | 仅在不用 `uosc` 时选其一 |
| `trackselect.lua` | `trackselect.conf` | 智能多语言/关键字选轨 | 未收录（`mpv-sub-select` 可部分替代） | 极实用；无 Windows 依赖 |
| `inputevent.lua` | `inputevent.conf` | 单击/双击/长按+条件键位 | 未收录 | 通用 |
| `recentmenu.lua` | `recentmenu.conf` | uosc 集成近期播放菜单 | 未收录 | 通用 |
| `auto-save-state.lua` | `auto_save_state.conf` | 周期性写 `watch_later` | 未收录 | 与 Jellyfin 进度同步场景慎用 |
| `persist_properties.lua` | `persist_properties.conf` | 跨会话记忆音量等属性 | 未收录 | 通用 |
| `fix-avsync.lua` | — | 切音频设备后修正滤镜不同步 | 未收录 | 通用 |
| `sub-fonts-dir-auto.lua` | — | 自动挂载同目录 `Fonts/` | 未收录 | 通用（本地动漫场景非常有用） |
| `cycle-commands.lua` | — | 循环切换命令 | 未收录 | 通用 |
| `sub-assrt.lua` / `sub-fastwhisper.lua` | `sub_assrt.conf` / `sub_fastwhisper.conf` | 射手字幕下载 / Whisper 生成 | 未收录 | 按需（需 API Key 或本地模型） |
| `file-browser/` | `file_browser.conf` | 内置文件浏览器 | 未收录 | 需关 `auto_detect_windows_drives` 并改 `file-browser-keybinds.json` 中的 `powershell` |
| `history-bookmark.lua` / `chapter-make-read.lua` / `slicing_copy.lua` / `sub_export.lua` / `mpv-animated.lua` / `mpv-cropscreen.lua` / `delete-current-file.lua` / `mpv-torrserver.lua` | 同名 `.conf` | 各类辅助工具 | 未收录 | 部分代码包含 `powershell` 分支（及 `history_bookmark.conf:12` 的 `%APPDATA%` 路径） |
| `display-info.dll` / `hdr-mode.lua` / `open_dialog.lua` / `dyn_menu.lua` / `pip.lua` / `manager.lua` | 同名 `.conf` / `manager.json` | 显示器信息/自动 HDR/原生弹窗/菜单/画中画/更新器 | **不适用 NixOS/Linux** | **Windows 专用**（DLL、PowerShell、Win32/DWM 或与 Nix 声明式管理冲突） |

> 补充：当前 `modules/media/default.nix` 已启用的 `reload` 与 `encode` 在 `dyphire/mpv-config` 中未使用；nixpkgs 另提供 `mpris` (`1.3`) 用于 Linux 桌面 MPRIS 媒体控制（推荐替代 Windows 的 `media-controls` / SMTC）。

---

## 7. 针对本仓库的分层落地清单与避坑指南

### 7.1 分层落地建议

#### L1：必选低开销（推荐优先写入 [modules/media/default.nix](file:///home/klchen/dotfiles/modules/media/default.nix)）

- **渲染与硬件基础**：`vo = "gpu-next"`、`gpu-api = "vulkan"`、`gpu-context = "waylandvk"`（Linux 主机；若未来复用至 macOS 则按平台区分 `lib.mkIf pkgs.stdenv.hostPlatform.isLinux`）、`hwdec = "auto-copy-safe"`（待实机确认无跨卡拷贝瓶颈后再评估是否固定 `nvdec-copy`/`vaapi-copy`/`vulkan`）。
- **基础画质**：`profile = "high-quality"` 或精简版 `[HQ]` 核心项（`scale = "ewa_lanczossharp"`、`cscale = "bilinear"`、`dscale = "lanczos"`、`scale-antiring = 0.5`、`dscale-antiring = 0.5`、`sigmoid-upscaling = true`、`dither-depth = "auto"`、`dither = "fruit"`）；`[Deband]` 条件组（仅 `<24 bpp` 且非 8K 自动开 `deband=yes`）。
- **中文与字幕体验**：`alang`、`slang`、`sub-codepage = "gb18030"`、`sub-auto = "fuzzy"`、`sub-file-paths = "sub:subs:subtitles:字幕"`（冒号分隔！）、`audio-file-paths = "audio:audios:音轨"`、`image-subs-hdr-peak = "sdr"`、`osd-font`/`sub-font`（使用系统已安装的 CJK 字体）、`screenshot-format = "webp"`。
- **公网流媒体缓冲（服务 Jellyfin）**：`demuxer-max-bytes = "400MiB"`、`demuxer-readahead-secs = 60`、`curl-enabled = true`、`curl-connect-timeout = 10`、`tls-verify = true`；保持 `ytdl_hook` 的 `try_ytdl_first = no`。
- **低开销脚本（全走 `nixpkgs.mpvScripts`）**：`uosc`、`thumbfast`（`network = no`、`hwdec = yes`，**去掉 `direct_io=yes`**）、`autoload`、`mpris`（替代 Windows SMTC）、保留现有 `reload` / `encode`；`uosc.conf` 建议开 `autoload = no`（避免绕过 `embyToLocalPlayer`）。

#### L2：进阶画质（按实机性能与偏好启用）

- **色彩与 HDR→SDR**：在 Niri 尚无 HDR 前启用 `HDR2SDR` 思路（`hdr-contrast-recovery = 0.30`、`hdr-peak-percentile = 99.995`、`hdr-compute-peak = "auto"`、`allow-delayed-peak-detect = false`）与 `[peak-percentile]`（暗场 `avg-pq-y < 0.21` 时 `99.8`），不启用 `[HDR-PASS]` 与 `[SDR2HDR]`。
- **平滑插值**：若偏好 24fps→高刷丝滑感，可启用 `video-sync = "display-resample"`、`interpolation = true`、`tscale = "oversample"`（可加 `[video-sync]` 防止变速变调）；若偏好原生 24fps 节奏感则关闭。**暂不启用 `interpolation=motion`**（release `mpv 0.42.0` 不支持）。
- **轻量着色器**：优先 `SSimDownscaler.glsl` + `SSimSuperRes.glsl` 或 `KrigBilateral.glsl`；重负载神经网络超分（`NNEDI3`、`FSRCNNX`、`Ani4k`、`AnimeJaNai`）建议做成手动按需切换的 profile，而非全局常驻（尤其双显卡环境需先确认实际渲染 GPU）。

#### L3：按需脚本与增强

- 若常看本地动漫或生肉字幕：可通过 `pkgs.mpvScripts.buildLua` 补充打包 `trackselect.lua`、`sub-fonts-dir-auto.lua`，或直接启用 nixpkgs 的 `mpv-sub-select`、`mpv-playlistmanager`、`evafast`、`eisa01.simplehistory`、`eisa01.simplebookmark`、`eisa01.undoredo`、`autosubsync-mpv`、`uosc-danmaku`（务必改 `fontname`）。
- 仅在需要跳过片头片尾时引入 `chapterskip`（注意 nixpkgs 为旧上游版，若想用 `dyphire` fork 的位置推断与按钮 UI 需单独打包）。

### 7.2 冲突与避坑清单

#### A. 与 `embyToLocalPlayer` 的交互核查

经直接核查本地 derivation 源码 `/nix/store/...-emby-to-local-player-.../libexec/emby-to-local-player/utils/players.py`（行 80–145、211–277）：

| 冲突点 | `embyToLocalPlayer` 实际行为 | `dyphire/mpv-config` 行为 | 风险与处理方式 |
| :--- | :--- | :--- | :--- |
| **`input-ipc-server`** | 自动生成随机 `/tmp/<pipe>.pipe` 并传 `--input-ipc-server=...`（`players.py:85,129`）以回传进度/注入章节/追加剧集 | `input-ipc-server=\\.\pipe\mpvsocket`（`mpv.conf:134`） | **直接删除**；既不适用 Linux，也不应写死静态 socket（静态值会阻断多实例，详见 `players.py:72-73,93`） |
| **`autoload` 与播放列表** | 传 `--script-opts-append=autoload-disabled=yes`（`players.py:130`）禁用 `autoload.lua` | `scripts/autoload.lua` 使用 `options.read_options(o, nil, ...)`（`autoload.lua:51`），`uosc.conf:159` 设 `autoload=no` | 只要保持 `uosc` 的 `autoload=no` 就完全兼容；**切勿开启 `uosc` 内置 `autoload=yes`**（它不读取 `autoload-disabled`） |
| **`idle` 与 `[end]`** | 传 `--idle=once`（`players.py:131`） | `idle=yes`（`mpv.conf:105`），`[end]` 在 `idle_active` 时退全屏 | 命令行优先于配置文件，Jellyfin 启动时仍会是 `once`；建议全局直接设为 `idle=once` |
| **进度保存与同步** | `update_progress = yes`（`emby-to-local-player.nix:50`），启动时传 `--start=<sec>`（`players.py:122,126`） | `save-position-on-quit=yes`（`mpv.conf:114`）+ `auto-save-state.lua` | 可能导致本地 `watch_later` 与 Jellyfin 服务端跨设备进度打架（重播或换端续播后）；**建议不要默认启用 `save-position-on-quit=yes` 或 `auto-save-state.lua`**，或仅对本地路径开启 |
| **窗口标题与 OSD** | 传 `--force-media-title=...` 与 `--osd-playing-msg=...`（`players.py:111-112`） | `title=...`（`mpv.conf:64`）与 `[media-title]`（`mpv.conf:1094`） | 命令行优先，兼容；`[media-title]` 亦只显示 `${media-title}` |
| **全屏启动** | 按配置传 `--fullscreen=yes`（`players.py:132-133`） | 注释掉 `#fs`（`mpv.conf:67`） | 保持不全局写死 `fs`，由 `etlp` 按需控制 |
| **外挂/内嵌字幕选择** | 外挂传 `--sub-files-toggle=...`（`players.py:103`），内嵌传 `--sid=...`（`players.py:98`），按 `subtitle_priority` 挑选（`emby-to-local-player.nix:71`） | `trackselect.lua` 默认 `force=no` | 若引入 `trackselect.lua`，**严禁开启 `force=yes`**，以免覆盖 `etlp` 显式选轨 |
| **全局键位清空** | — | `input-default-bindings=no`（`mpv.conf:598`） | **强烈建议不要抄**；否则未手动补齐 `input.conf` 时空格/方向键/`q` 都会失效 |

#### B. 与 Wayland / Niri 的兼容性

- 宿主桌面使用 `niri`（[modules/de/niri/default.nix](file:///home/klchen/dotfiles/modules/de/niri/default.nix)）。本地 `mpv --gpu-context=help` 已确认支持 `waylandvk` 与 `vulkan`。
- **HDR 与色彩管理现状**：截至 2026 年，Niri（基于 Smithay）尚不支持原生 HDR 与 `wp_color_management` / ICC 协议。因此 `dyphire/mpv-config` 中的 `[HDR-PASS]`、`[SDR2HDR]` 以及 `target-colorspace-hint=auto` 无法在 Niri 下实现真 HDR 直通，应保持 `HDR2SDR` 色调映射路径。
- **应移除的 Windows 专属/异常选项**：`gpu-api=d3d11`、`ao=wasapi`、`window-corners=roundsmall`、`snap-window=yes`、`ontop`（平铺合成器下不符合预期）、`no-title-bar`、`d3d11-*`、`rtx-hdr`/`rtx-vsr`、`display-info.dll`、`hdr-mode.lua`、`open_dialog.lua`、`dyn_menu.lua`、`pip.lua`。

#### C. 与 AMD Raphael iGPU + NVIDIA dGPU 双显卡（`a99r50`）

- [modules/hosts/a99r50/default.nix](file:///home/klchen/dotfiles/modules/hosts/a99r50/default.nix#L69-L110) 同时启用了 AMD Raphael iGPU（`PCI:12:0:0`）和 NVIDIA dGPU（`PCI:1:0:0`，`open = true` + `nvidia-vaapi-driver` + `vulkan-loader` + `mesa`），且 PRIME `offload`/`sync` 均被注释。
- `hwdec=auto-copy-safe` 在此组合下可能落到 `vaapi-copy` 或 `nvdec-copy`，而 Vulkan 渲染又可能选到任意一张 GPU，存在**跨卡解码→拷贝→渲染**或 **4K60 性能抖动**的风险。
- **实机验证建议**：迁移后通过以下只读诊断命令确认实际选中的设备与解码路径，再决定是否显式固定 `hwdec` 和 `vulkan-device`：
  ```bash
  mpv --msg-level=vd=v,vo=v,cplayer=v <测试视频>
  ```
- 若希望始终用 NVIDIA dGPU 跑 `NNEDI3` / `Ani4k` 等重着色器，可在 `mpv.conf` 显式指定 `vulkan-device`（使用 `vulkaninfo --summary` 的精确设备名或 UUID）。

#### D. 与 NixOS / Home Manager 声明式管理

- 当前 [modules/media/default.nix](file:///home/klchen/dotfiles/modules/media/default.nix#L5-L18) 使用 `pkgs.mpv.override { scripts = ...; }`。迁移时建议统一使用 Home Manager 的 `programs.mpv.{config,profiles,bindings,scripts,scriptOpts}`（避免同时写 `package.override { scripts = ... }` 与 `programs.mpv.scripts` 造成重复加载）。
- **只读路径避坑**：不要把 `gpu-shader-cache-dir`、`watch-later-dir`、`watch-history-path`、`log-file`、`screenshot-template` 指向 `~/.config/mpv/files` 等可能与 Nix store 软链冲突的位置；建议留空使用 mpv 默认 XDG 路径（`~/.cache/mpv`、`~/.local/state/mpv`），或显式指定 `~~cache/` / `~~state/`。
- **着色器管理避坑**：`dyphire/mpv-config` 的 `manager.json` / `manager.lua` 会在运行时拉取并修改 `~/.config/mpv`，与 Nix 声明式只读配置冲突，**不应启用**；若需少量 `.glsl`，应通过 flake input（`flake = false`）或本地 derivation 以 `xdg.configFile."mpv/shaders/..."` 只读链接，并修正 `Ani4k` / `Anime4K` 大小写。

### 7.3 概念示例（仅供参考，未修改 repo）

```nix
# 仅示意 Home Manager 声明式拆分方式（需结合实机验证 vulkan-device / hwdec / 字体名）
programs.mpv = {
  enable = true;
  scripts = with pkgs.mpvScripts; [
    reload
    encode
    uosc
    thumbfast
    autoload
    mpris
  ];
  config = {
    vo = "gpu-next";
    gpu-api = "vulkan";
    gpu-context = "waylandvk";
    hwdec = "auto-copy-safe";
    osc = false;
    idle = "once";
    profile = "high-quality";
    # 缓冲与 libcurl（适配远程 Jellyfin）
    demuxer-max-bytes = "400MiB";
    demuxer-readahead-secs = 60;
    curl-enabled = true;
    curl-connect-timeout = 10;
    tls-verify = true;
    # 语言与字幕（Linux 冒号分隔）
    alang = "japanese,jpn,ja,english,eng,en";
    slang = "chs,sc,zh-Hans,zh-CN,cht,tc,zh-Hant,zh-HK,zh-TW,chi,zho,zh";
    sub-codepage = "gb18030";
    sub-auto = "fuzzy";
    sub-file-paths = "sub:subs:subtitles:字幕";
    audio-file-paths = "audio:audios:音轨";
    image-subs-hdr-peak = "sdr";
    screenshot-format = "webp";
  };
  scriptOpts = {
    uosc.autoload = false;
    thumbfast = {
      network = false;
      hwdec = true;
    };
    ytdl_hook.try_ytdl_first = false;
  };
};
```
