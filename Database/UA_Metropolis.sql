-- 罗马重做：罗马共同体 —— 都会系数的数据侧
-- 归属任务：T2（都会系数）。criteria = Expansion2，LoadOrder 20000。
-- 对应 spec §2.3 / §6，localization-plan §5.5。
--
-- ###########################################################################
-- 0.2.9 变更：本文件两条效果从「都会」整体移交「罗马」
-- ###########################################################################
-- 挂载点由 BUILDING_RRW_RANK_METROPOLIS 全部改为 BUILDING_RRW_RANK_URBS。
--
-- 理由：等级是继承制（RRW.GrantRanksUpTo 授予 1..level 的全部等级建筑），
-- 所以罗马**本来就有**都会的一切，「把都会的能力给罗马」是空操作。
-- 要让罗马成为**唯一**的商路中心，只能让都会**不再**有。
--
-- 连带的口径变化：HD 是 1 对 1 单向限 1，所以以罗马为终点的国内商路条数
-- 上限 = 城市数。特许市的 +1 商路容量不再是「喂给都会」，而是
-- 「让更多城市有余力派一条去罗马」—— 因果链仍成立，但强度随铺城数线性增长。
--
-- 文件名保留 UA_Metropolis.sql：改名要牵动 modinfo 与一堆注释引用，不值当。
-- 下面正文里凡是写「都会」的地方，语义现在都是「罗马」。
--
-- 本文件两块内容：
--   A. 每条以本城为终点的国内商路 +3% 科技 / +3% 文化
--      —— 自研二进制折叠的 16 条位修饰符（科技 8 + 文化 8）。
--   B. 以本城为终点的国内商路额外获得本城作为国际目的地时的产出
--      —— 移植 Horse/UpdateDataBase/DL_Civilizations.sql:29-60 的生成式 SQL。
--
-- Lua 侧（商路计数 + 去抖 + 写地块属性）在 Gameplay/RRW_Metropolis.lua。
--
-- 实库核对（localization-plan §10.3，Cache/DebugGameplay.sqlite 只读）：
--   MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_MODIFIER
--       存在；DynamicModifiers = (COLLECTION_OWNER, EFFECT_ADJUST_CITY_YIELD_MODIFIER)；
--       参数名是 Amount（百分比整数，如 BROADWAY_ADDCULTUREYIELD Amount=30 即 +30%）+ YieldType。
--       **不是 Percent。**
--   MODIFIER_SINGLE_CITY_ADJUST_TRADE_ROUTE_YIELD_TO_OTHERS
--       存在；(COLLECTION_OWNER, EFFECT_ADJUST_TRADE_ROUTE_YIELD_TO_OTHERS)；
--       参数 YieldType / Amount / Domestic。
--   REQUIREMENT_PLOT_PROPERTY_MATCHES  存在；参数 PropertyName / PropertyMinimum。
--   REQUIREMENT_CITY_HAS_DISTRICT      存在；参数 DistrictType（可选 MustBeFunctioning，
--                                      103 处用例里 101 处省略，默认即「必须已建成」）。
--   现成同型先例（HD，与 A 块逐字段同构）：
--       HD_GOVERNOR_EDUCATOR_RIGHT_3_CITY_YIELDS_<exp>
--         = MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_MODIFIER
--         + OwnerRequirementSetId = HD_PLOT_BINARY_COMPRESS_..._<exp>_REQUIREMENTS
--         + REQUIREMENTSET_TEST_ANY + 一条 REQUIREMENT_PLOT_PROPERTY_MATCHES。
--   现成同型先例（B 块的挂载方式）：
--       BUILDING_SUKIENNICE 用 BuildingModifiers 挂了 10 条
--       MODIFIER_SINGLE_CITY_ADJUST_TRADE_ROUTE_YIELD_TO_OTHERS，
--       证明这个类型挂建筑成立，不必挂 DistrictModifiers。
--
-- 纪律：
--   - 绝不往 HD 的 HD_Binary_Compress_Keys 插行（那会让 HD 在 LoadOrder 30000
--     替我们生成 requirement，耦合且脆）。本文件手写全部 16 条，不上生成器。
--   - 性能红线（spec §6.1 / §7.3）：开销来自被求值的 Modifier 行数。
--     A 块 16 条是上限，不要膨胀。


