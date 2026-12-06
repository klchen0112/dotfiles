# Pi 与 DSH：先让 skill 可见，再决定是否自动加载

**可以，不必让 Pi 调 DSH，也不必先加决策模型。** 两端可共享同一份 `SKILL.md`，各自让当前聊天模型按描述选用（**自然路由**）；要在模型回答前就给它正文，则可显式点名或由扩展**主动加载**。加载的是指令，不是**执行**：不等于已经运行脚本、获得工具权限或完成任务。[Pi 1.6.1 · Skills L3–5、41–53][pi-load]；[DSH 0.2.3-alpha.2 · What the model gets L53–62][dsh-load]。

## 不加模型：先让 DSH 看见技能

本库向 agents、pi 两个目标发布同批 skill（[工作树 skill.nix L39–93](../modules/llm/skill.nix#L39-L93)，含 HEAD `23fdb257` 之外的本地修改）。只读检查见 `~/.agents/skills` 和 `~/.pi/agent/skills` 下的 `mattpocock/engineering/tdd` 均为指向同一 store 目录的符号链接；路由名是文件头（frontmatter）的 [`tdd`][tdd]，不是清单 ID `mattpocock/engineering/tdd`。两端的区别如下：

| 入口 | 不点名时 | 要确定加载时 |
|---|---|---|
| **Pi 1.6.1** | 递归找 `SKILL.md`，支持 symlink；启动时把名称、描述、路径放入系统提示，模型匹配后才读文件，可能漏读。 | `/skill:tdd 为缓存加过期测试`；展开正文，再附上原请求。`disable-model-invocation: true` 留给显式命令。[Skills L41–65][pi-load]、[symlink 修复 L5935][pi-sym] |
| **DSH 0.2.3-alpha.2** | filesystem 每个根只找直接的 `<目录>/SKILL.md` 或顶层 `*.md`，**不递归**。原 `skill` 工具可见时，会话目录列出可调用条目的名称、描述；模型用 `skill({name:"tdd"})` 取正文。 | `请用 /tdd 为缓存加过期测试`；只在直接用户消息的文本块中识别空白或首尾界定的 `/name`，不限首行；须 `userInvocable` 且未被排除。不是 `/skill:tdd`，模型输出 `/tdd` 也无效。[filesystem L34–56][fs]、[tool L176–216][gesture]、[匹配器 L431–459][regex]、[目录 L226–249][catalog] |

**只试一个技能：把整个技能目录链接到 DSH 默认扫描的第一层。** 例如将 `~/.dsh/skills/research` 指向 `~/.agents/skills/mattpocock/engineering/research`。两端仍用同一份正文、脚本和引用，不用拷贝，也不用改预设。前提是所选预设启用了文件系统技能提供器和 `skill` 工具，并保留默认扫描根；[DSH 技能格式及默认根][fs]、[standard 预设][preset]。Home Manager 模块可这样声明（参数中需有 `config`，示例未应用；[同仓库的符号链接写法](../modules/de/hyprspace/default.nix#L20-L21)）：

```nix
home.file.".dsh/skills/research".source =
  config.lib.file.mkOutOfStoreSymlink
    "${config.home.homeDirectory}/.agents/skills/mattpocock/engineering/research";
```

**要整组技能：** 另一种办法是在**当前预设启用的** `skill-filesystem` 的 `config.customSkillDirs` 中追加 `/home/klchen/.agents/skills/mattpocock/engineering`。填技能的直接父目录和绝对路径，而非 `~` 或整个 `mattpocock`；保留已有条目。需要时再加 `mattpocock/productivity`、`wondelai`、`emacs-skills` 或 `ponytail` 各组的绝对路径。[提供器配置][fs-config]、[路径解析][fs-resolve]。

**不要只改 host 同名条目。** [本库的 `nix-tui`、`nix-web`](../modules/llm/dsh.nix#L82-L123) 都是 managed profile。本机两个 profile 的 bundle 列表均含 Web；[base][base] 定义的 host `skill-filesystem` 在 [Web][web] 及 [TUI 0.20.2][tui] 的补丁中被禁用。[standard 预设][preset] 自己挂载了提供器和工具，还有自带的技能目录。只给 host 条目加 `customSkillDirs` 不会更改预设内的提供器。

### 本机实测：哪些技能能被看见？

在仓库根目录直接调用 Pi 1.6.1 的 `loadSkillsFromDir` / `formatSkillsForPrompt`，以及 DSH 0.2.3-alpha.2 的 [FileSystemSkillProvider.list/get][probe]（搭配[只读文件系统][sandbox]、关闭文件监视）。结果来自本机安装树，不是整个会话的技能总数，也不是模型命中率：

| 读取方式 | 发现的技能 | 允许模型调用 | `research` |
|---|---:|---:|---|
| Pi 递归读取 `~/.agents/skills`（单独读 `~/.pi/agent/skills` 结果相同） | 102 | 85 | 在模型提示里 |
| DSH 只用默认文件系统根，不带预设内置目录 | 0 | 0 | 未发现 |
| DSH 额外读 `mattpocock/engineering` | 9 | 8 | 能加载正文 |
| DSH 额外读上述五个组目录 | 102 | 85 | 能加载正文 |

Pi 两次均无诊断；DSH 三次均返回完整列表。数量差异不是错误，例如 [`triage`][triage] 明确只允许手动调用。另用临时 `dshHome` 保留 standard 的内置技能目录，再加入第一层 `research` 链接，提供器从 **1 个内置条目变成 1 个内置 + 1 个 `user-dsh` 条目**；加载的路径和正文来自原技能。没有改动实际的 `~/.dsh`。

## 把决策模型接在用户输入和主模型之间

如果自然语言请求经常漏加载，先给常用技能的 `description` 补上触发条件和反例；Pi 用它决定是否读取，DSH 默认最多展示 500 个字符，最有区分度的条件应放在开头。[Pi 的描述约定][pi-load]、[DSH 的描述长度配置][dsh-desc]。如果仍不可靠，再在主模型收到请求前运行同一个选择器。它只回答「给这句话加载哪份说明？」，返回允许列表中的一个名字或 `none`，不生成命令或文件名。

可以先试三个标签。例如：「先写一个能复现缓存过期的失败测试，再改实现」→ `tdd`；「派后台助手查官方文档，写一份带来源的笔记」→ `research`；「TDD 是什么意思？」→ `none`。第三句虽然出现了技能名，却没要求按该流程做事。[`research` 正文][research] 要求后台委派，所以「查资料，但不要开子代理」也不应自动加载它。`none` 只表示选择器放行原请求。

- **Pi：在 `input` 做选择。** 扩展命令先处理，命中则不进 `input`；否则 `input` → skill 展开 → 模板展开 → `before_agent_start`。只处理空闲时的可信普通文本；显式命令、扩展消息、转向输入原样通过。[Extensions L1112–1159][input]。可用 `ctx.modelRegistry.classify(model, {state:{prompt}, questions:{route:{type:"choice",instructions,criteria}}})`。扩展**无需 codemode**；`models.classify` 才是聊天模型在 codemode 脚本中的入口。例如选用已配置凭据的 TypeSafe Jev；检查 `stopReason`、答案类型及标签。选中且允许自动加载 `tdd` 时才 `transform` 成 `/skill:tdd <原文>`，其余 `continue`；核对当前命令来源、可信文件及 invocation 标志，不能借展开绕开仅限手动的 skill。[Models L158–178、203][models]、[Codemode · Classify L97–134][choice]、[官方扩展示例 L67–87][jev]、[命令来源 L1772–1800][commands]。
- **DSH：在 `agent/pre-step` 处理已从 inbox 取出的消息。** 此时已解析工具、组装提示，尚未向模型发请求。插件先 `await next()`，尊重 `reject`，只对获准进入的直接用户文本路由，跳过显式手势和无新用户输入的工具续步。[agent-loop L286–315][loop]、[waterfall 契约 L339–351][pre]。可在拥有 `tool-skill` 注册的作用域内复用其限制：按该 agent 的 cwd、scope、signal 取完整 snapshot，要求原工具可见且未被同名遮蔽，候选未在 `excludedSkills`、允许模型调用；命中后 `ctx.skills.get`，再核对来源与 `isModelInvocable`。只将 `renderSkillContent` 正文作为**插件来源**的指令消息追加到获准的消息列表，保留原消息；无法保证等价权限就不注入。不伪造 `source.kind='user'` 或 `/name`，也不假设 DSH 有 Pi 的分类 API；DSH 可用同组标签对接获准的决策服务。[registry 分层与重读 L80–98][registry]、[工具检查 L139–168][tool]、[精确可见性 L226–239][catalog]、[原生注入的消息形状 L198–216][gesture]。

**上线标准。** 白名单锁定名称、审核过的实际来源及所需能力，与当前宿主允许自动调用的目录取交集；同名被项目覆盖、意图混合、选项近似、超时、无凭据、发现不完整或权限不足，均不自动加载（取消则停止）。不外发完整会话，不因选中 skill 就授权脚本或委派；也不假定 DSH 提供某个 Pi 专有工具。不要预设服务可用或分数已校准：先标注含歧义、否定、手动专用及无匹配的真实请求，再比较自然路由和旁路分类的误加载、漏加载、`none` 比例、延迟及费用；单列**正文是否进入上下文**，不要用任务完成代替加载证据。若只是候选太多，可用本机声明的 `embeddinggemma-2` 召回、`Qwen3-VL-Reranker-2B` 排序；[`vllm.nix` L3–16、39–65](../modules/llm/vllm.nix#L3-L65) 配置的是 embeddings/rerank 网关，**不是** Pi 的 `classifier` API。

**验证边界：** 已核对两个版本的一手文档、安装包源码和本机加载结果；未启动完整 TUI/Web 会话，未发送提示给推理服务，未部署路由器或测量准确率。下一步可在新会话分别输入同一条自然语言请求，查看 Pi 是否读取目标 `SKILL.md`、DSH 是否调用 `skill` 并得到正文；用显式命令作对照。只看最终回答不能证明加载过技能。

[pi-load]: https://github.com/earendil-works/pi/blob/ef4a1cfcca62b77ad3558337ff3e1c7f6beeadfe/packages/coding-agent/docs/skills.md#understand-how-skills-load
[pi-sym]: https://github.com/earendil-works/pi/blob/ef4a1cfcca62b77ad3558337ff3e1c7f6beeadfe/packages/coding-agent/CHANGELOG.md#L5935
[dsh-load]: https://github.com/deepseek-ai/deepseek-harness/blob/4b399c39a6d1479cd84ca591b4d7c88e24d38a96/packages/skill/tool-skill/README.md#what-the-model-gets
[tdd]: https://github.com/mattpocock/skills/blob/6f7f7831a625f040a8e06a0e7954826b87ce775a/skills/engineering/tdd/SKILL.md#L1-L4
[fs]: https://github.com/deepseek-ai/deepseek-harness/blob/4b399c39a6d1479cd84ca591b4d7c88e24d38a96/packages/skill/skill-filesystem/README.md#skill-format
[fs-config]: https://github.com/deepseek-ai/deepseek-harness/blob/4b399c39a6d1479cd84ca591b4d7c88e24d38a96/packages/skill/skill-filesystem/README.md#mount-and-configure
[fs-resolve]: https://github.com/deepseek-ai/deepseek-harness/blob/4b399c39a6d1479cd84ca591b4d7c88e24d38a96/packages/skill/skill-filesystem/src/index.ts#L166-L170
[gesture]: https://github.com/deepseek-ai/deepseek-harness/blob/4b399c39a6d1479cd84ca591b4d7c88e24d38a96/packages/skill/tool-skill/src/index.ts#L176-L216
[regex]: https://github.com/deepseek-ai/deepseek-harness/blob/4b399c39a6d1479cd84ca591b4d7c88e24d38a96/packages/skill/tool-skill/src/index.ts#L431-L459
[catalog]: https://github.com/deepseek-ai/deepseek-harness/blob/4b399c39a6d1479cd84ca591b4d7c88e24d38a96/packages/skill/tool-skill/src/index.ts#L226-L249
[base]: https://github.com/deepseek-ai/deepseek-harness/blob/4b399c39a6d1479cd84ca591b4d7c88e24d38a96/packages/bundle/base/cordis.patch.yml#L318-L325
[web]: https://github.com/deepseek-ai/deepseek-harness/blob/4b399c39a6d1479cd84ca591b4d7c88e24d38a96/packages/bundle/web-app/cordis.patch.yml#L579-L592
[preset]: https://github.com/deepseek-ai/deepseek-harness/blob/4b399c39a6d1479cd84ca591b4d7c88e24d38a96/packages/bundle/web-app/presets/standard.patch.yml#L40-L46
[probe]: https://github.com/deepseek-ai/deepseek-harness/blob/4b399c39a6d1479cd84ca591b4d7c88e24d38a96/packages/skill/skill-filesystem/src/index.ts#L186-L240
[sandbox]: https://github.com/deepseek-ai/deepseek-harness/blob/4b399c39a6d1479cd84ca591b4d7c88e24d38a96/packages/fs/fs-sandbox/src/index.ts#L55
[triage]: https://github.com/mattpocock/skills/blob/6f7f7831a625f040a8e06a0e7954826b87ce775a/skills/engineering/triage/SKILL.md#L1-L5
[research]: https://github.com/mattpocock/skills/blob/6f7f7831a625f040a8e06a0e7954826b87ce775a/skills/engineering/research/SKILL.md#L1-L9
[tui]: https://github.com/ccch1mneyyy/dsh-TUI/blob/v0.20.2/cordis.patch.yml#L57-L88
[dsh-desc]: https://github.com/deepseek-ai/deepseek-harness/blob/4b399c39a6d1479cd84ca591b4d7c88e24d38a96/packages/skill/tool-skill/README.md#L45-L56
[input]: https://github.com/earendil-works/pi/blob/ef4a1cfcca62b77ad3558337ff3e1c7f6beeadfe/packages/coding-agent/docs/extensions.md#input
[models]: https://github.com/earendil-works/pi/blob/ef4a1cfcca62b77ad3558337ff3e1c7f6beeadfe/packages/coding-agent/docs/models.md#use-decision-models
[choice]: https://github.com/earendil-works/pi/blob/ef4a1cfcca62b77ad3558337ff3e1c7f6beeadfe/packages/coding-agent/docs/codemode.md#classify
[jev]: https://github.com/earendil-works/pi/blob/ef4a1cfcca62b77ad3558337ff3e1c7f6beeadfe/packages/coding-agent/examples/extensions/jev-router.ts#L67-L87
[commands]: https://github.com/earendil-works/pi/blob/ef4a1cfcca62b77ad3558337ff3e1c7f6beeadfe/packages/coding-agent/docs/extensions.md#pigetcommands
[loop]: https://github.com/deepseek-ai/deepseek-harness/blob/4b399c39a6d1479cd84ca591b4d7c88e24d38a96/packages/core/agent-loop/src/agent.ts#L286-L315
[pre]: https://github.com/deepseek-ai/deepseek-harness/blob/4b399c39a6d1479cd84ca591b4d7c88e24d38a96/packages/core/agent/src/runtime-types.ts#L339-L351
[registry]: https://github.com/deepseek-ai/deepseek-harness/blob/4b399c39a6d1479cd84ca591b4d7c88e24d38a96/packages/skill/skill/README.md#design-concept
[tool]: https://github.com/deepseek-ai/deepseek-harness/blob/4b399c39a6d1479cd84ca591b4d7c88e24d38a96/packages/skill/tool-skill/src/index.ts#L139-L168
