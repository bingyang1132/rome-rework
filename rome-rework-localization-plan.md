# 罗马重做 —— 本地化实施方案

> 本文把 `rome-rework-spec.md`（设计规格，已定稿）翻译成**这套仓库里**可执行的工程方案。
>
> **规格书的设计不改。** 本文只回答一个问题：规格书假设「代码写在和而不同（HD）仓库内部」，而本项目要做成**独立 mod + 同时适配 HD**（对标 `xhh-civ-bavaria`），这两者之间的每一处落差怎么填。
>
> 本文出现的所有数值都来自规格书，没有新设计。规格书中被实地代码证伪的两处已在 §12 单列，需设计方确认。
>
> 读者：执行本方案的实现者（含 subagent）。

---

## 0. 结论先行

| 项 | 结论 |
|---|---|
| 形态 | 独立 mod，目录 `Mods/rome-rework/`，对标 Bavaria：没有 HD 也能玩，有 HD 时通过 `criteria="HD_Adapt"` 加载适配层 |
| 规格书 §8.2「需要改动的现有文件」 | **整表作废**。HD 是外部依赖，一个字节都不改 |
| HD 的 `Utils.*` / `HD_DUMMY_BUILDINGS` / `BinaryCompress` | **全部自研等价物**。调研结论：这些机制底下**全是原版 API**，HD 只是包了一层，可整体重写 |
| 城市等级的载体 | 虚拟建筑（承载修饰符）+ 城市 property（承载 UI 状态） |
| Urbs 同级建筑特效 | 由 `MutuallyExclusiveBuildings`（原版表）+ 自建 tier 表数据驱动生成，原版与 HD 下都成立 |
| 美术 | 按 `normalCiv1` 路线走**散装 DDS**，不碰 `.blp` / `.dep` / ModBuddy（能省掉仓库里上百 MB 二进制） |
| 分期 | 规格书 §10 基础上加一个 Phase 0 骨架，见 §11 |

---

## 1. 目标形态与参照物

### 1.1 四个参照物各管一段

| 参照 | 位置 | 借鉴内容 |
|---|---|---|
| `xhh-civ-bavaria` | `Mods/xhh-civ-bavaria/` | **整体骨架**：`ActionCriteria` + LoadOrder 的声明式双模态、Texts 中英双写、城市面板按钮与自定义面板（零 HD 依赖版本）、`ExposedMembers` + `EXECUTE_SCRIPT` 跨 context 桥 |
| `mayaRework` | `Mods/mayaRework/` | **启动栏图标 + 总览面板 + 通知**（规格书 §4.4 指定的照抄源） |
| `Horse` | `Mods/Horse/` | 上一版罗马重做的现成实现：水渠立即完成、「国内商路额外吃国际目的地产出」的整段生成式 SQL |
| `normalCiv1` | `Mods/normalCiv1/` | **最省事的图标打包路线**：散装 `.dds`，无 `.blp`、无 `.dep`、无 `UpdateArt` |

### 1.2 实测环境事实（读自 `Logs/Modding.log` 与各 modinfo）