-- ===========================================================================
-- A. 都会系数：每条抵达的国内商路 +3% 科技 / +3% 文化
-- ===========================================================================
-- 位数上限 GlobalParameters.RRW_BINARY_COMPRESS_MAX_EXP = 7（RRW_TableDefinations.sql），
-- 故 Exp 取 0..7，Amount = 1/2/4/8/16/32/64/128，覆盖 0-255%。
-- Lua 侧 RRW.BinaryCompress(pct, 市中心地块, 'RRW_PLOT_BC_METRO_SCIENCE') 会把 pct
-- 按位写成地块属性 RRW_PLOT_BC_METRO_SCIENCE_<i>（0 或 1），文化同理。
--
-- 演算（自检第 3 条）：一座都会有 6 条抵达的国内商路 -> pct = 3 * 6 = 18
--   18 = 10010b -> 点亮 _4（16）与 _1（2）两位
--   -> 生效修饰符 Amount = 16 + 2 = 18 -> +18% 科技、+18% 文化。与 Lua 写入口径一致。

-- --- A.1 挂到 Metropolis 虚拟建筑（由 T1 的 UA_Ranks.sql 创建） -------------
insert or replace into BuildingModifiers
  (BuildingType,                     ModifierId)
values
  ('BUILDING_RRW_RANK_URBS',   'RRW_METRO_SCIENCE_BC_0'),
  ('BUILDING_RRW_RANK_URBS',   'RRW_METRO_SCIENCE_BC_1'),
  ('BUILDING_RRW_RANK_URBS',   'RRW_METRO_SCIENCE_BC_2'),
  ('BUILDING_RRW_RANK_URBS',   'RRW_METRO_SCIENCE_BC_3'),
  ('BUILDING_RRW_RANK_URBS',   'RRW_METRO_SCIENCE_BC_4'),
  ('BUILDING_RRW_RANK_URBS',   'RRW_METRO_SCIENCE_BC_5'),
  ('BUILDING_RRW_RANK_URBS',   'RRW_METRO_SCIENCE_BC_6'),
  ('BUILDING_RRW_RANK_URBS',   'RRW_METRO_SCIENCE_BC_7'),
  ('BUILDING_RRW_RANK_URBS',   'RRW_METRO_CULTURE_BC_0'),
  ('BUILDING_RRW_RANK_URBS',   'RRW_METRO_CULTURE_BC_1'),
  ('BUILDING_RRW_RANK_URBS',   'RRW_METRO_CULTURE_BC_2'),
  ('BUILDING_RRW_RANK_URBS',   'RRW_METRO_CULTURE_BC_3'),
  ('BUILDING_RRW_RANK_URBS',   'RRW_METRO_CULTURE_BC_4'),
  ('BUILDING_RRW_RANK_URBS',   'RRW_METRO_CULTURE_BC_5'),
  ('BUILDING_RRW_RANK_URBS',   'RRW_METRO_CULTURE_BC_6'),
  ('BUILDING_RRW_RANK_URBS',   'RRW_METRO_CULTURE_BC_7');

-- --- A.2 16 个位 requirement -----------------------------------------------
-- 先建 requirement 与 requirement set，再建引用它们的修饰符（外键按语句即时检查时也不会失败）。
-- PropertyName 必须与 Lua 侧 RRW.BinaryCompress 写的键名逐字一致：
--   key .. '_' .. i，key = 'RRW_PLOT_BC_METRO_SCIENCE' / 'RRW_PLOT_BC_METRO_CULTURE'。
insert or ignore into Requirements
  (RequirementId,                            RequirementType)
