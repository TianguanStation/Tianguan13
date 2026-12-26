// 天关：第一届绘画接龙奖品（娃娃 + 时装）与「蓝红球」系列服装（墨镜 / 鞋 / 外套）
//
// 归属（按素材说明）：
//   · AP娃娃 / 露琪亚卍解时装  → ckey 专属 lv19874900（获奖者 小度）
//   · 文艺娃娃 / sage娃娃      → ckey 专属 wytbqn（获奖者 文艺）
//   · 蓝红球系列墨镜 / 鞋 / 外套 → 赞助者专属（donator_only）
//
// 私人限定用 private_ckey_lock 标记，避免 sponsor_loadout_items 的赞助者解锁把 ckeywhitelist 清空
// （同蓝红球召唤信标的做法）。

#define TIANGUAN_PAINT_PLUSH_ICON 'modular_tianguan/modules/sponsor_loadout_items/icons/plushies.dmi'
#define TIANGUAN_FASHION_WORN 'modular_tianguan/modules/sponsor_loadout_items/icons/clothing_worn.dmi'
#define TIANGUAN_FASHION_ICON 'modular_tianguan/modules/sponsor_loadout_items/icons/clothing_items.dmi'

// ——— 娃娃 ———

/obj/item/toy/plush/tianguan/ap
	name = "AP娃娃"
	desc = "第一届绘画接龙第二名奖品！获奖者—小度（奖励其一）［绘兔专定］"
	icon = TIANGUAN_PAINT_PLUSH_ICON
	icon_state = "plushie_ap"

/obj/item/toy/plush/tianguan/wenyi
	name = "文艺娃娃"
	desc = "第一届绘画接龙第一名奖品！获奖者—文艺（奖励其一）［绘兔专定］"
	icon = TIANGUAN_PAINT_PLUSH_ICON
	icon_state = "plushie_wenyi"

/obj/item/toy/plush/tianguan/sage
	name = "sage娃娃"
	desc = "第一届绘画接龙第一名奖品！获奖者—文艺（奖励其二）［绘兔专定］"
	icon = TIANGUAN_PAINT_PLUSH_ICON
	icon_state = "plushie_sage"

// ——— 服装 ———

/obj/item/clothing/suit/bankai_suit
	name = "露琪亚卍解时装"
	desc = "第一届绘画接龙第二名奖品！获奖者—小度（奖励其二）［绘兔专定］"
	icon = TIANGUAN_FASHION_ICON
	icon_state = "bankai_suit"
	worn_icon = TIANGUAN_FASHION_WORN
	worn_icon_state = "bankai_suit"
	body_parts_covered = CHEST | GROIN | LEGS | ARMS

/obj/item/clothing/glasses/lhq_glasses
	name = "蓝红球系列墨镜"
	desc = "太空知名奢侈品，高定服装品牌［天关世家］出品。此墨镜为天关高定系列—蓝红球墨镜。由知名服装设计师【绘兔】设计。"
	icon = TIANGUAN_FASHION_ICON
	icon_state = "lhq_glasses"
	inhand_icon_state = "sunglasses"
	worn_icon = TIANGUAN_FASHION_WORN
	worn_icon_state = "lhq_glasses"

/obj/item/clothing/shoes/lhq_shoes
	name = "蓝红球系列鞋"
	desc = "太空知名奢侈品，高定服装品牌［天关世家］出品。此鞋为天关高定系列—蓝红球鞋。由知名服装设计师【绘兔】设计。"
	icon = TIANGUAN_FASHION_ICON
	icon_state = "lhq_shoes"
	worn_icon = TIANGUAN_FASHION_WORN
	worn_icon_state = "lhq_shoes"

/obj/item/clothing/suit/lhq_coat
	name = "蓝红球系列外套"
	desc = "太空知名奢侈品，高定服装品牌［天关世家］出品。此外套为天关高定系列—蓝红球外套。由知名服装设计师【绘兔】设计。"
	icon = TIANGUAN_FASHION_ICON
	icon_state = "lhq_coat"
	worn_icon = TIANGUAN_FASHION_WORN
	worn_icon_state = "lhq_coat"
	body_parts_covered = CHEST | GROIN | ARMS

#undef TIANGUAN_PAINT_PLUSH_ICON
#undef TIANGUAN_FASHION_WORN
#undef TIANGUAN_FASHION_ICON

// ——— 配装条目 ———

/datum/loadout_item/toys/plush/ap
	name = "AP娃娃"
	item_path = /obj/item/toy/plush/tianguan/ap
	ckeywhitelist = list("lv19874900", "apchan")
	private_ckey_lock = TRUE

/datum/loadout_item/toys/plush/wenyi
	name = "文艺娃娃"
	item_path = /obj/item/toy/plush/tianguan/wenyi
	ckeywhitelist = list("wytbqn")
	private_ckey_lock = TRUE

/datum/loadout_item/toys/plush/sage
	name = "sage娃娃"
	item_path = /obj/item/toy/plush/tianguan/sage
	ckeywhitelist = list("wytbqn")
	private_ckey_lock = TRUE

/datum/loadout_item/suit/bankai_suit
	name = "露琪亚卍解时装"
	item_path = /obj/item/clothing/suit/bankai_suit
	ckeywhitelist = list("lv19874900")
	private_ckey_lock = TRUE

/datum/loadout_item/glasses/lhq_glasses
	name = "蓝红球系列墨镜"
	item_path = /obj/item/clothing/glasses/lhq_glasses
	donator_only = TRUE

/datum/loadout_item/shoes/lhq_shoes
	name = "蓝红球系列鞋"
	item_path = /obj/item/clothing/shoes/lhq_shoes
	donator_only = TRUE

/datum/loadout_item/suit/lhq_coat
	name = "蓝红球系列外套"
	item_path = /obj/item/clothing/suit/lhq_coat
	donator_only = TRUE
