-- 罗马重做：罗马共同体 —— 自定义表定义
-- 归属任务：T0（骨架）。后续任务只往这些表里填数据，不要改 DDL 而不通知其他任务。
-- criteria = Expansion2，LoadOrder 12001（建表必须早于一切引用）。
-- 对应 localization-plan §6.2 与 spec §8.1。

-- ---------------------------------------------------------------------------
-- 1) （已删除）建筑等级表 RRW_BuildingTiers
--    唯一的消费者是已删除的「罗马竞技会」项目，0.3.0随项目一起删掉。
--    编号保留，免得下面各节的引用（「第 2 节」之类）全部错位。
-- ---------------------------------------------------------------------------

-- ---------------------------------------------------------------------------
-- 2) 城市等级静态定义表
--    运行时状态走 city property RRW_CITY_RANK + 虚拟建筑（权威来源是建筑）；
--    这里只放静态定义：等级名、消耗的名额类型、解锁条件。
--    QuotaType 取值：
--      'NONE'        无名额限制（自治市）
--      'COLONIA'     消耗特许市名额
--      'METROPOLIS'  消耗都会名额
--      'CAPITAL'     不消耗名额，但只能是首都且唯一（罗马）
--    继承制：晋升到高等级时，低等级占用的名额一并保留（spec §3.2）。
--    BuildingType 列指向 T1 将要创建的虚拟建筑；T0 阶段这些建筑还不存在，
--    本表不设外键，所以不会有 Invalid Reference。
-- ---------------------------------------------------------------------------
create table if not exists RRW_CityRanks (
    RankType        text    not null primary key,
    Level           int     not null,
    NameTag         text    not null,
    DescriptionTag  text    not null,
    QuotaType       text    not null default 'NONE',
    BuildingType    text,
    UnlockCondition text
);

insert or replace into RRW_CityRanks
  (RankType,      Level,  NameTag,                            DescriptionTag,                            QuotaType,      BuildingType,                        UnlockCondition)
values
  ('MUNICIPIUM',  1,      'LOC_ROME_TIER_MUNICIPIUM_NAME',    'LOC_ROME_TIER_MUNICIPIUM_DESCRIPTION',    'NONE',         'BUILDING_RRW_RANK_MUNICIPIUM',      'AUTO_ON_CITY_OWNED'),
  ('COLONIA',     2,      'LOC_ROME_TIER_COLONIA_NAME',       'LOC_ROME_TIER_COLONIA_DESCRIPTION',       'COLONIA',      'BUILDING_RRW_RANK_COLONIA',         'MANUAL_QUOTA'),
  ('METROPOLIS',  3,      'LOC_ROME_TIER_METROPOLIS_NAME',    'LOC_ROME_TIER_METROPOLIS_DESCRIPTION',    'METROPOLIS',   'BUILDING_RRW_RANK_METROPOLIS',      'MANUAL_QUOTA'),
  ('URBS',        4,      'LOC_ROME_TIER_URBS_NAME',          'LOC_ROME_TIER_URBS_DESCRIPTION',          'CAPITAL',      'BUILDING_RRW_RANK_URBS',            'AUTO_ON_CAPITAL');

-- ---------------------------------------------------------------------------
-- 3) 都会名额与政体层级的对应表（spec §3.1 / §8.1）
--    GovernmentTier = GameInfo.GovernmentTiers[gov.Tier].Sorting，1..4；酋邦无 Tier 记 0。
--    绝不能绑具体市政（spec §3.1 点名的实现陷阱，验收第 3 条专查）。
--    特许市名额是 ceil(城市总数 / 2)，纯计算，不入表。
-- ---------------------------------------------------------------------------
create table if not exists RRW_MetropolisQuota (
    GovernmentTier  int     not null primary key,
    Quota           int     not null
);

insert or replace into RRW_MetropolisQuota
  (GovernmentTier, Quota)
values
  (0,              1),   -- 开局（酋邦）
  (1,              2),   -- Tier1（政治哲学）
  (2,              3),   -- Tier2
  (3,              4),   -- Tier3
  (4,              5);   -- Tier4

-- ---------------------------------------------------------------------------
-- 4) 全局参数
--    自研二进制折叠的位数上限（localization-plan §5.5）。
--    7 => 8 条位修饰符（Amount = 1/2/4/8/16/32/64/128，即 1..128），覆盖 0-255%。
--    这是我们自己的参数行，绝不要碰 HD 的 HD_BINARY_COMPRESS_MAX_EXP。
-- ---------------------------------------------------------------------------
insert or replace into GlobalParameters
  (Name,                              Value)
values
  ('RRW_BINARY_COMPRESS_MAX_EXP',     7);

-- ---------------------------------------------------------------------------
-- 5) 罗马法（Leges V1，版本 0.3.0）
--    数据在 Database/Leges.sql @ 20000，运行时在 Gameplay/RRW_Leges.lua，
--    弹窗在 UI/Custom/RRW_LegesPopup.*，总览面板的五块铜表读同一张表。
--
--    RRW_LawStages：颁布时刻。Stage 0 = 铜表，1..4 = 首次达到政体 Tier1..Tier4。
--      TriggerType 'CIVIC'    —— 解锁 TriggerCivic 这个市政
--                  'GOV_TIER' —— 玩家 property RRW_MAX_GOV_TIER >= TriggerTier
--                                （记的是「曾经达到的最高层级」，切回低阶政体不回退）
--    RRW_Laws：每个时刻两部法律，Slot 1 / 2。**AI 固定颁布 Slot 1**。
--      SeatCount / SeatBuilding：需要玩家指定城市的法律（新罗马 1 座、四帝共治 2 座），
--      被指定的城市获得 SeatBuilding（一栋挂着罗马同款系数修饰符的虚拟建筑）。
--      效果本身按 LawType 写在 Lua 里；**第四阶换一组候选 = 改 Leges.sql 里 Stage 4
--      的两行 + 在 RRW_Leges.lua 里补上新 LawType 的效果分支**，框架不用动。
-- ---------------------------------------------------------------------------
create table if not exists RRW_LawStages (
    Stage           int     not null primary key,
    NameTag         text    not null,
    LatinTag        text    not null,
    TriggerType     text    not null,
    TriggerCivic    text,
    TriggerTier     int,
    ConditionTag    text    not null
);

create table if not exists RRW_Laws (
    LawType         text    not null primary key,
    Stage           int     not null,
    Slot            int     not null,
    NameTag         text    not null,
    LatinTag        text    not null,
    YearTag         text    not null,
    EffectTag       text    not null,
    RuleTag         text    not null,
    HistoryTag      text    not null,
    Icon            text    not null,
    SeatCount       int     not null default 0,
    SeatBuilding    text
);