values
  ('RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_0',   'REQUIREMENT_PLOT_PROPERTY_MATCHES'),
  ('RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_1',   'REQUIREMENT_PLOT_PROPERTY_MATCHES'),
  ('RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_2',   'REQUIREMENT_PLOT_PROPERTY_MATCHES'),
  ('RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_3',   'REQUIREMENT_PLOT_PROPERTY_MATCHES'),
  ('RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_4',   'REQUIREMENT_PLOT_PROPERTY_MATCHES'),
  ('RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_5',   'REQUIREMENT_PLOT_PROPERTY_MATCHES'),
  ('RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_6',   'REQUIREMENT_PLOT_PROPERTY_MATCHES'),
  ('RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_7',   'REQUIREMENT_PLOT_PROPERTY_MATCHES'),
  ('RRW_REQUIRES_PLOT_BC_METRO_CULTURE_0',   'REQUIREMENT_PLOT_PROPERTY_MATCHES'),
  ('RRW_REQUIRES_PLOT_BC_METRO_CULTURE_1',   'REQUIREMENT_PLOT_PROPERTY_MATCHES'),
  ('RRW_REQUIRES_PLOT_BC_METRO_CULTURE_2',   'REQUIREMENT_PLOT_PROPERTY_MATCHES'),
  ('RRW_REQUIRES_PLOT_BC_METRO_CULTURE_3',   'REQUIREMENT_PLOT_PROPERTY_MATCHES'),
  ('RRW_REQUIRES_PLOT_BC_METRO_CULTURE_4',   'REQUIREMENT_PLOT_PROPERTY_MATCHES'),
  ('RRW_REQUIRES_PLOT_BC_METRO_CULTURE_5',   'REQUIREMENT_PLOT_PROPERTY_MATCHES'),
  ('RRW_REQUIRES_PLOT_BC_METRO_CULTURE_6',   'REQUIREMENT_PLOT_PROPERTY_MATCHES'),
  ('RRW_REQUIRES_PLOT_BC_METRO_CULTURE_7',   'REQUIREMENT_PLOT_PROPERTY_MATCHES');

insert or ignore into RequirementArguments
  (RequirementId,                            Name,               Value)
values
  ('RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_0',   'PropertyName',     'RRW_PLOT_BC_METRO_SCIENCE_0'),
  ('RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_0',   'PropertyMinimum',  1),
  ('RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_1',   'PropertyName',     'RRW_PLOT_BC_METRO_SCIENCE_1'),
  ('RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_1',   'PropertyMinimum',  1),
  ('RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_2',   'PropertyName',     'RRW_PLOT_BC_METRO_SCIENCE_2'),
  ('RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_2',   'PropertyMinimum',  1),
  ('RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_3',   'PropertyName',     'RRW_PLOT_BC_METRO_SCIENCE_3'),
  ('RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_3',   'PropertyMinimum',  1),
  ('RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_4',   'PropertyName',     'RRW_PLOT_BC_METRO_SCIENCE_4'),
  ('RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_4',   'PropertyMinimum',  1),
  ('RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_5',   'PropertyName',     'RRW_PLOT_BC_METRO_SCIENCE_5'),
  ('RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_5',   'PropertyMinimum',  1),
  ('RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_6',   'PropertyName',     'RRW_PLOT_BC_METRO_SCIENCE_6'),
  ('RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_6',   'PropertyMinimum',  1),
  ('RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_7',   'PropertyName',     'RRW_PLOT_BC_METRO_SCIENCE_7'),
  ('RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_7',   'PropertyMinimum',  1),
  ('RRW_REQUIRES_PLOT_BC_METRO_CULTURE_0',   'PropertyName',     'RRW_PLOT_BC_METRO_CULTURE_0'),
  ('RRW_REQUIRES_PLOT_BC_METRO_CULTURE_0',   'PropertyMinimum',  1),
  ('RRW_REQUIRES_PLOT_BC_METRO_CULTURE_1',   'PropertyName',     'RRW_PLOT_BC_METRO_CULTURE_1'),
  ('RRW_REQUIRES_PLOT_BC_METRO_CULTURE_1',   'PropertyMinimum',  1),
  ('RRW_REQUIRES_PLOT_BC_METRO_CULTURE_2',   'PropertyName',     'RRW_PLOT_BC_METRO_CULTURE_2'),
  ('RRW_REQUIRES_PLOT_BC_METRO_CULTURE_2',   'PropertyMinimum',  1),
  ('RRW_REQUIRES_PLOT_BC_METRO_CULTURE_3',   'PropertyName',     'RRW_PLOT_BC_METRO_CULTURE_3'),
  ('RRW_REQUIRES_PLOT_BC_METRO_CULTURE_3',   'PropertyMinimum',  1),
  ('RRW_REQUIRES_PLOT_BC_METRO_CULTURE_4',   'PropertyName',     'RRW_PLOT_BC_METRO_CULTURE_4'),
  ('RRW_REQUIRES_PLOT_BC_METRO_CULTURE_4',   'PropertyMinimum',  1),
  ('RRW_REQUIRES_PLOT_BC_METRO_CULTURE_5',   'PropertyName',     'RRW_PLOT_BC_METRO_CULTURE_5'),
  ('RRW_REQUIRES_PLOT_BC_METRO_CULTURE_5',   'PropertyMinimum',  1),
  ('RRW_REQUIRES_PLOT_BC_METRO_CULTURE_6',   'PropertyName',     'RRW_PLOT_BC_METRO_CULTURE_6'),
  ('RRW_REQUIRES_PLOT_BC_METRO_CULTURE_6',   'PropertyMinimum',  1),
  ('RRW_REQUIRES_PLOT_BC_METRO_CULTURE_7',   'PropertyName',     'RRW_PLOT_BC_METRO_CULTURE_7'),
  ('RRW_REQUIRES_PLOT_BC_METRO_CULTURE_7',   'PropertyMinimum',  1);

