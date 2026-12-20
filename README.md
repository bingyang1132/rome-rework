# 罗马重做：罗马共同体 / Rome: Orbis Romanus

一个**独立的**《文明6》罗马文明重做 mod。

- 当前版本：**0.3.2 测试版**（规则和数值可能还会调整，改动见 `CHANGELOG.md`）
- 仓库：<https://github.com/bingyang1132/rome-rework>
- 许可：代码与文本 MIT；美术资源 CC BY-NC-ND 4.0（见文末「许可」）

---

## 这是什么

原版罗马四件套是原厂未动件：UA 被动、UD 只是蓄水池的数值加强版、四件套互不咬合，玩家整局不会因为选了罗马而改变任何决策。

本 mod 给罗马一套**只有罗马才需要做的分配决策**：

**新 UA「罗马共同体」（Orbis Romanus）** —— 罗马的每座城市有一个城市等级，等级由玩家用**有限名额主动授予**，继承制，**不可撤回**：

| 等级 | 名额 | 主题 | 给什么 |
|---|---|---|---|
| 自治市 Municipium | 无限（自建与占领的城市一律为此级） | 区域地基与改良 | 区域立即完成 20% 进度；每人口 +0.4 食物/生产力，3 个区域（不含市中心）后翻倍；解锁「后勤补给」后领土内单位 +1 移动力 |
| 特许市 Colonia | `ceil(城市总数 / 2)` | 建筑与商路 | +1 贸易路线容量；建筑建成返还其生产力消耗 25% 的金币，分别在本城拥有 3 个专业化区域和解锁「公会」后翻倍（25%/50%/100%）|
| 都会 Metropolis | 由**政体层级**解锁 | 区域位与相邻加成 | +1 区域位；专家额外 +1 所在区域的对应产出，10 人口后翻倍；解锁「行政部门」后，专业化区域从每个相邻区域获得额外的标准相邻加成 |
| 罗马 Urbs | 唯一，仅首都，天然拥有全部三级 | 唯一 | **独占**商路系数：每条以罗马为终点的国内商路给罗马 +3% 科技/文化，且这些商路额外吃罗马作为国际目的地的产出；随文明进程颁布五部**罗马法**（每次二选一，改写一条等级规则） |

因果链：自治市让城长起来 → 特许市把锤子换成金币、把商路容量铺出去 → 容量把商路拉向罗马 →
罗马把商路换成科技文化系数 → 都会在中途提供区域位与相邻加成，让那些城市自己也立得住。

**UD 浴场** —— 保留现有全部效果，新增「可立即建造完成」。

游戏内百科「历史时刻」分区有「罗马城市等级与罗马法」一组页面，四个城市等级与五阶罗马法的全部效果都能在那里查到。

UU 军团与领袖本次不改。

---

## 兼容性

### 无「和而不同」也能玩

本 mod 是独立 mod，只依赖**风云变幻（Gathering Storm）**与**迭起兴衰（Rise and Fall）**两个官方资料片。
`<Dependencies>` 里没有写「和而不同」，所以不装 HD 的人一样能加载。

> **实测范围（0.3.x 测试版）**：目前只在**装有「和而不同」**的环境下实测过（0.3.0 实测约 21 回合）。
> 纯风云变幻（不装 HD）可以加载，数据层也有静态检查兜底，但尚未实机测试，列为下一阶段的工作。

### 有「和而不同」会自动适配

装了「和而不同」（GUID `521b8777-0977-4859-a5ee-3e411a732e5c`）时，
`criteria="HD_Adapt"` 下的适配层会自动加载，处理：

- 把本 mod 的**全部**虚拟建筑（等级载体、自治市计数、专家 dummy 与门禁、罗马法的载体建筑、旧存档兼容用的项目旗标）注册进 HD 的 `HD_DUMMY_BUILDINGS`，
  否则 HD 的百科排除、tier 评级、辐射产出、世宗加成四套扫描会把它们当真建筑；
- HD 重写过的浴场描述（含「区域扩展」JNR 再改一次的那一态）；
- **HD 改过的市政显示名**：HD 把「防御战术」显示成「后勤补给 / Supply」，
  走的是换 `Civics.Name` 指针而不是覆盖原 tag，所以文案里的嵌套引用要在 HD 态另行改写。

**除了 `HD_Adapt` 下的文件，本 mod 不引用任何「和而不同」定义的符号。**这一条由 `Tools/verify.py` 的 `check_vanilla_deps` 强制：非 HD 文件引用的每个引擎命名空间名字，必须出现在游戏安装目录的原版数据文件里，或由本 mod 自己定义。（0.2.15 之前有 11 个 HD 符号漏网，没装 HD 时都会与特许市的部分效果会静默失效，已修。）

---

## 安装

### 方式一：下载发布包（推荐）

