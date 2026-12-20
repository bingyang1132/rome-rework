-- 罗马重做：罗马共同体 —— 通知类型定义
-- 归属任务：T4（UI 三处），spec §4.4(3)「必做」。
-- criteria = Expansion2，LoadOrder 20000。
--
-- 照抄源：mayaRework 的 Data/MayaRework_LongCount_Civilizations.sql 的 Types + Notifications
-- 两段（NOTIFICATION_MRLC_NEW_POINTS）。
--
-- 类型名已裁定为 NOTIFICATION_ROME_RANK_AVAILABLE（spec §4.4(3)）。三者必须一致：
--   * 类型名                NOTIFICATION_ROME_RANK_AVAILABLE
--   * 文本 tag              LOC_NOTIFICATION_ROME_RANK_AVAILABLE_MESSAGE / _SUMMARY（Texts/Texts.sql 已落地）
--   * 图标名                ICON_NOTIFICATION_ROME_RANK_AVAILABLE（Icons/Icons.xml 已注册；
--                           引擎自己拼 "ICON_" 前缀，Lua 里没有任何地方能指定通知图标）
--
-- 发送侧在 **Gameplay/RRW_Ranks.lua 的 SendQuotaNotification**（挂在回合开始的
-- RefreshQuotaWatch 上，靠 RRW_LAST_COLONIA_QUOTA / RRW_LAST_METRO_QUOTA 两个玩家
-- property 做沿变检测）。它会先用 GameInfo.Types[...] 探测本文件这一行在不在，
-- 探不到就静默跳过 —— 所以这两行必须存在，否则通知全程不出现且不报错。
-- UI 侧（RomeRank_LaunchButton.lua）**不再发一遍**，会重复弹。

insert or ignore into Types
    (Type,                                  Kind)
values
    ('NOTIFICATION_ROME_RANK_AVAILABLE',    'KIND_NOTIFICATION');

-- 列名与 Notifications 表的实际 schema 逐列对齐（已用 DebugGameplay.sqlite 核过：
-- NotificationType / Message / Summary / SeverityType / ExpiresEndOfTurn /
-- ExpiresEndOfNextTurn / SubType / AutoNotify / GroupType / Icon / AutoActivate /
-- VisibleInUI / ShowIconSinglePlayer）。
--
-- **ExpiresEndOfTurn = 0 是硬要求**（spec §4.4(3)）：名额没用掉，通知就不该在回合
-- 结束时消失。玛雅那行写的是 1，这里**故意不照抄**。
--
-- Message 填上是兜底：发送侧用 ParameterTypes.MESSAGE / SUMMARY 传的文本会覆盖它，
-- 但万一 ParameterTypes 在某个 context 下缺失（Gameplay 侧那段有 `if ParameterTypes ~= nil`
-- 的守卫，走空表分支），通知栏至少还有一行可读的标题而不是空白。
-- Summary 留 NULL：它带 {1_TierName} / {2_Amount} 两个参数，没有参数时会显示成字面
-- 花括号，不如不显示。
insert or replace into Notifications
    (NotificationType,                      Message,                                            Summary,    SeverityType,   ExpiresEndOfTurn,   AutoNotify, AutoActivate)
values
    ('NOTIFICATION_ROME_RANK_AVAILABLE',    'LOC_NOTIFICATION_ROME_RANK_AVAILABLE_MESSAGE',     null,       'MID',          0,                  0,          0);


-- ---------------------------------------------------------------------------
-- 罗马法（0.3.0）：「可以颁布一部法律」
-- ---------------------------------------------------------------------------
-- 发送侧在 Gameplay/RRW_Leges.lua（SendLawNotification），同样先探 GameInfo.Types。
-- 点开它由 UI/Custom/RRW_LegesPopup.lua 监听 Events.NotificationActivated，
-- 按通知类型的 hash 认出来，打开颁布弹窗；颁布后由弹窗 Dismiss 掉。
-- ExpiresEndOfTurn = 0：不自动消失。Notifications 表没有「阻塞结束回合」的列，
-- 不写 BlockingType 一类东西，就是不阻塞。
-- 图标 ICON_NOTIFICATION_ROME_LAW_AVAILABLE 在 Icons/Icons.xml（暂借月桂那一格）。
insert or ignore into Types
    (Type,                                  Kind)
values
    ('NOTIFICATION_ROME_LAW_AVAILABLE',     'KIND_NOTIFICATION');

insert or replace into Notifications
    (NotificationType,                      Message,                                            Summary,                                            SeverityType,   ExpiresEndOfTurn,   AutoNotify, AutoActivate)
values
    ('NOTIFICATION_ROME_LAW_AVAILABLE',     'LOC_NOTIFICATION_ROME_LAW_AVAILABLE_MESSAGE',      'LOC_NOTIFICATION_ROME_LAW_AVAILABLE_SUMMARY',      'MID',          0,                  0,          0);