insert or ignore into RequirementSets
  (RequirementSetId,                            RequirementSetType)
values
  ('RRW_PLOT_BC_METRO_SCIENCE_0_REQUIREMENTS',  'REQUIREMENTSET_TEST_ANY'),
  ('RRW_PLOT_BC_METRO_SCIENCE_1_REQUIREMENTS',  'REQUIREMENTSET_TEST_ANY'),
  ('RRW_PLOT_BC_METRO_SCIENCE_2_REQUIREMENTS',  'REQUIREMENTSET_TEST_ANY'),
  ('RRW_PLOT_BC_METRO_SCIENCE_3_REQUIREMENTS',  'REQUIREMENTSET_TEST_ANY'),
  ('RRW_PLOT_BC_METRO_SCIENCE_4_REQUIREMENTS',  'REQUIREMENTSET_TEST_ANY'),
  ('RRW_PLOT_BC_METRO_SCIENCE_5_REQUIREMENTS',  'REQUIREMENTSET_TEST_ANY'),
  ('RRW_PLOT_BC_METRO_SCIENCE_6_REQUIREMENTS',  'REQUIREMENTSET_TEST_ANY'),
  ('RRW_PLOT_BC_METRO_SCIENCE_7_REQUIREMENTS',  'REQUIREMENTSET_TEST_ANY'),
  ('RRW_PLOT_BC_METRO_CULTURE_0_REQUIREMENTS',  'REQUIREMENTSET_TEST_ANY'),
  ('RRW_PLOT_BC_METRO_CULTURE_1_REQUIREMENTS',  'REQUIREMENTSET_TEST_ANY'),
  ('RRW_PLOT_BC_METRO_CULTURE_2_REQUIREMENTS',  'REQUIREMENTSET_TEST_ANY'),
  ('RRW_PLOT_BC_METRO_CULTURE_3_REQUIREMENTS',  'REQUIREMENTSET_TEST_ANY'),
  ('RRW_PLOT_BC_METRO_CULTURE_4_REQUIREMENTS',  'REQUIREMENTSET_TEST_ANY'),
  ('RRW_PLOT_BC_METRO_CULTURE_5_REQUIREMENTS',  'REQUIREMENTSET_TEST_ANY'),
  ('RRW_PLOT_BC_METRO_CULTURE_6_REQUIREMENTS',  'REQUIREMENTSET_TEST_ANY'),
  ('RRW_PLOT_BC_METRO_CULTURE_7_REQUIREMENTS',  'REQUIREMENTSET_TEST_ANY');

insert or ignore into RequirementSetRequirements
  (RequirementSetId,                            RequirementId)
values
  ('RRW_PLOT_BC_METRO_SCIENCE_0_REQUIREMENTS',  'RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_0'),
  ('RRW_PLOT_BC_METRO_SCIENCE_1_REQUIREMENTS',  'RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_1'),
  ('RRW_PLOT_BC_METRO_SCIENCE_2_REQUIREMENTS',  'RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_2'),
  ('RRW_PLOT_BC_METRO_SCIENCE_3_REQUIREMENTS',  'RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_3'),
  ('RRW_PLOT_BC_METRO_SCIENCE_4_REQUIREMENTS',  'RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_4'),
  ('RRW_PLOT_BC_METRO_SCIENCE_5_REQUIREMENTS',  'RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_5'),
  ('RRW_PLOT_BC_METRO_SCIENCE_6_REQUIREMENTS',  'RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_6'),
  ('RRW_PLOT_BC_METRO_SCIENCE_7_REQUIREMENTS',  'RRW_REQUIRES_PLOT_BC_METRO_SCIENCE_7'),
  ('RRW_PLOT_BC_METRO_CULTURE_0_REQUIREMENTS',  'RRW_REQUIRES_PLOT_BC_METRO_CULTURE_0'),
  ('RRW_PLOT_BC_METRO_CULTURE_1_REQUIREMENTS',  'RRW_REQUIRES_PLOT_BC_METRO_CULTURE_1'),
  ('RRW_PLOT_BC_METRO_CULTURE_2_REQUIREMENTS',  'RRW_REQUIRES_PLOT_BC_METRO_CULTURE_2'),
  ('RRW_PLOT_BC_METRO_CULTURE_3_REQUIREMENTS',  'RRW_REQUIRES_PLOT_BC_METRO_CULTURE_3'),
  ('RRW_PLOT_BC_METRO_CULTURE_4_REQUIREMENTS',  'RRW_REQUIRES_PLOT_BC_METRO_CULTURE_4'),
  ('RRW_PLOT_BC_METRO_CULTURE_5_REQUIREMENTS',  'RRW_REQUIRES_PLOT_BC_METRO_CULTURE_5'),
  ('RRW_PLOT_BC_METRO_CULTURE_6_REQUIREMENTS',  'RRW_REQUIRES_PLOT_BC_METRO_CULTURE_6'),
  ('RRW_PLOT_BC_METRO_CULTURE_7_REQUIREMENTS',  'RRW_REQUIRES_PLOT_BC_METRO_CULTURE_7');

