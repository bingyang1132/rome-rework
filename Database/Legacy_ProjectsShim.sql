-- 罗马重做：罗马共同体 —— 旧存档兼容垫片：已删除的四个罗马项目
-- criteria = Expansion2，LoadOrder 20000。
--
-- 0.3.0起，四个罗马独有项目（元老院确立 / 罗马竞技会 / 凯旋仪式 / 百年祭）
-- 整体删除，由罗马法（Database/Leges.sql）取代。玩法代码、界面、文本、百科、图标全部删掉了。
--
-- **本文件只是旧存档兼容垫片**：0.2.x 的存档里可能引用这些类型（项目做到一半、
-- 「罗马」城里放着门槛旗标建筑、玩家身上挂着项目完成时的修饰符）。定义一行都不留的话，
-- 读档时这些引用会落空。所以只留最小的隐藏定义：
--   * Types 行；
--   * Projects 行：UnlocksFromEffect = 1 且没有任何效果去解锁它 -> 永远不出现在生产栏；
--     没有 PrereqCivic -> 不出现在市政树；CivilopediaPageExcludes -> 不出现在百科；
--     Name / ShortName 直接写类型名本身，不带任何文本 tag；
--   * 四栋门槛旗标建筑：InternalOnly，不挂任何修饰符（旧存档里可能还留在城里，
--     Gameplay/RRW_Leges.lua 读档后摘掉一次）；
--   * 两条完成修饰符的**定义**（不再挂到任何项目上）：旧存档里做完元老院 / 凯旋仪式的玩家
--     身上记着它们的 id，定义留着读档才不落空。它们是一次性修饰符，不会再生效第二次。
-- 不要往这里加任何东西；也不要删：删了旧存档可能读不进来。

insert or ignore into Types
  (Type,                                Kind)
values
  ('PROJECT_RRW_SENATUS',               'KIND_PROJECT'),
  ('PROJECT_RRW_LUDI_ROMANI',           'KIND_PROJECT'),
  ('PROJECT_RRW_TRIUMPHUS',             'KIND_PROJECT'),
  ('PROJECT_RRW_LUDI_SAECULARES',       'KIND_PROJECT'),
  ('BUILDING_RRW_PROJ_SENATUS',         'KIND_BUILDING'),
  ('BUILDING_RRW_PROJ_LUDI_ROMANI',     'KIND_BUILDING'),
  ('BUILDING_RRW_PROJ_TRIUMPHUS',       'KIND_BUILDING'),
  ('BUILDING_RRW_PROJ_LUDI_SAECULARES', 'KIND_BUILDING');

insert or replace into Buildings
  (BuildingType,                        Name,                                 Cost, InternalOnly, MustPurchase)
values
  ('BUILDING_RRW_PROJ_SENATUS',         'BUILDING_RRW_PROJ_SENATUS',          0,    1,            0),
  ('BUILDING_RRW_PROJ_LUDI_ROMANI',     'BUILDING_RRW_PROJ_LUDI_ROMANI',      0,    1,            0),
  ('BUILDING_RRW_PROJ_TRIUMPHUS',       'BUILDING_RRW_PROJ_TRIUMPHUS',        0,    1,            0),
  ('BUILDING_RRW_PROJ_LUDI_SAECULARES', 'BUILDING_RRW_PROJ_LUDI_SAECULARES',  0,    1,            0);

insert or replace into Projects
  (ProjectType,                    Name,                            ShortName,                       Cost, MaxPlayerInstances, UnlocksFromEffect)
values
  ('PROJECT_RRW_SENATUS',          'PROJECT_RRW_SENATUS',           'PROJECT_RRW_SENATUS',           1,    1,                  1),
  ('PROJECT_RRW_LUDI_ROMANI',      'PROJECT_RRW_LUDI_ROMANI',       'PROJECT_RRW_LUDI_ROMANI',       1,    1,                  1),
  ('PROJECT_RRW_TRIUMPHUS',        'PROJECT_RRW_TRIUMPHUS',         'PROJECT_RRW_TRIUMPHUS',         1,    1,                  1),
  ('PROJECT_RRW_LUDI_SAECULARES',  'PROJECT_RRW_LUDI_SAECULARES',   'PROJECT_RRW_LUDI_SAECULARES',   1,    1,                  1);

-- 原版百科的「奇观 -> 项目」分组是 select ... from Projects 自动生成的，有一行就有一页。
insert or ignore into CivilopediaPageExcludes
  (SectionId,  PageId)
values
  ('WONDERS',  'PROJECT_RRW_SENATUS'),
  ('WONDERS',  'PROJECT_RRW_LUDI_ROMANI'),
  ('WONDERS',  'PROJECT_RRW_TRIUMPHUS'),
  ('WONDERS',  'PROJECT_RRW_LUDI_SAECULARES');

insert or replace into Modifiers
  (ModifierId,                         ModifierType,                                      RunOnce, Permanent)
values
  ('RRW_SENATUS_GRANT_GOVERNOR_TITLE', 'MODIFIER_PLAYER_ADJUST_GOVERNOR_POINTS',          1,       1),
  ('RRW_TRIUMPHUS_LEVEL_UP_UNITS',     'MODIFIER_PLAYER_UNITS_ADJUST_GRANT_EXPERIENCE',   1,       1);

insert or replace into ModifierArguments
  (ModifierId,                         Name,      Value)
values
  ('RRW_SENATUS_GRANT_GOVERNOR_TITLE', 'Delta',   '1'),
  ('RRW_TRIUMPHUS_LEVEL_UP_UNITS',     'Amount',  '-1');