- HD 主模组当前是 **v2.2**（不是 HD README 写的 1.3.9），GUID `521b8777-0977-4859-a5ee-3e411a732e5c`。
- 同时启用 `District Expansion`（`66add898-b3bb-4bd9-98a2-805d37f0da2e`）与 `HD_CorporationsDiversity`（`c086b5a6-90d2-4dea-a32f-c642639b9469`）。
- **HD 几乎没有动过罗马**：全仓库对 `CIVILIZATION_ROME` 的引用只有 `DL_StartBias.sql` 两处出生偏好；`TRAIT_CIVILIZATION_DISTRICT_BATH` 零引用；`ALL_ROADS_TO_ROME` 只有文本重写。**这块地是空的。**
- 但 `Horse`（GUID `521b8777-0977-4859-a5ee-3e411a237e5c`，与 HD 只差两位）**已经重做过罗马 UA/UD**。它是**过时的上一版**，本 mod 取代它；只作实现参考，实机不同时启用（§9.1）。
- 本机有完整日志目录可用于验收：`%LOCALAPPDATA%\Firaxis Games\Sid Meier's Civilization VI\Logs\`。

### 1.3 命名约定

| 类别 | 前缀 | 例 |
|---|---|---|
| SQL 内部 id（Modifier / Requirement / Building / Project） | `RRW_` | `RRW_COLONIA_EXTRA_DISTRICT` |
| 玩家 / 城市 / 地块 property | `RRW_` | `RRW_CITY_RANK`、`RRW_PLOT_BC_METRO_SCIENCE_3` |
| GameEvents（UI→Gameplay 桥） | `RRW_` | `GameEvents.RRW_PromoteCity` |
| LuaEvents（UI 内部） | `RRW_` | `LuaEvents.RRW_TogglePanel` |
| 临时表 | `_Tmp_Rome` 后缀 | `RRW_Stage_Tmp_Rome` |
| 文本 tag | **严格照抄规格书 §12**，不加前缀 | `LOC_ROME_TIER_COLONIA_NAME` |

> 用 `RRW_` 而不是 `HD_ROME_`：Horse 已经占了 `HD_ROME_*`，撞名会让两个 mod 互相 `insert or replace` 覆盖。
> 临时表加 `_Tmp_Rome` 后缀是 Bavaria 的既有纪律（它用 `HD_Resource_Classification_Tmp_Bavaria`），避免与 HD 或别的适配 mod 的暂存表撞名。

---

## 2. 落差映射表（本文核心）

规格书每一处「照抄 `<MOD>` 里的 X」，在独立 mod 下的处置。**调研的总结论：需要「照抄」的每一样东西，底层都是原版 API，HD 只提供了封装与驱动表；因此一律自研，不跨 mod 调用。**

| # | 规格书处 | 依赖的 HD 内部件 | 独立 mod 怎么办 | 有 HD 时 |
|---|---|---|---|---|
| 1 | §6.2 都会系数 | `Utils.BinaryCompress` + `GlobalParameters.HD_BINARY_COMPRESS_MAX_EXP` + `HD_Binary_Compress*` 三张驱动表 + `HD_Last.sql` 的 requirement 生成器 | **自研**。底层 `plot:SetProperty` 与 `REQUIREMENT_PLOT_PROPERTY_MATCHES`（`PropertyName` / `PropertyMinimum`）都是原版；我们只需自己的 `GlobalParameters` 行 + 手写 7 条位修饰符与 7 个 requirement set | 同左。**绝不要往 `HD_Binary_Compress_Keys` 插行**（那会让 HD 在 LoadOrder 30000 给我们生成 requirement，耦合且脆） |
| 2 | §7.1 / §2.1 进度百分比 | `Utils.CityAddProgressPercentage`（内部依赖 HD 的 `GetCityCurrentBuildQueueCost/Progress`） | 自研：`math.floor(cost * pct / 100)` 再 `math.min(amount, cost - process)`。原版取值 API 按 kind 分支：`BuildQueue:GetBuildingCost/GetDistrictCost/GetUnitCost/GetProjectCost` 与对应的 `Get*Progress`，再 `AddProgress(amount)`。**已实现在 `Gameplay/RRW_GP_Utils.lua`** | 同左 |
| 3 | §7.1 水渠立即完成 | — | `city:GetBuildQueue():FinishProgress()` **是纯原版**，HD 从没包装过。直接抄 Horse | 同左 |
| 4 | §5.3 虚拟建筑 | `HD_DUMMY_BUILDINGS` 注册表 | 机制全原版：`InternalOnly = 1` 的建筑 + `BuildQueue:CreateBuilding(idx)` 授予 / `GetBuildings():RemoveBuilding(idx)` 撤销 | **必须**在 `HD_Adapt_Early.sql` 里把我们的虚拟建筑注册进 `HD_DUMMY_BUILDINGS`，否则 HD 的百科排除、`HD_BuildingTiers`、辐射产出、世宗加成四套扫描会把它们当真建筑处理 |
| 5 | §5.2 辐射产出继承 | `HD_BuildingRegionalYields` / `HD_BuildingRegionalRange` | 原版没有辐射产出这个概念，此条自然不存在 | 只在 `HD_Adapt.sql` 补这一段 |
| 6 | §5.1 「同级建筑」 | `HD_BuildingTiers` 及其 `CITY_HAS_<district>_TIER_<n>_BUILDING_REQUIREMENTS` 现成 requirement set | 原版**没有 tier 概念**。自建 `RRW_BuildingTiers`，用 HD 同款纯原版递归推导（见 §6.2） | 可读 HD 的 tier 表交叉校验（HD 给圣地重排过 tier、剔除过 dummy，与我们独立推导会有出入） |
| 7 | §5.4 百年祭复用中国代码 | `ChinaSelectExtraCommemoration` + HD 的着力点弹窗 | 着力点数据是**原版 R&F 表**（`CommemorationTypes` / `CommemorationModifiers`），`player:AttachModifierByID` 可直接用；**选择弹窗自己做** | 同左 |
| 8 | §5.4 凯旋仪式 | 兵马俑 `TERRACOTTA_ARMY_LEVEL_UP_UNITS` | 原版修饰符，照抄 | 同左 |
| 9 | §4.4(3) 通知 | `HD_NotificationDefinations.sql` + `ATLAS_HD_Notifications` 新槽位 | `Types` / `Notifications` 是原版表；图标**自带图集**（40 与 100 两档） | 同左。不要占 HD 图集槽位 |
| 10 | §4.4(1)(2) UI | `UI/Custom/CityButton_*`、`<MAYA>` 启动栏 | 可整体照搬。**唯一的 HD 依赖是 `Utils.GetCityProperty` 这类 4 行包装**，内联即可 | 同左 |
| 11 | §8.1 自定义表 | 写进 HD 的 `HD_TableDefinations.sql` | 自己的 `Database/RRW_TableDefinations.sql`，`create table if not exists` | 同左 |
| 12 | §8.2 `Changelog/<分支名>.txt` | HD 的 changelog 体系（`build.jar` 渲染、`[]` 链接语法） | 本 mod 自己的 `CHANGELOG.md`（对标 `Horse/CHANGELOG.md`）。只有将来要并进 HD 官方更新日志时才需要那套语法 | — |
| 13 | §9.7 用 `<PEDIA>` 跑 Main audit | HDCivilopedia 生成器仓库 | **不适用**（不改 HD 就不会改 HD 百科产物）。改为自带 `Database/Civilopedia.xml` | 同左 |
| 14 | §8.4 版本号无法推断 | HD `Changelog/` | **问题消失**：本 mod 从 `version="1"` 起（本地惯例是 modinfo 里一个整数） | — |
| 15 | §5.2 排除发电建筑 | 抄 `HD_Regional_Yields.sql` 的 WHERE | `Buildings_XP2.ResourceTypeConvertedToPower is not null` 是原版列 | 同左 |
| 16 | 判定「玩家是罗马」 | HD 的 `CivilizationHasTrait` | 自研等价函数；**注意 HD 有「占领城市窃取能力」机制，它的版本会先查 `player:GetProperty(trait .. "_CAPTURED")`**，我们的版本在 HD 下也应照做 | 同左 |
| 17 | §8.2 `GameEvents.CityConquered` | 待核实是否原版 | **改用原版 `Events.CityAddedToMap`**（Horse/HD 的西班牙、苏美尔、秦都这么写），只在 HD_Adapt 文件里可选地额外挂 `GameEvents.CityConquered` | — |

**贯穿纪律：本 mod 不引用任何 HD 定义的符号，除非该引用位于 `criteria="HD_Adapt"` 的文件里。** 违反会在没装 HD 的环境里静默丢行——Civ6 的数据库加载**不会大声失败**。

---

## 3. 目录结构

```
Mods/rome-rework/
├── RomeRework.modinfo
├── README.md / CHANGELOG.md / LICENSE(MIT, (c) 2026 机动战士高俅) / 接口文档.md
├── rome-rework-spec.md                 ← 设计规格（已有，只读）
├── rome-rework-localization-plan.md    ← 本文
├── Art/
│   ├── icon_raw.png                    ← 已有原图 1254×1254 RGB 无 alpha
│   └── build_icons.py                  ← 抠图 / 缩放 / 转 DDS（§8）
├── Textures/
│   ├── RRW_Icons_32.dds  _40.dds  _50.dds  _100.dds  _256.dds
│   └── RRW_LaunchBar.dds
├── Icons/
│   └── Icons.xml                       ← IconTextureAtlases 必须排在 IconDefinitions 之前
├── Configs/
│   └── PlayerItems.sql                 ← 只做 update，不 insert 新文明（§7.4）
├── Database/
│   ├── RRW_TableDefinations.sql        ← LoadOrder 12001
│   ├── Requirements.sql                ← 含 Types / DynamicModifiers 注册（§4.5）
│   ├── UA_Ranks.sql
│   ├── UA_Metropolis.sql
│   ├── UD_Bath.sql
│   ├── Projects.sql                    ← Phase 2
│   ├── Urbs_Dummies.sql                ← Phase 2，生成式
│   ├── Notifications.sql
│   ├── Civilopedia.xml
│   ├── HD_Adapt_Early.sql              ← criteria HD_Adapt, LoadOrder 12500
│   ├── HD_Adapt.sql                    ← criteria HD_Adapt, LoadOrder 20010
│   └── Last.sql                        ← LoadOrder 200000
├── Gameplay/
│   ├── RRW_GP_Utils.lua                ← 必须最先加载
│   ├── RRW_Ranks.lua
│   ├── RRW_Metropolis.lua
│   ├── RRW_Urbs.lua                    ← Phase 2
│   ├── RRW_Projects.lua                ← Phase 2
│   └── RRW_Ranks_HD.lua                ← criteria HD_Adapt
├── UI/
│   ├── Additions/RRW_UI_Utils.lua      ← ImportFiles，供 include
│   ├── Custom/CityButton_RomeRank.lua/.xml
│   ├── Custom/RomeRank_Panel.lua/.xml
│   ├── Custom/RomeRank_LaunchButton.lua/.xml
│   └── Custom/RRW_CommemorationPicker.lua/.xml    ← Phase 2
└── Texts/
    ├── Texts.sql                       ← 规格书 §12 全文，en + zh 双写
    └── Text_HD.sql                     ← criteria HD_Adapt
```

**不需要的东西**（与 Bavaria 的区别，因为这是「重做」而非「新文明」）：`Configs/Colors.sql`、`Configs/GameModes.xml`、`Artdefs/`、`Platforms/**/*.blp`、`*.dep`、`<UpdateArt>`、`<UpdateColors>`。

---

## 4. modinfo 与加载顺序

### 4.1 头部

```xml
<Mod id="461776bf-30be-4cdc-a5b1-74902b79c058" version="1">
```

新生成的 GUID，已比对 `Modding.log`，与本机任何已装 mod 不冲突。文件需带 UTF-8 BOM（modinfo 是唯一允许 BOM 的文件，`.sql` 绝对不能带，见 §7.6）。

已定的身份信息：

| 字段 | 值 |
|---|---|
| `<Name>` | `罗马重做：永恒之城` / `Rome: The Eternal City` |
| `<Authors>` | `机动战士高俅` |
| `<Description>` | 中英双语简介，末尾附 `https://github.com/bingyang1132/rome-rework`（发布后开源） |
| `<Teaser>` | 一句话简介，中英双语 |

`<Dependencies>` 只写 R&F 与 GS。**不要把 HD 写进 Dependencies**——那会让没装 HD 的人加载不了。罗马是本体文明，不需要 DLC 依赖。

`<Properties>` 照 Bavaria：`Name`/`Description`/`Teaser` 用 `LOC_` tag + 内联 `<LocalizedText>`（en_US + zh_Hans_CN）、`AffectsSavedGames=1`、`SupportsMultiplayer=0`、`SupportsHotSeat=0`、`CompatibleVersions=1.2,2.0`。modinfo 里的分节注释沿用中文（`<!-- 加载标准 -->` 等）。

### 4.2 ActionCriteria

```xml
<Criteria id="Expansion2"><RuleSetInUse>RULESET_EXPANSION_2</RuleSetInUse></Criteria>
<Criteria id="HD_Adapt"><ModInUse>521b8777-0977-4859-a5ee-3e411a732e5c</ModInUse></Criteria>
```