-- --- A.3 16 条位修饰符 -----------------------------------------------------
insert or replace into Modifiers
  (ModifierId,                ModifierType,                                      OwnerRequirementSetId)
values
  ('RRW_METRO_SCIENCE_BC_0',  'MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_MODIFIER', 'RRW_PLOT_BC_METRO_SCIENCE_0_REQUIREMENTS'),
  ('RRW_METRO_SCIENCE_BC_1',  'MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_MODIFIER', 'RRW_PLOT_BC_METRO_SCIENCE_1_REQUIREMENTS'),
  ('RRW_METRO_SCIENCE_BC_2',  'MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_MODIFIER', 'RRW_PLOT_BC_METRO_SCIENCE_2_REQUIREMENTS'),
  ('RRW_METRO_SCIENCE_BC_3',  'MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_MODIFIER', 'RRW_PLOT_BC_METRO_SCIENCE_3_REQUIREMENTS'),
  ('RRW_METRO_SCIENCE_BC_4',  'MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_MODIFIER', 'RRW_PLOT_BC_METRO_SCIENCE_4_REQUIREMENTS'),
  ('RRW_METRO_SCIENCE_BC_5',  'MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_MODIFIER', 'RRW_PLOT_BC_METRO_SCIENCE_5_REQUIREMENTS'),
  ('RRW_METRO_SCIENCE_BC_6',  'MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_MODIFIER', 'RRW_PLOT_BC_METRO_SCIENCE_6_REQUIREMENTS'),
  ('RRW_METRO_SCIENCE_BC_7',  'MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_MODIFIER', 'RRW_PLOT_BC_METRO_SCIENCE_7_REQUIREMENTS'),
  ('RRW_METRO_CULTURE_BC_0',  'MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_MODIFIER', 'RRW_PLOT_BC_METRO_CULTURE_0_REQUIREMENTS'),
  ('RRW_METRO_CULTURE_BC_1',  'MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_MODIFIER', 'RRW_PLOT_BC_METRO_CULTURE_1_REQUIREMENTS'),
  ('RRW_METRO_CULTURE_BC_2',  'MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_MODIFIER', 'RRW_PLOT_BC_METRO_CULTURE_2_REQUIREMENTS'),
  ('RRW_METRO_CULTURE_BC_3',  'MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_MODIFIER', 'RRW_PLOT_BC_METRO_CULTURE_3_REQUIREMENTS'),
  ('RRW_METRO_CULTURE_BC_4',  'MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_MODIFIER', 'RRW_PLOT_BC_METRO_CULTURE_4_REQUIREMENTS'),
  ('RRW_METRO_CULTURE_BC_5',  'MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_MODIFIER', 'RRW_PLOT_BC_METRO_CULTURE_5_REQUIREMENTS'),
  ('RRW_METRO_CULTURE_BC_6',  'MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_MODIFIER', 'RRW_PLOT_BC_METRO_CULTURE_6_REQUIREMENTS'),
  ('RRW_METRO_CULTURE_BC_7',  'MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_MODIFIER', 'RRW_PLOT_BC_METRO_CULTURE_7_REQUIREMENTS');

insert or replace into ModifierArguments
  (ModifierId,                Name,          Value)
