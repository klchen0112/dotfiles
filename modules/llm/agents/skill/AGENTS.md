# Agent Skills 模块维护指南

本目录（`modules/llm/agents/skill/`）通过 `agent-skills-nix`（Home Manager 模块）声明式管理全局 AI Agent skills，由根 `flake.nix` 的 `import-tree ./modules` 自动加载。

当前同步目标的归属分工：
- `targets.agents`（`~/.agents/skills`）：在 `modules/llm/agents/skill/default.nix` 中默认开启，作为通用标准目录。
- 各 agent 专属 target 由对应的 agent 模块自行启用（不要写进 `modules/llm/agents/skill/default.nix`）：
  - `targets.pi`（`~/.pi/agent/skills`）-> `modules/llm/agents/pi.nix`（`den.aspects.pi.homeManager`）
  - `targets.antigravity`（`~/.gemini/config/skills`）-> `modules/llm/agents/google.nix`（`den.aspects.google.homeManager`）
  - 后续新增其他 agent 模块（如 `codex`、`claude`、`opencode` 等）时，同样在其各自模块中声明 `programs.agent-skills.targets.<agent>.enable = true;`。

## 修改时的硬性规范

1. **必须保持 1 层扁平结构（`<dest>/<skill>/SKILL.md`）**
   - 所有 `sources.*` **禁止设置 `idPrefix`**，且必须设置 `filter.maxDepth = 1`。
   - Antigravity 等 agent 只扫描 1 层子目录；任何 2 层及以上嵌套（命名空间目录或上游仓库的分类目录）都会导致 skill 无法被识别。
   - 如果上游仓库本身按分类目录组织 skills（例如 `mattpocock-skills` 下的 `skills/engineering/`、`skills/productivity/`），必须按分类拆分成多个 source，将 `subdir` 直接指向包含各 skill 目录的那一层。

2. **逐一显式控制启停，禁用 `skills.enableAll`**
   - 所有可用 skill 都必须显式列在 `skills.enable` 中，按来源/分类分组。
   - 停用某个 skill 时保留该行并注释（`# "skill-name"`），不要直接删除，方便随时恢复和查看全量清单。

3. **保持 `targets.antigravity.structure = "copy-tree"`**
   - `agent-skills-nix` 默认使用 `symlink-tree`（目录级软链接），Antigravity 的目录遍历器可能跳过目录 symlink；必须维持 `copy-tree`。

4. **处理跨源重名冲突**
   - 去掉 `idPrefix` 后，不同 source 下不能出现同名 skill（`agent-skills-nix` 会在求值阶段报错）。
   - 若未来新增源出现重名，改用 `skills.explicit.<name>` 配合 `rename` 解决；注意 `rename` 的值**不得包含 `/`**，必须仍是单层名称（例如 `"wondelai-foo"`）。

5. **关注描述 Token 预算**
   - Antigravity 所有已启用 skill 共享 20,000 token 的 customization budget。一次启用大量 skill 时，提醒用户按需注释不常用的条目。

## 常见操作流程

### 开关已有 skill
直接编辑 `default.nix` 中的 `skills.enable`，取消注释或注释对应条目即可。

### 新增本地自定义 skill
1. 在 `modules/llm/agents/skill/local/<name>/SKILL.md` 创建 skill（保持 1 层目录结构）。
2. 执行 `git add -N modules/llm/agents/skill/local/<name>/SKILL.md`，让 Git 驱动的 Nix flake 可见该文件。
3. 在 `default.nix` 的 `skills.enable`（`# --- local ---` 分组下）显式加入 `"<name>"`。
4. 按下方「修改后验证」步骤检查格式与 bundle 结构。

### 新增 skill 源仓库
1. 在 `default.nix` 的 `flake-file.inputs` 中添加新输入（普通技能仓库加 `flake = false;`）。
2. 在仓库根目录运行 `nix run .#write-flake` 更新自动生成的 `flake.nix`（**切勿手动编辑 `flake.nix`**），然后锁入新输入：
   ```bash
   nix flake lock --update-input <input-name>
   ```
3. 检查上游仓库的 `SKILL.md` 布局，在 `sources` 中以 `filter.maxDepth = 1`（无 `idPrefix`）添加对应 source；如有多层分类则拆分为多个 source。
4. 将新源发现的全部 skill 按组追加到 `skills.enable`（按用户需求决定默认启用或注释）。

### 更新现有 skill 源并同步清单
1. 更新对应的 flake input 后，检查上游是否新增/删除/重命名了 skill 目录。
2. 同步更新 `default.nix` 中的 `skills.enable`（已删除的移除，新增的补入并按需启用或注释），避免未知 ID 导致 eval 失败。

## 修改后验证

修改完成后按顺序执行：

```bash
# 1. 格式化（在仓库根目录）
nix fmt modules/llm/agents/skill/default.nix

# 2. 验证求值并构建 bundle（确保无未知 ID 或重名冲突）
bundle=$(nix build --no-link --print-out-paths \
  .#nixosConfigurations.a99r50.config.home-manager.users.klchen.programs.agent-skills.bundlePath)

# 3. 确认全部 skill 均为 1 层结构（两个数字必须相等）
ls "$bundle" | wc -l
find -L "$bundle" -maxdepth 2 -mindepth 2 -name "SKILL.md" | wc -l
```

验证通过后，提醒用户重新 switch 系统/Home Manager，并在 `agy` 中运行 `/skills reload`（或新开会话）通过 `/skills` 确认生效。