只要这两条。**不要留没人用的 criteria**（Bavaria 的 `Ludwig_Adapt` 就是个死条目）。是否需要 `JNR_Adapt` 取决于 §12 第 2 条的确认结果。

### 4.3 LoadOrder 表

HD 自己的关键锚点（实测自 `DL.modinfo`）：

| HD 动作 | LoadOrder |
|---|---|
| `HD_TableDefinations.sql` | 11000 |
| `DL_BuildingDefinations.sql`（定义并填 `HD_DUMMY_BUILDINGS`）、`HD_Binary_Compress.sql`、`HD_NotificationDefinations.sql` | 12000 |
| `HD_BuildingTiers.sql` | 16001 |
| 主 Gameplay 脚本（`Utils` 就绪） | 16017 |
| `RegionalYields.lua` | 16018 |
| `HD_Regional_Yields.sql` | 25000 |
| `HD_Last.sql`（生成全部二进制 requirement） | 30000 |

本 mod：

| 动作 | criteria | LoadOrder | 理由 |
|---|---|---|---|
| `ImportFiles`（DDS、UI 共享库） | Expansion2 | 1 | 资源最早进 VFS |
| `RRW_TableDefinations.sql` | Expansion2 | 12001 | 建表早于一切引用 |
| `HD_Adapt_Early.sql` | HD_Adapt | 12500 | 在 HD 12000 之后、HD 的 tier(16001)/辐射(25000)/`HD_Last`(30000) 扫描之前，把我们的虚拟建筑塞进 `HD_DUMMY_BUILDINGS` |
| 主体 SQL | Expansion2 | 20000 | 晚于 HD 主体与 Horse 的 20000 |
| `HD_Adapt.sql` | HD_Adapt | 20010 | 覆盖本 mod 自己刚写的通用值 |
| `Urbs_Dummies.sql` | Expansion2 | 20020 | 生成式 SQL 必须在所有 mod 往 `MutuallyExclusiveBuildings` / `BuildingPrereqs` 插完行之后 |
| `Last.sql` | Expansion2 | 200000 | 全局最后，做枚举与兜底清理 |
| Texts | Expansion2 / HD_Adapt | 20000 / 20010 | 后写覆盖先写 |
| Gameplay 脚本 | Expansion2 / HD_Adapt | 20000 | 晚于 HD 的 16017，`ExposedMembers.DLHD.Utils` 已就绪（若需要探测） |

> **`HD_Adapt_Early.sql` 的 12500 是硬约束。** Bavaria 用的是 12001，理由相同：注册进 `HD_DUMMY_BUILDINGS` 的动作必须早于 HD 后续四套扫描。我们取 12500 只是为了和自己的 12001 建表分开。
>
> **`Urbs_Dummies.sql` 的 20020 也是硬约束。** 它 `select ... from MutuallyExclusiveBuildings`，跑早了只看得见原版那几组（HD 的 `DL_BuildingDefinations.sql` 有 9 处往这张表插行）。

### 4.4 UI 注册

- `UI/Custom/*.xml` → `<AddUserInterfaces>` + `<Context>InGame</Context>` + `<Files>`；**同名 `.lua` 不进 `AddUserInterfaces`，但必须进 `<Files>`**（引擎按名自动配对）。
- `UI/Additions/RRW_UI_Utils.lua`（被 `include()`）→ `<ImportFiles>` + `<Files>`。
- `.dds` → `<ImportFiles>` + `<Files>`（HD 与 Australia 的做法；`normalCiv1` 只放 `<Files>` 也能跑，但两处都写最稳）。
- `<UpdateIcons>` 要在 `FrontEndActions` 与 `InGameActions` **各写一次**。

Bavaria 的注册方式是最小正确形式；mayaRework 把 UI 文件同时塞进 `ImportFiles` 和 `AddUserInterfaces` 是冗余的，不要学。

### 4.5 非原版 Modifier 必须先注册

用任何不在原版表里的 `MODIFIER_*` 之前，`Requirements.sql` 要先补：

```sql
insert or ignore into Types (Type, Kind) values
	('MODIFIER_SINGLE_CITY_ADJUST_PROPERTY', 'KIND_MODIFIER');
insert or ignore into DynamicModifiers (ModifierType, CollectionType, EffectType) values
	('MODIFIER_SINGLE_CITY_ADJUST_PROPERTY', 'COLLECTION_OWNER', 'EFFECT_ADJUST_CITY_PROPERTY');
```

漏掉这一步的症状是外键校验失败 + 整段修饰符被静默丢弃。

---

## 5. Phase 1：等级体系

### 5.1 状态载体：虚拟建筑为主，property 为辅

| 等级 | 虚拟建筑 | 授予时机 |
|---|---|---|
| Municipium | `BUILDING_RRW_RANK_MUNICIPIUM` | 城市进入罗马手中（自建/占领一律） |
| Colonia | `BUILDING_RRW_RANK_COLONIA` | 手动晋升，消耗特许市名额 |
| Metropolis | `BUILDING_RRW_RANK_METROPOLIS` | 手动晋升，消耗都会名额 |
| Urbs | `BUILDING_RRW_RANK_URBS` | 首都自动，天然带前三栋 |

全部 `InternalOnly = 1`；授予 `city:GetBuildQueue():CreateBuilding(index)`，撤销 `city:GetBuildings():RemoveBuilding(index)`。**继承制 = 不撤销低级建筑**，天然成立。

选虚拟建筑而不是「property + requirement 判定」的理由：

1. 修饰符挂 `BuildingModifiers` 时作用域天然是单城，不必为每座城拼 requirement set；
2. 存档天然持久，不需要额外的 save/load 同步；
3. 这是 HD 的成熟套路（`HD_DUMMY_BUILDINGS` 211 行），出问题有大量先例可比对；
4. 虚拟建筑不带 `CitizenSlots` / 巨作槽位 / 总督头衔——规格书 §5.3 指出的「发一堆头衔」问题自动不存在。

同时冗余写一份城市 property `RRW_CITY_RANK`（1..4），只供 UI 快速读取与排序；**权威来源始终是建筑**，不一致时以建筑为准并修正 property。

**易错点：城市易主必须剥夺。** 虚拟建筑会随城走。挂原版 `Events.CityAddedToMap(playerId, cityId, x, y)`：新 owner 不是罗马 → 移除全部四栋 + 清 property；新 owner 是罗马 → 只授予 Municipium。

**HD 下的额外一步**：`HD_Adapt_Early.sql` 里
```sql
insert or replace into HD_DUMMY_BUILDINGS (BuildingType) values
	('BUILDING_RRW_RANK_MUNICIPIUM'), ('BUILDING_RRW_RANK_COLONIA'),
	('BUILDING_RRW_RANK_METROPOLIS'), ('BUILDING_RRW_RANK_URBS');
```
漏了这一步，HD 会把它们写进百科、给它们评 tier、给它们算辐射产出、给世宗加成。

### 5.2 名额

- **特许市**：`ceil(城市总数 / 2)`；已用 = 拥有 Colonia 建筑的城市数（都会与罗马也计入，规格书 §3.2）。
- **都会**：由政体层级决定（规格书 §3.1 表）。判定路径（HD `CivilizationTraits.lua:1599` 同款，纯原版）：

```lua
local governmentInfo = GameInfo.Governments[governmentId]
local tier = GameInfo.GovernmentTiers[governmentInfo.Tier].Sorting   -- 1..4
```
钩 `Events.GovernmentChanged(playerId, governmentId)`。**绝不能绑具体市政**——规格书 §3.1 点名的坑，验收第 3 条专门查这个。

实库已核（§10.3）：`Governments.Tier` 是文本 `'Tier1'..'Tier4'`，酋邦为 `NULL`；`GovernmentTiers(TierType, Sorting)` 给出 1..4。十三个政体的层级与规格书 §3.1 的表**逐行一致**，可直接用。

- **名额一律实时派生，不存已用数。** 只存 `RRW_LAST_COLONIA_QUOTA` / `RRW_LAST_METRO_QUOTA` 两个玩家 property，用于「本回合名额变多 → 发通知」的沿变检测。玛雅存 `_Points` / `_PointsUsed` 两个数，那套会漂移；派生不会。

### 5.3 自治市三条