values
  ('RRW_METRO_SCIENCE_BC_0',  'YieldType',   'YIELD_SCIENCE'),
  ('RRW_METRO_SCIENCE_BC_0',  'Amount',      1),
  ('RRW_METRO_SCIENCE_BC_1',  'YieldType',   'YIELD_SCIENCE'),
  ('RRW_METRO_SCIENCE_BC_1',  'Amount',      2),
  ('RRW_METRO_SCIENCE_BC_2',  'YieldType',   'YIELD_SCIENCE'),
  ('RRW_METRO_SCIENCE_BC_2',  'Amount',      4),
  ('RRW_METRO_SCIENCE_BC_3',  'YieldType',   'YIELD_SCIENCE'),
  ('RRW_METRO_SCIENCE_BC_3',  'Amount',      8),
  ('RRW_METRO_SCIENCE_BC_4',  'YieldType',   'YIELD_SCIENCE'),
  ('RRW_METRO_SCIENCE_BC_4',  'Amount',      16),
  ('RRW_METRO_SCIENCE_BC_5',  'YieldType',   'YIELD_SCIENCE'),
  ('RRW_METRO_SCIENCE_BC_5',  'Amount',      32),
  ('RRW_METRO_SCIENCE_BC_6',  'YieldType',   'YIELD_SCIENCE'),
  ('RRW_METRO_SCIENCE_BC_6',  'Amount',      64),
  ('RRW_METRO_SCIENCE_BC_7',  'YieldType',   'YIELD_SCIENCE'),
  ('RRW_METRO_SCIENCE_BC_7',  'Amount',      128),
  ('RRW_METRO_CULTURE_BC_0',  'YieldType',   'YIELD_CULTURE'),
  ('RRW_METRO_CULTURE_BC_0',  'Amount',      1),
  ('RRW_METRO_CULTURE_BC_1',  'YieldType',   'YIELD_CULTURE'),
  ('RRW_METRO_CULTURE_BC_1',  'Amount',      2),
  ('RRW_METRO_CULTURE_BC_2',  'YieldType',   'YIELD_CULTURE'),
  ('RRW_METRO_CULTURE_BC_2',  'Amount',      4),
  ('RRW_METRO_CULTURE_BC_3',  'YieldType',   'YIELD_CULTURE'),
  ('RRW_METRO_CULTURE_BC_3',  'Amount',      8),
  ('RRW_METRO_CULTURE_BC_4',  'YieldType',   'YIELD_CULTURE'),
  ('RRW_METRO_CULTURE_BC_4',  'Amount',      16),
  ('RRW_METRO_CULTURE_BC_5',  'YieldType',   'YIELD_CULTURE'),
  ('RRW_METRO_CULTURE_BC_5',  'Amount',      32),
  ('RRW_METRO_CULTURE_BC_6',  'YieldType',   'YIELD_CULTURE'),
  ('RRW_METRO_CULTURE_BC_6',  'Amount',      64),
  ('RRW_METRO_CULTURE_BC_7',  'YieldType',   'YIELD_CULTURE'),
  ('RRW_METRO_CULTURE_BC_7',  'Amount',      128);


-- ===========================================================================
-- B. 国内商路额外获得本城作为国际目的地时的产出
-- ===========================================================================
-- 移植 Horse/UpdateDataBase/DL_Civilizations.sql:29-60。
--
-- 与 Horse 的差异与选型理由（任务书要求写清楚）：
--   Horse 把 23 条修饰符挂在 DistrictModifiers 上，用「玩家是罗马」做 requirement，
--   所以产出天然按「该城拥有哪些区域」累加 —— 修饰符只存在于真实存在的区域上。
--
--   我们改挂 BUILDING_RRW_RANK_URBS。单挂建筑会丢掉那个天然的按区域累加：
--   一座没有学院的都会也会吃到 +1 科技。因此**每条修饰符必须补一个
--   「本城拥有该区域」的 OwnerRequirementSetId**，把 Horse 原本由挂载点提供的
--   过滤显式写回来。补上之后两种写法在产出口径上等价。
--
--   选「挂建筑 + 区域 requirement」而不是「挂区域 + 都会 requirement」的理由：
--     1) 作用域正确性：挂建筑时修饰符只存在于罗马的 <=4 座都会上；
--        挂区域时它存在于全世界每一座拥有该区域的城市上，靠 requirement 兜。
--     2) 性能红线（spec §6.1「开销来自被求值的 Modifier 行数」）：
--        挂建筑 = 23 行 x <=4 城 = <=92 行；
--        挂区域 = 23 种 x 全世界所有城市的对应区域实例，量级大一到两个数量级。
--     3) 可行性已在实库核过：BUILDING_SUKIENNICE 用 BuildingModifiers 挂了 10 条
--        同类型修饰符，MODIFIER_SINGLE_CITY_ADJUST_TRADE_ROUTE_YIELD_TO_OTHERS
--        是 COLLECTION_OWNER 的单城作用域类型，挂建筑成立。
--
-- Domestic = 1 把效果限定在国内商路（spec §2.3 口径第 1 条）；
-- 「以本城为终点」由 EFFECT_ADJUST_TRADE_ROUTE_YIELD_TO_OTHERS 的语义天然保证
-- （它调整的是「别人开到我这里来的商路」的产出）。
--
-- 注意 Amount 要 cast 成整数：District_TradeRouteYields.YieldChangeAsInternationalDestination
-- 是 REAL 列（实库里全是 1.0 / 3.0 这样的整值），不 cast 会把 '3.0' 写进 ModifierArguments。
--
-- TODO(T2)：本段 select 自 District_TradeRouteYields，跑在 LoadOrder 20000。
--   在此之后才往这张表插行的 mod（HD 子模组、JNR 之类）不会被吃到。
--   Horse 有同样的问题。若将来发现漏区域，把这一整段移到 Database/Last.sql（LoadOrder 200000）。
--   Last.sql 不归 T2 所有，故未擅自移动。

