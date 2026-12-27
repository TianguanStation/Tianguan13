// GUIDE_BROWSER - 天关模块：玩家偏好条目（ESC → 游戏偏好设置 → UI 分类）
//
// 语义：默认开启（TRUE）；savefile_key 换新键，避免旧存档里「默认关闭」时期写入的 0 盖掉新默认。
// 语义续：默认开启（TRUE），与老天关（PR #29 原行为）一致：每名玩家左上角默认有「指南浏览器」按钮，
// 并在每回合保留；取消勾选后立即收起，仍可通过 OOC 栏「指南浏览器」或指南窗口顶部按钮打开/钉选。

/datum/preference/toggle/tianguan_guide_button
	category = PREFERENCE_CATEGORY_GAME_PREFERENCES
	savefile_key = "tianguan_guide_hud_visible"
	savefile_identifier = PREFERENCE_PLAYER
	default_value = TRUE

/datum/preference/toggle/tianguan_guide_button/apply_to_client_updated(client/client, value)
	if(!client?.ckey)
		return
	GLOB.tianguan_guide_round_hidden -= client.ckey
	GLOB.tianguan_guide_round_forced -= client.ckey
	SStianguan_guide_browser?.ensure_guide_action(client.persistent_client)