| 效果 | 实现 | 备注 |
|---|---|---|
| 区域建造自动完成 33% | Lua。钩 `Events.CityProductionChanged` → 判当前在造的是区域（`GameInfo.Districts[current]`，含市中心与非专业化区域）→ 自研 `RRW.CityAddProgressPercentage(playerId, cityId, 33)` | 结构与 Horse 的 `RomeAqueductProductionChanged` 同型。算法：`amount = floor(cost * 33 / 100)`，再 `min(amount, cost - progress)`，**不产生溢出锤** |
| 每人口 +0.3 食物/生产力，3 区域后翻倍 | `MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_PER_POPULATION`，Amount 直接写 `0.3`；翻倍 = **再挂一份 0.3**，门控见下方 | **小数不会被截断**：实库里带小数的 `Amount` 约 230 行，同一个 ModifierType 的原版用例 `LIBRARY_POP_SCIENCE_MODIFIER`（图书馆每人口 +0.3 科技）就是 0.3，`Value` 还是 TEXT 列。退化方案要用的 `MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_CHANGE` 已在 `Requirements.sql` 备好注册 |
| 领土内单位 +1 移动力 | 单城作用域修饰符覆盖不到「在该城领土内的单位」。用动态能力：`ABILITY_RRW_MUNICIPIUM_MOVEMENT`（`Inactive=1`）+ Lua 在回合开始按单位所在地块的归属城市增删能力 | 写法照 `Mod接口整理.md` 样例 2 |

> **「3 个区域」的门控只能用 Lua + 辅助虚拟建筑，不能用 requirement。** spec §2.1 的括注要求「包括市中心和非专业化区域」，而实库 325 个 `KIND_REQUIREMENT` 里没有任何一个能数全部区域：`REQUIREMENT_CITY_HAS_X_SPECIALTY_DISTRICTS` 只数 `RequiresPopulation = 1` 的九种，`REQUIREMENT_CITY_PROPERTY_MATCHES` 根本不存在（只有 PLOT 版）。
>
> 用专业化口径会比设计意图严得多（市中心开局就该算 1 个，水渠/浴场也该算），所以落地为：Lua 数 `city:GetDistricts():GetNumDistricts()` 里 `IsComplete()` 的那些，够 3 个就授予 `BUILDING_RRW_MUNI_DISTRICTS_3`、不够就摘掉，两条 `_BONUS` 修饰符挂在这栋建筑上。每回合全量重算 + 区域增减事件即时重算，幂等，不做增量。
>
> 这栋建筑**也要注册进 `HD_DUMMY_BUILDINGS`**，并且在城市易主时跟着等级建筑一起摘。

> 规格书 §7.3 的性能红线：**自治市三条里不能出现任何逐城挂载的百分比产出修饰符。** 上表三条都满足。

### 5.4 特许市两条

| 效果 | 实现 |
|---|---|
| +1 区域位 | `MODIFIER_SINGLE_CITY_EXTRA_DISTRICT`，`Amount = 1`（HD `HD_Governors.sql:403` 马格努斯右一在用；玩家级版本 `MODIFIER_PLAYER_CITIES_EXTRA_DISTRICT` 见 `normalCiv2/Database/LA.sql`）。挂 Colonia 虚拟建筑，**永久保留，不随晋升回收** |
| +1 贸易路线容量 | `MODIFIER_PLAYER_ADJUST_TRADE_ROUTE_CAPACITY`（HD 里 23 处在用）挂建筑 |

### 5.5 都会三条

| 效果 | 实现 |
|---|---|
| 每条抵达的国内商路 +3% 科技/文化 | Lua 统计 + 自研二进制折叠，见下 |
| 国内商路额外获得本城作为国际目的地的产出 | **移植 Horse `DL_Civilizations.sql:29-60`** 那段生成式 SQL：对 `District_TradeRouteYields` 中 `YieldChangeAsInternationalDestination != 0` 的每行生成一条 `MODIFIER_SINGLE_CITY_ADJUST_TRADE_ROUTE_YIELD_TO_OTHERS`（`Domestic = 1`）。Horse 挂在 `DistrictModifiers` + 玩家是罗马的 requirement；我们改挂 **Metropolis 虚拟建筑**，作用域自然收窄到该城 |
| 本城伟人点 +50% | **`MODIFIER_CITY_INCREASE_GREAT_PERSON_POINT_BONUS`**，Amount = 50（单位是百分点）。**不要用 `MODIFIER_SINGLE_CITY_ADJUST_GREAT_PERSON_POINT`** —— 实库已核，那个是 `EFFECT_ADJUST_GREAT_PERSON_POINTS`、参数 `(Amount, GreatPersonClassType)`，给某一类伟人加**定额点数**，表达不了百分比。现成用例 `GARDEN_ADJUST_GREAT_PERSON_POINT_BONUS` = 20、`EDUCATOR_...` = 100 |

百分比产出的修饰符类型已核实：`MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_MODIFIER`，`DynamicModifiers = (COLLECTION_OWNER, EFFECT_ADJUST_CITY_YIELD_MODIFIER)`，**参数名是 `Amount` 不是 `Percent`**（`BROADWAY_ADDCULTUREYIELD` 的 Amount=30 即 +30%）。HD 的 `HD_GOVERNOR_EDUCATOR_RIGHT_3_CITY_YIELDS_<exp>` 是「同类型 + plot-property 位 requirement」的逐字段同构先例，可直接比对。

**自研二进制折叠**（规格书 §6.2 的流程不变，只换实现主体）：

```lua
-- RRW_GP_Utils.lua
local RRW_BC_MAX_EXP = GlobalParameters.RRW_BINARY_COMPRESS_MAX_EXP or 6   -- 自己的 GlobalParameters 行
function RRW.BinaryCompress(amount, plot, key)
    local total_key = 'TOTAL_' .. key
    if (plot:GetProperty(total_key) or 0) == amount then return end   -- 早退，数值未变零成本
    plot:SetProperty(total_key, amount)
    local num = math.min(amount, 2 ^ (RRW_BC_MAX_EXP + 1) - 1)
    for i = RRW_BC_MAX_EXP, 0, -1 do
        plot:SetProperty(key .. '_' .. i, 0)
        local d = 2 ^ i
        if num >= d then num = num % d; plot:SetProperty(key .. '_' .. i, 1) end
    end
end
```

SQL 侧，科技与文化各 7 条（`Amount` = 1/2/4/8/16/32/64，覆盖 0–127%；0.3.0 起各 8 条，加 128，覆盖 0–255%），每条用 `OwnerRequirementSetId` 指向一个 `REQUIREMENTSET_TEST_ANY`，其中挂一条

```sql
Requirements: RequirementType = 'REQUIREMENT_PLOT_PROPERTY_MATCHES'
RequirementArguments: PropertyName = 'RRW_PLOT_BC_METRO_SCIENCE_<i>', PropertyMinimum = 1
```

这一整套（`REQUIREMENT_PLOT_PROPERTY_MATCHES` + 两个参数）**都是原版**，HD 只是用生成式 SQL 批量造它们。都会最多 4 座、只有 2 个 key、7 位，共 14 条修饰符 + 14 个 requirement set，**手写即可，不必上生成器**。

计数口径三条写死：只数国内、只数以本城为终点、每对城市限 1 条。

刷新时机：商路建立/到期、城市等级变化、城市增减。用 `RegionalYields.lua` 末尾那套 **pending-refresh 去抖**（各事件只置 `pendingRefresh[playerId] = 1`，回合开始/结束时统一重算一次），而不是每个事件立刻重算。那些 `Events.*` 全是原版。

---

## 6. Phase 2

### 6.1 Urbs 同级建筑特效  —— **已于 0.2.9 整体移除**