-- ###########################################################################
-- 只按**基础区域**生成，跳过「替代了一个同样有这条产出的基础区域」的专属区域（0.2.21）
-- ###########################################################################
-- 实机：拉到罗马的国内商路前期拿到 3 瓶科技，预期只有学院那 1 瓶。
-- 这张表里学院一类有三行：DISTRICT_CAMPUS / DISTRICT_SEOWON（朝鲜）/ DISTRICT_OBSERVATORY（玛雅），
-- 各 +1 科技。三条修饰符的 requirement 分别是「本城拥有 <该区域>」，定义都没错，
-- 但 **REQUIREMENT_CITY_HAS_DISTRICT 把专属区域与它替代的基础区域视为同一种** ——
-- 罗马有学院，三条就同时成立，1 + 1 + 1 = 3，与实测吻合。
-- 其它区域同理：商业中心 3 份（+ SUGUBA / SUK_FLOATINGMARKET）、港口 3 份、
-- 军营 / 工业区 / 剧院广场各 3 份、圣地 2 份（+ LAVRA）。
--
-- 原版国际商路的算法本来就是「目的地的每个区域按它自己那一行给一次」，一个学院只给一次。
-- 所以这里保留基础区域那一行，专属区域的行在其基础区域**也有同一产出**时跳过；
-- 基础区域没有这条产出的专属区域（将来别的 mod 可能加）照旧保留，不会丢。
-- 罗马的城市不会拥有别国的专属区域；万一首都是占来的城，基础区域的 requirement
-- 按上面的归一同样认得它的专属区域，产出也不会丢。
--
insert or replace into BuildingModifiers (BuildingType, ModifierId)
select 'BUILDING_RRW_RANK_URBS',
       'RRW_METRO_INTL_DEST_' || DistrictType || '_' || YieldType
from District_TradeRouteYields t
where t.YieldChangeAsInternationalDestination != 0
  and not exists (select 1 from DistrictReplaces r
                  join District_TradeRouteYields b on b.DistrictType = r.ReplacesDistrictType
                                                  and b.YieldType = t.YieldType
                                                  and b.YieldChangeAsInternationalDestination != 0
                  where r.CivUniqueDistrictType = t.DistrictType);

insert or replace into Modifiers (ModifierId, ModifierType, OwnerRequirementSetId)
select 'RRW_METRO_INTL_DEST_' || DistrictType || '_' || YieldType,
       'MODIFIER_SINGLE_CITY_ADJUST_TRADE_ROUTE_YIELD_TO_OTHERS',
       'RRW_CITY_HAS_' || DistrictType || '_REQUIREMENTS'
from District_TradeRouteYields t
where t.YieldChangeAsInternationalDestination != 0
  and not exists (select 1 from DistrictReplaces r
                  join District_TradeRouteYields b on b.DistrictType = r.ReplacesDistrictType
                                                  and b.YieldType = t.YieldType
                                                  and b.YieldChangeAsInternationalDestination != 0
                  where r.CivUniqueDistrictType = t.DistrictType);

