# 战斗 BGM

管理员可在「趣味」类别使用「设置战斗BGM」，为仍可战斗的单位指定一首曲目。选择「无（移除）」可停播并移除配置。

- 拳脚、近战武器、弹道和投掷物在实际造成伤害后通知攻击者。单位本身受到实际伤害也会触发，耐力伤害不触发。
- 音源和听众须在同一地图层。15 格内音量随距离衰减，进入范围会从当前进度接上，离开范围会停止。多个音源覆盖同一听众时，只播放最近仍在播放的曲目。
- 战斗模式开启期间循环。关闭战斗模式或脱战 10 秒后停止，死亡立即停止。

模块使用声音子系统分配的独占频道。曲目表在 code/battle_music.dm，可加入仓库允许分发的音频。

## 上游文件接线

COMSIG_MOB_DEALT_COMBAT_DAMAGE 在伤害结算后发给攻击者。接线分别位于 code/_onclick/item_attack.dm、code/modules/mob/living/living_defense.dm、code/modules/mob/living/carbon/human/_species.dm 和 modular_skyrat/modules/xenos_skyrat_redo/code/human_defense.dm。受伤方使用现有的 COMSIG_MOB_AFTER_APPLY_DAMAGE。