> 曾实现于 0.2.0（`Urbs_Dummies.sql` @ 20020、`HD_Adapt_Urbs.sql` @ 20021、
> `HD_Adapt_Urbs_Late.sql` @ 25010、`RRW_Urbs.lua`、两个别名文件，共约 830 行）。
> 设计方 0.2.9 裁定移除，原因见 spec §5：它在体感上是纯数值，打破互斥这件事玩家看不见。
>
> **代码已删，历史在分支 `archive/urbs-building-inheritance`。**
> 本节保留下来只为记住实施期间查实的几条硬事实——它们与 Urbs 无关，
> 换个功能照样会踩：
>
> 1. **`MutuallyExclusiveBuildings` 不对称** —— 270 行里 12 行没有反向登记，
>    要先补对称再求连通分量，不能拿单向边当组。
> 2. **`Modifiers.RunOnce = 1` 是「一次性奖励」的精确判据** —— 任何幂等重建的
>    授予逻辑都必须排除它，否则「送一个商人/间谍」会被反复触发。
> 3. **生成式产物赶不上早期 LoadOrder** —— 虚拟建筑在 20020 才存在，
>    放进 12500 的 `HD_Adapt_Early.sql` 登记必然登记到空气。
> 4. **读别人的表要晚于别人填表**（playbook §1.6）—— 辐射产出继承曾排在 20021，
>    而 HD 要到 25000 才填那两张表，结果是静默抄 0 行。移到 25010 才对。
>
> 唯一保留的是 tier 推导，见 §6.2。

### 6.2 tier 表  —— **已实现（0.2.0）**

> 修订：**Urbs 的继承逻辑根本不需要这张表** —— 「同级」由互斥组直接给出，
> 互斥本身就蕴含同级。这张表实际是给 T7 的大竞技（「娱乐中心拥有一级建筑」）
> 与百科展示用的，且 T7 只能在 **Lua 运行时**读它：
> 推导在 20020，而 `Database/Projects.sql` 在 20000，SQL 阶段读不到。
>
> 推导写法修订：下面原稿那种「前置是 tier1 的设成 tier2」的分级 UPDATE **是错的** ——
> 第一遍跑的时候大学和研究实验室都还是 tier1，会被一起压成 tier2，三级整层消失。
> 实际实现改成「Tier = 自己全部前置里最高的 Tier + 1」同一条语句跑四遍。
> 与 HD 自己的 `HD_BuildingTiers` 对照，177 栋共同建筑里只差 3 栋。



原版没有 tier 概念。自建 `RRW_BuildingTiers`，照抄 HD 的推导算法——它只用原版表：

```sql
create table if not exists RRW_BuildingTiers (
    BuildingType text not null primary key, PrereqDistrict text not null, Tier int not null default 1);
insert or replace into RRW_BuildingTiers (BuildingType, PrereqDistrict)
    select BuildingType, PrereqDistrict from Buildings
    where IsWonder = 0 and InternalOnly = 0 and PrereqDistrict is not null;
update RRW_BuildingTiers set Tier = 0 where PrereqDistrict = 'DISTRICT_CITY_CENTER';
update RRW_BuildingTiers set Tier = 2 where BuildingType in
    (select Building from BuildingPrereqs where PrereqBuilding in (select BuildingType from RRW_BuildingTiers where Tier = 1));
-- 同法递推 Tier 3、Tier 4
```

装了 HD 时，`HD_BuildingTiers` 另外给圣地重排过 tier、剔除过 dummy，与我们的独立推导会有出入；**以我们自己的表为准**（保证两种环境行为一致），但在 `HD_Adapt.sql` 里补上「剔除 `HD_DUMMY_BUILDINGS` 中的建筑」这一条，否则 HD 的虚拟建筑会被我们当成同级建筑继承。

### 6.3 四个城市项目  —— **已实现（0.2.2），以下为落地后的修订**

> 落地文件：`Database/Projects.sql`、`Texts/Texts_Projects.sql`、`Gameplay/RRW_Projects.lua`、
> `UI/Custom/RRW_CommemorationPicker.lua/.xml`、`Database/Civilopedia.xml`。
> ProjectType：`PROJECT_RRW_SENATUS` / `_LUDI_ROMANI` / `_TRIUMPHUS` / `_LUDI_SAECULARES`。
>
> **两处偏离规格书的实现要点，都是查实后不得不改的：**
>
> 1. **门槛不用 `UnlocksFromEffect` + requirement set，改用「旗标虚拟建筑 + `RequiredBuilding`」。**
>    `Projects` 没有 `RequirementSetId` 列，门槛只能挂在 `MODIFIER_PLAYER_ALLOW_PROJECT` 的
>    requirement set 上；而我们要的四个条件里有三个在 325 个 `KIND_REQUIREMENT` 里**没有对应项**
>    （政体等于古典共和、曾占领主要文明原始首都、斗兽场尚未被任何文明建成），
>    也没有 `REQUIREMENT_PLAYER_PROPERTY_MATCHES` 能让 Lua 当中介。
>    更要命的是 `AttachModifierByID` **没有反向操作**，而 SPQR 的政体条件与罗马竞技会的
>    斗兽场条件都是**会变回 false** 的。所以改成 Lua 幂等增删一栋 `BUILDING_RRW_PROJ_*`，
>    `RequiredBuilding` 指向它 —— 一个字段同时表达「只有罗马能做」+ 全部附加门槛，实时生效。
>
> 2. **「一开始就可见但灰显 + 悬停说明缺什么」做不到，引擎不支持。**
>    `ProductionPanel.lua:2208` 对 Project 先跑排除测试，假就连条目都不生成；
>    引擎给 Project 的软失败文案只有「前置被劫掠」与「缺战略资源」两条。
>    按当初定的退路，说明改放到**总览面板的项目格 tooltip**（读 Gameplay 写的
>    `RRW_PROJECT_GATE_REASON_<KEY>`，存 LOC tag 不存译文）+ **百科条目**里。
>
> 其余落地记录：
> - 元老院确立的总督头衔与凯旋仪式的全军升级是**纯数据**，走原版
>   `ProjectCompletionModifiers`（309 行的原版表），没写 Lua。
> - `Events.CityProjectCompleted(playerId, cityId, projectId)` **是真事件**，两个 context 都有。
> - `city:IsOriginalCapital()` 是 UI 专有，包成 `RRW.UI_PlayerHasCapturedOriginalCapital`
>   放在 `UI/Custom/RRW_Bridge.lua`。
> - 「娱乐中心的一级建筑」取自 T6 生成的 `RRW_BuildingTiers`，现网命中
>   `BUILDING_ARENA` / `BUILDING_TLACHTLI` / `BUILDING_JNR_TOURNEY`；只认
>   `DISTRICT_ENTERTAINMENT_COMPLEX` 本身，不认巴西的替代区域（规格原话是「娱乐中心」）。

### 6.3 四个城市项目（原稿）

按规格书 §5.4 实现。落地差异两处：

1. **百年祭的着力点选择弹窗要自己做。** 数据侧走原版 `GameInfo.CommemorationTypes` / `GameInfo.CommemorationModifiers` + `player:AttachModifierByID(row.ModifierId)`；UI 侧照 Bavaria 的 `Festival_Celebration_Panel`（列表 + 确认 + 滚动）。
   - **必须实测的副作用**：手动 attach 的着力点修饰符**可能不随时代结束失效**（原版着力点由时代系统托管）。HD 的 `ChinaGameEraChanged` 正是在处理这件事，并维护了一张 21 项的「永久生效、不要重挂」排除名单。实现时先验证生命周期，必要时照抄那张名单的做法。
2. ~~`COST_PROGRESSION_PREVIOUS_COPIES` 对 Project 是否生效~~ —— **已关闭（2026-09-18）**：查不实，且「Lua 调价」这条退路做不出来（gameplay 侧没有 API 能改 Project 造价）。设计方裁定百年祭造价一律 100，落地写 `NO_PROGRESSION_MODEL`。

其余照抄：前三个用 `MaxPlayerInstances = 1`；`UnlocksFromEffect = 1` + requirement set 双重门槛；效果走 `Events.CityProjectCompleted(playerId, cityId, projectId)`（**原版事件**）的 Lua 钩子，写法照 HD 的 `CourtFestivalCityProjectCompleted`（含 `GameInfo.Projects[...]` 的 nil 守卫）；凯旋仪式直接用兵马俑那条 `MODIFIER_PLAYER_UNITS_ADJUST_GRANT_EXPERIENCE`（`Amount = -1`），不需要写 Lua。

命名坑照旧：`PROJECT_BREAD_AND_CIRCUSES` 与 `PROJECT_CIRCUSES_AND_BREAD` 都已被占，大竞技用 `PROJECT_RRW_LUDI_ROMANI`。

---

## 7. 水渠、文本与配置

### 7.1 水渠