insert or replace into ModifierArguments (ModifierId, Name, Value)
select 'RRW_METRO_INTL_DEST_' || DistrictType || '_' || YieldType, 'YieldType', YieldType
from District_TradeRouteYields t
where t.YieldChangeAsInternationalDestination != 0
  and not exists (select 1 from DistrictReplaces r
                  join District_TradeRouteYields b on b.DistrictType = r.ReplacesDistrictType
                                                  and b.YieldType = t.YieldType
                                                  and b.YieldChangeAsInternationalDestination != 0
                  where r.CivUniqueDistrictType = t.DistrictType);

insert or replace into ModifierArguments (ModifierId, Name, Value)
select 'RRW_METRO_INTL_DEST_' || DistrictType || '_' || YieldType, 'Amount',
       cast(YieldChangeAsInternationalDestination as integer)
from District_TradeRouteYields t
where t.YieldChangeAsInternationalDestination != 0
  and not exists (select 1 from DistrictReplaces r
                  join District_TradeRouteYields b on b.DistrictType = r.ReplacesDistrictType
                                                  and b.YieldType = t.YieldType
                                                  and b.YieldChangeAsInternationalDestination != 0
                  where r.CivUniqueDistrictType = t.DistrictType);

insert or replace into ModifierArguments (ModifierId, Name, Value)
select 'RRW_METRO_INTL_DEST_' || DistrictType || '_' || YieldType, 'Domestic', 1
from District_TradeRouteYields t
where t.YieldChangeAsInternationalDestination != 0
  and not exists (select 1 from DistrictReplaces r
                  join District_TradeRouteYields b on b.DistrictType = r.ReplacesDistrictType
                                                  and b.YieldType = t.YieldType
                                                  and b.YieldChangeAsInternationalDestination != 0
                  where r.CivUniqueDistrictType = t.DistrictType);

-- 「本城拥有该区域」requirement。distinct：同一区域可能有多条产出行。
insert or ignore into Requirements (RequirementId, RequirementType)
select distinct 'RRW_REQUIRES_CITY_HAS_' || DistrictType, 'REQUIREMENT_CITY_HAS_DISTRICT'
from District_TradeRouteYields t
where t.YieldChangeAsInternationalDestination != 0
  and not exists (select 1 from DistrictReplaces r
                  join District_TradeRouteYields b on b.DistrictType = r.ReplacesDistrictType
                                                  and b.YieldType = t.YieldType
                                                  and b.YieldChangeAsInternationalDestination != 0
                  where r.CivUniqueDistrictType = t.DistrictType);

insert or ignore into RequirementArguments (RequirementId, Name, Value)
select distinct 'RRW_REQUIRES_CITY_HAS_' || DistrictType, 'DistrictType', DistrictType
from District_TradeRouteYields t
where t.YieldChangeAsInternationalDestination != 0
  and not exists (select 1 from DistrictReplaces r
                  join District_TradeRouteYields b on b.DistrictType = r.ReplacesDistrictType
                                                  and b.YieldType = t.YieldType
                                                  and b.YieldChangeAsInternationalDestination != 0
                  where r.CivUniqueDistrictType = t.DistrictType);

insert or ignore into RequirementSets (RequirementSetId, RequirementSetType)
select distinct 'RRW_CITY_HAS_' || DistrictType || '_REQUIREMENTS', 'REQUIREMENTSET_TEST_ALL'
from District_TradeRouteYields t
where t.YieldChangeAsInternationalDestination != 0
  and not exists (select 1 from DistrictReplaces r
                  join District_TradeRouteYields b on b.DistrictType = r.ReplacesDistrictType
                                                  and b.YieldType = t.YieldType
                                                  and b.YieldChangeAsInternationalDestination != 0
                  where r.CivUniqueDistrictType = t.DistrictType);

insert or ignore into RequirementSetRequirements (RequirementSetId, RequirementId)
select distinct 'RRW_CITY_HAS_' || DistrictType || '_REQUIREMENTS', 'RRW_REQUIRES_CITY_HAS_' || DistrictType
from District_TradeRouteYields t
where t.YieldChangeAsInternationalDestination != 0
  and not exists (select 1 from DistrictReplaces r
                  join District_TradeRouteYields b on b.DistrictType = r.ReplacesDistrictType
                                                  and b.YieldType = t.YieldType
                                                  and b.YieldChangeAsInternationalDestination != 0
                  where r.CivUniqueDistrictType = t.DistrictType);