1. 在 [Releases](https://github.com/bingyang1132/rome-rework/releases) 下载最新的 `RomeRework-*.zip`；
2. 解压，把其中的 `rome-rework` 目录放到

   ```
   C:\Users\<你的用户名>\Documents\My Games\Sid Meier's Civilization VI\Mods\
   ```

   （macOS：`~/Library/Application Support/Sid Meier's Civilization VI/Mods/`）
3. 启动游戏 → 附加内容 → 在 mod 列表里勾选「罗马重做：罗马共同体」；
4. **开新档**：本 mod `AffectsSavedGames=1`，不能中途加进已有存档。

发布包只含游戏需要的文件，约 1.3 MB。`git clone` 整个仓库也能直接用，只是会多带开发文档与工具脚本。

### 方式二：创意工坊

发布后可在 Steam 创意工坊订阅（作者 ID：机动战士高俅）。

---

## 从源码打包

```
python Tools/package.py              # dist/RomeRework-<版本>.zip，版本取 CHANGELOG 最后一个版本标题
python Tools/package.py --with-docs  # 额外带上四份长文档
```

**装包内容完全由 `RomeRework.modinfo` 的 `<Files>` 清单决定**，不在脚本里另列一份——
另列一份就一定会漂，而漏列的文件在你机器上有、在别人机器上没有，
Civ6 的数据库加载又不会大声失败，只会静默丢行。

出包前自动校验三件事，任何一条不过就不出包：

1. 清单里每个文件都存在，且**大小写与磁盘完全一致**（你的 NTFS 不区分大小写，别人的文件系统未必）；
2. 每个 Action 引用的文件都在 `<Files>` 清单里；
3. `Tools/verify.py` 通过。

包内自带 `rome-rework/` 顶层目录，测试者解压到自己的 `Mods/` 下即可。

`Tools/verify.py` 会读本机的游戏安装目录、创意工坊目录与游戏构建出的数据库快照，默认自动探测
（Windows 下从注册表找 Steam）。探测不到时对应检查降级为告警；也可以用环境变量
`RRW_CIV6_GAME` / `RRW_CIV6_WORKSHOP` / `RRW_CIV6_CACHE` 指定。

---

## 目录结构

```
rome-rework/
├── RomeRework.modinfo          全部加载动作与 LoadOrder
├── Configs/PlayerItems.sql     开局选人界面的 UA 名称与描述（只 update，不 insert 新文明）
├── Database/                   自定义表、修饰符注册、等级体系、都会系数、浴场、罗马法、通知、百科、HD 适配
├── Gameplay/                   Gameplay context 的 Lua
├── UI/                         城市按钮、启动栏图标、总览面板、罗马法弹窗、百科页面
├── Texts/                      全部文本（中英双写）
├── Icons/ + Textures/          图标图集与启动栏贴图
├── Tools/                      verify.py（静态检查）与 package.py（出发布包）——不随 mod 加载
└── Art/                        美术生成管线 —— **本地保管，不进仓库，也不进发布包**
```

游戏只读 `Textures/` 下的 `.dds` 成品。**美术生成管线不公开**（Blender 渲染、切图与打包脚本及中间文件），由作者本地保管，不在仓库里；
其它人改代码不需要用到它们。贴图本身按 CC BY-NC-ND 4.0 随发布包提供，见文末「许可」。

---

## 开发文档

- `rome-rework-spec.md` —— 设计规格，已定稿。（**注意：§12 不再是文本来源，`Texts/Texts.sql` 才是**，见文末「一条纪律」。）
- `rome-rework-localization-plan.md` —— 本地化实施方案，工程上的施工图。
- `CHANGELOG.md` —— 改动日志。

## 致谢

- **和而不同（HD）**：本 mod 的 HD 适配层，以及虚拟建筑、「对应产出」等若干数据写法参照了 HD 的约定。
- **马而不同（Horse）**：都会 / 罗马「国内商路获得国际目的地产出」的生成式 SQL 由其移植而来（`Database/UA_Metropolis.sql` 注明了出处与改动）。
- **Maya Rework**：等级名额通知的数据定义参照了其长历法通知的写法（`Database/Notifications.sql`）。

## 许可

- **代码与文本**（SQL、XML、Lua、Python、文档）：MIT，见 `LICENSE`。
- **美术资源**（`Textures/` 下的全部贴图，以及其它图片）：[CC BY-NC-ND 4.0](https://creativecommons.org/licenses/by-nc-nd/4.0/)，见 `LICENSE-ART`。
  可以署名、非商业地原样转载；不得商用，不得分发修改版。
  fork 本 mod 时代码可以随意改，贴图请原样保留，或换成你自己的美术。

## 文档体系

| 文件 | 给谁看 | 内容 |
|---|---|---|
| `AGENT_PLAYBOOK.md` | **实现者（含 subagent）的第一份材料** | Civ6 modding 的踩坑总结：独立 Lua state、UI/gameplay API 分野、图标图集、离线验证手段、本项目的架构约定与已查实的数据层事实 |
| `rome-rework-spec.md` | 所有人 | 设计规格，**已定稿，不要重新设计** |
| `rome-rework-localization-plan.md` | 实现者 | 工程方案：规格书假设代码写在 HD 内部，本项目是独立 mod + HD 适配，两者之间每一处落差怎么填 |
| `CHANGELOG.md` | 所有人 | 每一轮改了什么、为什么 |
| `Tools/verify.py` | 实现者 | 一条命令跑完全部静态检查。见 playbook §2.0 |

**新接手这个项目，从 `AGENT_PLAYBOOK.md` 开始读；每次改完跑一遍 `python Tools/verify.py`。**

---