- 保留现有全部效果，只加「可立即建造完成」。
- **移植 Horse `Gameplay/CivilizationTraits.lua:4011-4035`**，把 HD 的 `CivilizationHasTrait` 换成自研版。
- 与自治市 33% 的兼容：先加百分比再 `FinishProgress()`，按规格书 §7.1 不浪费任何锤。**两个钩子都挂 `Events.CityProductionChanged`，注册顺序要保证 33% 先跑**（同文件内按顺序注册）。
- **上游对浴场动过手，但没把它改残，我们什么都不用补。** 实库核实：`BATH_ADDAMENITIES` 确实被删了两次（HD 的 `DL_Districts.sql:217` 与 JNR 的 `aqueduct.sql:35`），但浴场的 +1 宜居度由 `AQUEDUCT_ADDAMENITIES` 承接、内部建筑 +100% 由 `aqueduct.sql:40` 重新挂回，合并后 `DistrictModifiers` 上四条俱在。另加了 `Aqueduct_Self_Food` 相邻。**规格书说「保留现有全部效果」，所以一个数值都不要动。**

### 7.2 文本双写

```sql
insert or replace into EnglishText (Tag, Text) values
	("LOC_XXX",	"English text");
insert or replace into LocalizedText (Language, Tag, Text) values
	("zh_Hans_CN",	"LOC_XXX",	"中文文本");
```

本地惯例：双引号、列对齐、中文块与英文块逐行同序、逻辑分组间空行。只有 `en_US`（走 `EnglishText`）与 `zh_Hans_CN` 两种语言。规格书 §12 是**唯一文本来源**，逐字照抄。

> **铁律：`EnglishText` 是视图，不是表，不能 `update`。**
>
> ```sql
> CREATE VIEW EnglishText AS
>     SELECT Tag, Text, Gender, Plurality FROM LocalizedText WHERE Language = 'en_US';
> CREATE TRIGGER AddEnglishText INSTEAD OF INSERT ON EnglishText BEGIN ... END;
> ```
>
> 只有 `INSTEAD OF INSERT`，**没有 `INSTEAD OF UPDATE`**。所以：
>
> - `insert or replace into EnglishText (Tag, Text) values (...)` —— 可以，全社区都这么写（REPLACE 冲突策略会传进触发器体）。这是**整行替换**。
> - `update EnglishText set Text = ...` —— **直接抛 `cannot modify EnglishText because it is a view`**，整条语句失效。
>
> 凡是「在上游原文末尾追加一句」这类需求（水渠就是），英文侧必须写
> `update LocalizedText set Text = Text || '...' where Language = 'en_US' and Tag = '...'`。
> 这条不止影响水渠，后面任何追加式文本都会踩。

### 7.3 tag 清单

- UA：`LOC_TRAIT_CIVILIZATION_ALL_ROADS_TO_ROME_NAME` / `_DESCRIPTION`（沿用原 TraitType，只换文本）
- 四级：`LOC_ROME_TIER_{MUNICIPIUM,COLONIA,METROPOLIS,URBS}_{NAME,DESCRIPTION}`
- 四项目：`LOC_PROJECT_ROME_{SPQR,LUDI_ROMANI,TRIUMPHUS,LUDI_SAECULARES}_{NAME,SHORT_NAME,DESCRIPTION}`
- 界面：`LOC_ROME_GRANT_RANK_BUTTON` / `_NO_SLOTS` / `_MAXED`
- 通知：`LOC_NOTIFICATION_ROME_RANK_AVAILABLE_MESSAGE` / `_SUMMARY`（规格书 §12 未给，已定，见 §14.3）
- 图标 token 照规格书 §12.6：区域位不带图标；`[ICON_GOVERNOR]` / `[ICON_GREATPERSON]` / `[ICON_GLORY_NORMAL_AGE]`

### 7.4 水渠描述的三态

| 环境 | 实际 tag | 文件 |
|---|---|---|
| 原版 GS | `LOC_DISTRICT_BATH_DESCRIPTION` | `Texts/Texts.sql` |
| 装了 HD | `LOC_DISTRICT_BATH_HD_DESCRIPTION` | `Texts/Text_HD.sql` |
| 装了 HD + 区域扩展（**你的现役环境**） | `LOC_DISTRICT_BATH_DESCRIPTION_JNR_UC` | `Texts/Text_HD.sql` |

**规格书 §12.4 点名的 `_JNR_UC` 是对的**——写规格的人照着实机看到的 tag 写。只是它没提另外两态。三条 update 全放 `Text_HD.sql` 即可，理由见 §14.1。

HD 通过 `HD_Tags_Texts_Early.sql` 的 `update Districts set Description = ...` 和 `HD_Tags_Players_Texts_Early.sql` 的 PlayerItems 配置行**两处**重定向浴场描述；我们要改描述就得同样改两处。

「追加」在 SQL 里不能真的追加（`insert or replace` 是整行替换）。推荐用带幂等护栏的 `update`，避免上游改了原文后被我们覆盖回旧版：

```sql
update LocalizedText set Text = Text || '[NEWLINE]可立即建造完成。'
 where Language = 'zh_Hans_CN' and Tag = 'LOC_DISTRICT_BATH_HD_DESCRIPTION'
   and Text not like '%可立即建造完成%';
```

### 7.5 `Configs/PlayerItems.sql`（重做特有）

这是**「重做」与「新文明」的分水岭**：不 insert 新文明，只改现有条目，否则开局选人界面还显示旧 UA。

```sql
update Players set LeaderAbilityName = 'LOC_TRAIT_CIVILIZATION_ALL_ROADS_TO_ROME_NAME',
                   LeaderAbilityDescription = 'LOC_TRAIT_CIVILIZATION_ALL_ROADS_TO_ROME_DESCRIPTION'
 where LeaderType in ('LEADER_TRAJAN', 'LEADER_JULIUS_CAESAR');
```
（Bavaria 在 `Configs/PlayerItems.sql` 末尾就是这个 `update` 惯用法；Australia 的 `Database/PlayerItems.sql` 则只 `insert or ignore into PlayerItems`。）注意凯撒是 DLC 领袖，语句要能在他不存在时安全空转。

### 7.6 编码

**所有 `.sql` / `.xml` 必须是无 BOM 的 UTF-8。** `debug/Civ6_Database_Log_修复报告.md` 记录的 P0 第 1 条就是 BOM 导致整个文本文件加载失败。只有 `.modinfo` 带 BOM。

---

## 8. 美术与图标管线

### 8.1 原图现状

`Art/icon_raw.png`：1254×1254，**RGB 无 alpha**（PNG colortype 2），金色桂冠 + 紫带 + 红宝石，深紫径向背景。配色与规格书要求的紫色系一致。

### 8.2 要产出什么

| 用途 | 形式 | 尺寸 |
|---|---|---|
| 右侧通知栏图标 | 图集 `ATLAS_RRW_ICONS` 的 Index 0 | **40 与 100 两档必备**（HD 的 `HD_Notifications_40/100.dds` 就是这两档） |
| 城市按钮图标 | 同图集 Index 1 | 32（若直接复用原版单位晋升图标则可省） |
| 启动栏图标 | 独立贴图 `RRW_LaunchBar.dds` | 50×50（内嵌 Image 显示 35×35） |

图集网格取 2×2（留两格备用），故 40 档贴图 80×80、100 档 200×200。

**通知类型名裁定为 `NOTIFICATION_ROME_RANK_AVAILABLE`**（依据 spec §4.4(3)；文本 tag 是 `LOC_NOTIFICATION_ROME_RANK_AVAILABLE_*`，三者必须一致）。**图标命名是硬约定**：对应的图标名必须是 `ICON_NOTIFICATION_ROME_RANK_AVAILABLE`——引擎自己拼 `ICON_` 前缀，Lua 里没有任何地方能指定通知图标。

### 8.3 处理步骤

