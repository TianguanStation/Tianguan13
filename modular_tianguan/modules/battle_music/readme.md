# 战斗 BGM（battle_music）

管理员可以给任意一个 mob 指定一首战斗曲目。被指定的单位**造成伤害**或**受到伤害**时，
以它为中心播放 15 格范围的 3D 声音；开启战斗模式时会循环，脱战 10 秒后停止。

## 用法

管理面板 → **Fun / 趣味** → **设置战斗BGM**

- 选单位 → 选曲目
- 选「无（移除）」等于摘掉；已有曲目会先摘再换

## 触发条件（都以“真的掉血”为准）

| 来源 | 判定方式 |
|---|---|
| 空手打人 | 目标收到**本单位**的 `COMSIG_ATOM_ATTACK_HAND` → 3 分秒内真掉血才触发；帮助意图（拥抱、摇醒）不产生伤害，不会响 |
| 拿武器打人 | 目标收到**本单位**的 `COMSIG_ATOM_ATTACKBY` → 同样等真实伤害确认 |
| 开枪 | `COMSIG_PROJECTILE_FIRER_BEFORE_FIRE` 拿到子弹 → 监听该子弹的命中信号；朝地板开枪、子弹随后打中人也算 |
| 投掷 | 盯住**被丢出去的物品**的 `COMSIG_MOVABLE_IMPACT_ZONE`，确认投掷者是自己 + 未格挡 + `throwforce > 0` |
| 挨打 | 自己收到 `COMSIG_MOB_APPLY_DAMAGE` 且伤害 > 0 |

第三方打伤你点过的目标、丢无伤害物品砸人、攻击被完全格挡，都不会触发。

## 听者与播放

- **范围**：以单位为圆心的 15 格 3D 声源，音量从 100 线性降到 5
- **跨层**：不同 z 层按额外 10 格计算距离（同 x/y 的另一层约为 1/3 音量），不会满音量串层
- **衔接**：走进范围用 `sound.offset` 从当前进度接上，走出去立刻断
- **多音源**：同一名听众只播放离他最近的 BGM 音源，两个单位范围重叠时不会叠成两首歌
- **频道**：每个组件实例用 `SSsounds.reserve_sound_channel_for_datum(src)` 独占一个频道，qdel 时释放，不与血矿工的 Boss 音乐互踩
- **停止**：最后一次战斗事件后 10 秒；死亡立刻停；死亡后打尸体不会重新触发
- **战斗模式**：`combat_mode` 开启时循环并把计时器对齐到当前这一轮；关闭后 10 秒停

## 添加曲目

曲目列表在 `battle_music.dm` 顶部的 `GLOBAL_LIST_INIT(battle_music_tracks, ...)`：

```dm
"显示名" = 'sound/music/boss/xxx.ogg',
```

- 音频放 `sound/music/boss/`，文件名用英文/数字
- 只添加**你有权使用**的音频（仓库默认 CC BY-SA 3.0 素材；第三方商业音乐不要提交）
- 改完重新编译

## 依赖

- `/tg/` DCS 信号（`COMSIG_MOB_CLICKON`、`COMSIG_ATOM_ATTACKBY`、`COMSIG_MOB_APPLY_DAMAGE`、`COMSIG_PROJECTILE_FIRER_BEFORE_FIRE`、`COMSIG_MOVABLE_IMPACT_ZONE`、`COMSIG_COMBAT_MODE_TOGGLED` 等）
- `SSsounds.get_sound_length()`、`SSsounds.reserve_sound_channel_for_datum()`
- 现代管理框架（`ADMIN_VERB` / `VERB_ARG_TYPED` / `tgui_input_list`）

## 文件

- `code/battle_music.dm`：组件 `/datum/component/battle_music` + 管理动词「设置战斗BGM」