1. **抠背景**：按亮度/色相生成 alpha（深紫背景 → 0，金色桂冠 → 255），边缘羽化 1–2 px，桂冠中央镂空处也要透明。
2. **裁切留边**：正方形居中，四周留约 6% 透明边，避免在圆形按钮里被切。
3. **缩放**：Lanczos 到各档尺寸。
4. **转 DDS**：与 HD 通知图集同格式——**无压缩 32 位 BGRA + 完整 mipmap 链**（实测 `HD_Notifications_40.dds`：240×240、无 FourCC、8 级 mip）。DDS 头只有 128 字节，numpy 直接写即可。
5. 落盘 `Textures/`，在 `Icons/Icons.xml` 注册，**`IconTextureAtlases` 必须写在 `IconDefinitions` 之前**（`debug/` 报告 P1 第 11 条就是这个顺序问题导致外键失败）。
6. `ImportFiles` 会把 VFS 拍平，`Filename=` 写**裸文件名**（带不带 `.dds` 都可）。

### 8.4 工具链现状

本机有 Python 3.12 + numpy，**没有 Pillow / ImageMagick / texconv / nvcompress**。两条路：

- **A（推荐）**：`pip install pillow`，PIL 读 PNG + 高质量缩放，numpy 写 DDS。需要联网许可。
- **B（零依赖）**：`zlib` + numpy 手写 PNG 解码（非隔行 8-bit RGB，约 40 行）+ 自写缩放。可行，但抠图与缩放质量差一档。

脚本落 `Art/build_icons.py`，产物 check in 到 `Textures/`。

### 8.5 明确不走 `.blp` / `.dep` 路线

Bavaria 与 Australia 把图集打进 `Platforms/{Windows,MacOS}/BLPs/UITexture.blp`，配 577 行的 `.dep` 清单和 `<UpdateArt>`——那是 ModBuddy Asset Editor 的产物，Bavaria 因此在仓库里背了约 100 MB 二进制。`normalCiv1` 证明纯 UI 图标**完全不需要这套**：散装 `.dds` + `Icons.xml` + `<UpdateIcons>` 即可。只有要动 3D 美术库或 `.artdef` 时才需要 `.blp`/`.dep`，本项目不需要。

---

## 9. 兼容性

### 9.1 与 Horse 的关系：取代，只作参考

`Mods/Horse/`（马而不同）是 HD 的子模组，里面那版罗马重做（UA 内商特化、UD 立即完成）是**上一版、已过时**。已定：

- **实机只启用本 mod**，两者不要同时开。同时开会叠加（例如非首都 +1 商路容量 与 特许市 +1 商路容量 吃两份），且双方都写 `LOC_TRAIT_CIVILIZATION_ALL_ROADS_TO_ROME_DESCRIPTION`。
- **不写运行时拆除代码**（不在 `Last.sql` 里 delete Horse 的 `HD_ROME_*`）。只在 README 声明取代关系。
- Horse 的代码**作为实现参考照抄**，避免重复造轮子——具体是水渠立即完成（`Gameplay/CivilizationTraits.lua:4011-4035`）与商路国际产出继承（`UpdateDataBase/DL_Civilizations.sql:29-60`）两段。

### 9.2 其他

| 对象 | 影响 |
|---|---|
| HD v2.2 | 主要适配目标；差异全部收进 `HD_Adapt*.sql` 与 `Text_HD.sql` |
| District Expansion (JNR) | 可能影响浴场描述 tag，待 §12 第 2 条确认 |
| 第三方通知 mod | 我们只加自己的 `NOTIFICATION_` 类型、不替换 `NotificationPanel`，无冲突 |
| 原版（只有 R&F + GS） | 必须能跑。辐射产出继承自动不存在；Urbs 互斥组只剩原版那几组 |

---

## 10. 验收与验证

规格书 §9 的 11 条全部保留，第 7 条（用 `<PEDIA>` 跑 Main audit）**替换为**：本 mod 自带百科页在游戏内可打开，四级与四项目条目文本非空。

### 10.1 每次改完必做三件事

1. `Logs/Database.log` 搜 `syntax error` / `Failed Validation` / `no such table` / `Invalid Reference`，**必须零新增**。`UNIQUE constraint failed: LocalizedText` 是本机既有噪音，可忽略（基线见 `debug/Database_Log_噪音记录_基础配置.md`）。
2. `Logs/Lua.log` 搜 `RRW` 与报错栈。
3. **验证产物而不是看日志**——规格书 §9.7 那句「本项目链路上任何环节都不会大声失败」在独立 mod 下同样成立：SQL 行被静默丢弃是常态，必须进游戏看效果。

### 10.2 两套环境都要过

| 环境 | 检查重点 |
|---|---|
| 原版 GS（只开本 mod） | 不能有任何 `Invalid Reference` 指向 HD 符号 |
| 现役全家桶（HD 2.2 + JNR + 其余） | 数值、文本、与 Horse 的冲突表现 |

### 10.2b 实机踩过的三条铁律（首次实机换来的，别再踩）

**(1) 每个 gameplay 脚本跑在自己独立的 Lua state 里。**
`AddGameplayScripts` 里列的每个 `.lua` 是一个独立 context —— Lua.log 每行的前缀
（`RRW_GP_Utils:` / `RRW_Ranks:` / `RRW_Metropolis:`）就是 context 名。
**全局变量不跨文件。** 在 A 文件里 `RRW = RRW or {}`，B 文件里看到的 `RRW` 是 nil。

跨文件共享只有 `ExposedMembers` 一条路。每个文件顶部固定写：

```lua
ExposedMembers.RRW = ExposedMembers.RRW or {};
RRW = ExposedMembers.RRW;
```

HD 在它**每一个** gameplay 脚本顶部都重复 `ExposedMembers.DLHD.Utils` 那三行，
原因就在这里。当初调研报告里原样引了这三行，但没点破它的必要性，结果照抄了形式、
漏掉了实质 —— 整个等级体系一行都没跑起来，表现为「数据库全对、功能全死」。

**(2) UI context 与 gameplay context 的 API 不是一套。**
`player:GetCulture():GetCurrentGovernment()` 只在 UI context 存在；gameplay 侧调用
直接抛 `function expected instead of nil`。
**判据：一个 API 出现在 `UI/` 目录下的文件里，不代表 gameplay 脚本能用。**
抄 API 之前先看它所在的文件是挂在 `AddUserInterfaces`/`ImportFiles` 还是
`AddGameplayScripts` 下。gameplay 侧读不到的状态，就用「事件参数 + 玩家 property 缓存」
自己记（政体层级就是这么解决的）。

**(3) 图标的 Size 必须命中某个已声明的图集档位。**
`<Image Icon="X" Size="38,38">` 会去找 `IconSize=38` 的图集行；没有这一档就解析不到，
渲染成空白或错位。写之前先查目标图集声明了哪些档：

| 图集 | 档位 |
|---|---|
| `ICON_ATLAS_UNIT_ACTIONS`（含 `ICON_UNITCOMMAND_PROMOTE`） | 38 / 50 / 80 |
| `ICON_ATLAS_STATS`（含 `ICON_PROMOTION`） | 16 / 22 / 32 / 45 / 55 |
| 本 mod 的 `ATLAS_RRW_ICONS` | 32 / 40 / 50 / 100 / 256 |

同理，**散装贴图用 `Texture=` 时不会按 Image 的 Size 缩放**，50×50 的贴图放进
35×35 的 Image 会溢出且裁切不居中。要控制尺寸就走图集的 `Icon=`。

### 10.3 离线校验：`DebugGameplay.sqlite`（强烈推荐，比读代码可靠）

```
%LOCALAPPDATA%\Firaxis Games\Sid Meier's Civilization VI\Cache\DebugGameplay.sqlite
```

这是游戏**上次启动时构建出来的完整 Gameplay 数据库**（37 MB，含本体 + 全部已启用 mod 的最终合并结果）。用 `sqlite3` 只读打开即可查询：

```python
import sqlite3
c = sqlite3.connect("file:" + path + "?mode=ro", uri=True)
c.execute("select count(*) from Types where Type=?", ('MODIFIER_XXX',)).fetchone()
```

**任何「这个 Modifier / Requirement 类型存在吗、参数叫什么、原版值是多少」的问题，先查这里，不要靠记忆或翻 wiki。**

已用它核实、可直接采信的事实：

| 结论 | 来源表 |
|---|---|
| `MODIFIER_SINGLE_CITY_EXTRA_DISTRICT`、`MODIFIER_PLAYER_CITIES_EXTRA_DISTRICT`、`MODIFIER_PLAYER_ADJUST_TRADE_ROUTE_CAPACITY`、`MODIFIER_SINGLE_CITY_ADJUST_GREAT_PERSON_POINT`、`MODIFIER_SINGLE_CITY_ADJUST_TRADE_ROUTE_YIELD_TO_OTHERS`、`MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_PER_POPULATION`、`MODIFIER_PLAYER_UNITS_ADJUST_GRANT_EXPERIENCE` **全部存在** | `Types` |
| 判定「玩家是罗马」用 `REQUIREMENT_PLAYER_TYPE_MATCHES` + 参数 `CivilizationType`。**`REQUIREMENT_PLAYER_HAS_CIVILIZATION_TYPE_MATCHES` 不存在** | `Types` |
| 罗马现有三条 UA 修饰符：`TRAIT_FREE_ROADS_TO_CAPITAL`、`TRAIT_FREE_TRADING_POSTS`、`TRAIT_GOLD_FROM_DOMESTIC_TRADING_POSTS`。**新 UA 必须把这三条从 `TraitModifiers` 删掉** | `TraitModifiers` |
| 罗马三条 CivilizationTraits：`..._ALL_ROADS_TO_ROME`、`..._DISTRICT_BATH`、`..._UNIT_ROMAN_LEGION` | `CivilizationTraits` |
| `DISTRICT_BATH`：Cost 48、Housing 2、Entertainment 1、**`RequiresPopulation = 0`**（非专业化区域，故不在 Urbs §5.1 范围内） | `Districts` |
| 现役环境下 `Districts.Description = 'LOC_DISTRICT_BATH_DESCRIPTION_JNR_UC'`（见 §13.1） | `Districts` |
| `MutuallyExclusiveBuildings` 现有 **270 行**（原版 + HD + JNR 合并后），成对双向登记（`BARRACKS↔STABLE`、`MUSEUM_ART↔MUSEUM_ARTIFACT`、火箭三件套等） | 该表 |

**注意这个库是「上次启动时启用了哪些 mod」的快照**，不是纯原版。要验证「没有 HD 时是否成立」，得关掉 mod 重启一次游戏再查。

**同目录另外两个库不能这么用。** `DebugLocalization.sqlite` 与 `DebugConfiguration.sqlite` 是 **mod 文本/配置合并之前**的快照（实测：0 条 `_JNR_UC` tag、0 条 `_HD_DESCRIPTION` tag，`LOC_DISTRICT_AQUEDUCT_NAME` 仍是原版的 `Aqueduct` 而不是区域扩展改的 `Cistern`；时间戳也比 `DebugGameplay.sqlite` 早几分钟）。它们只能当**原版基线 + schema 参考**。要查某个 mod tag 的实际文本，只能去上游 mod 的源码里找。

不过 `DebugLocalization.sqlite` 的 schema 本身很有用——下面这条铁律就是从它的 `sqlite_master` 里读出来的。

---

## 11. 分期与 subagent 任务拆分

依赖关系：`T0 → {T1, T2, T3, T5} → T4 → {T6, T7}`

| 任务 | 内容 | 依赖 |
|---|---|---|
| **T0 骨架** | 目录、`RomeRework.modinfo`（GUID / criteria / LoadOrder 全表）、`RRW_TableDefinations.sql`、`Requirements.sql` 的 Types+DynamicModifiers 注册、`Configs/PlayerItems.sql`、`Texts/Texts.sql` 全量文本（规格书 §12 照抄）、README / CHANGELOG / LICENSE。**交付标准：能进游戏，Database.log 零新增错误** | — |
| **T1 等级体系** | 四级虚拟建筑与修饰符、名额派生、`GameEvents.RRW_PromoteCity`、易主处理、`RRW_GP_Utils.lua` | T0 |
| **T2 都会系数** | 自研 BinaryCompress + 14 条位修饰符 + 商路计数去抖 + 移植 Horse 的商路产出继承 SQL | T0 |
| **T3 水渠** | 移植 Horse 的立即完成 + 文本两态 | T0 |
| **T4 UI 三处** | 城市按钮、启动栏 + 总览面板（滚动 / 分组 / 角标 / 名额预算 / 共用 `CanPromote`）、通知、音效与浮动文字 | T1 |
| **T5 美术** | `build_icons.py` + `Textures/*.dds` + `Icons/Icons.xml` | T0（可与 T1–T3 并行） |
| **T6 Urbs 特效** | `RRW_BuildingTiers` + `Urbs_Dummies.sql` 生成式 SQL + `RRW_Urbs.lua` 幂等重建 + `HD_Adapt.sql` 辐射产出段 | T1 |
| **T7 四项目** | `Projects.sql` + `RRW_Projects.lua` + 百年祭选择弹窗 | T1, T4 |

每个任务交付时：跑一遍 §10.1 三件事，并在 `CHANGELOG.md` 记一行。

---

## 12. 已拍板事项

| # | 决定 |
|---|---|
| 1 | **Horse 是过时的罗马重做，只作实现参考**（避免重复造轮子），实机只启用本 mod。**不写运行时拆除代码**；README 声明本 mod 取代 Horse 的罗马重做、二者不要同时启用。 |
| 2 | **首轮执行 T0 + Phase 1（T1–T5）**；Phase 2（T6/T7）另起一轮。 |
| 3 | **图标走方案 A**：允许 `pip install pillow`。 |
| 4 | **mod 名**：`罗马重做：永恒之城` / `Rome: The Eternal City`。**作者**：机动战士高俅（Steam 创意工坊 ID）。Description 里附 GitHub 链接（发布后开源）。 |
| 5 | **仓库**：`https://github.com/bingyang1132/rome-rework.git`（远端已建、当前为空）。本地 `git init`，分支 `main`。注意这是 GitHub，不是其余独立 mod 用的 gitee。 |

## 13. 仍需回问设计方的事项

1. ~~**规格书 §11 遗留**：`COST_PROGRESSION_PREVIOUS_COPIES` 对 Project 是否生效~~ —— **已关闭（2026-09-18）**：查不实，退路也做不出来，设计方改成百年祭造价一律 100。

---

## 14. 已关闭的疑点（存档，避免再讨论一遍）

**14.1 水渠描述的三态 —— 已查清，无需额外 criteria。**

链条是：原版给 `DISTRICT_BATH` 一个 `LOC_DISTRICT_BATH_DESCRIPTION` → HD 改写成 `LOC_DISTRICT_BATH_HD_DESCRIPTION` → `HD_DistrictsDiversity`（Steam 名「Harmony in Diversity v2.2: District Expansion」，基于 JNR 的区域扩展系列，故其 tag 一律带 `_JNR_UC` 后缀）在 `Database/aqueduct.sql:10` 再改写成 `LOC_DISTRICT_BATH_DESCRIPTION_JNR_UC`。你现役环境最终生效的是最后这个。

**关键事实：`HD_DistrictsDiversity` 在 modinfo 里硬依赖 HD**（`<Dependencies>` 第一条就是 `521b8777-…`），所以「只装区域扩展、不装 HD」这个组合根本不存在。因此把三条 update 全放在 `criteria="HD_Adapt"` 的 `Texts/Text_HD.sql` 里就是完备的：

- 装了 HD 不装区域扩展 → HD tag 被改，JNR tag 那条 update 命中 0 行，无害空转；
- 装了 HD 也装区域扩展 → 两条都改，实际生效的 JNR tag 被覆盖到；
- 没装 HD → 整个文件不加载，只有 `Texts/Texts.sql` 里的原版 tag 生效。

**结论：不加 `JNR_Adapt` criteria。** §4.2 里那条备选作废。

**14.2 SPQR 英文名的 `Que` 是笔误** —— 已确认，`Texts/Texts.sql` 改为 `Senatus Populusque Romanus`，与规格书 §12.1 / §12.2 内部一致。

**14.3 通知文本** —— 已定：`MESSAGE` = 「新的城市等级名额可用」/「New city rank grant available」；`SUMMARY` = 「『{1_TierName}』名额+{2_Amount}。可在城市面板或『罗马共同体』总览中授予。」术语与规格书一致（城市等级 / 名额 / 授予）。

**14.4 `HD_DUMMY_BUILDINGS` 与 `REQUIREMENT_PLAYER_TYPE_MATCHES`** 两处规格书笔误已就地修正，见 §10.3。
