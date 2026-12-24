// Blacklist is an EXACT type match (not ispath), so every guard variant must be listed explicitly
// so crafting recipes that ask for /obj/item/clothing/glasses/hud/security cannot consume them
// (e.g. executive/captain HUDsunglasses being consumed instead of a plain security HUD).
#define GUARD_HUDSUNGLASSES_BLACKLIST list( \
	/obj/item/clothing/glasses/hud/security/sunglasses/guard, \
	/obj/item/clothing/glasses/hud/security/sunglasses/guard/blueshield, \
	/obj/item/clothing/glasses/hud/security/sunglasses/guard/command, \
	/obj/item/clothing/glasses/hud/security/sunglasses/guard/customs, \
	/obj/item/clothing/glasses/hud/security/sunglasses/guard/engineering, \
	/obj/item/clothing/glasses/hud/security/sunglasses/guard/medical, \
	/obj/item/clothing/glasses/hud/security/sunglasses/guard/science, \
	/obj/item/clothing/glasses/hud/security/sunglasses/guard/service, \
	/obj/item/clothing/glasses/hud/security/sunglasses/guard/silly, \
)

/datum/crafting_recipe/hudsunguardmed
	blacklist = GUARD_HUDSUNGLASSES_BLACKLIST

/datum/crafting_recipe/hudsunguardsci
	blacklist = GUARD_HUDSUNGLASSES_BLACKLIST

/datum/crafting_recipe/hudsunguardengi
	blacklist = GUARD_HUDSUNGLASSES_BLACKLIST

/datum/crafting_recipe/hudsunguardsrv
	blacklist = GUARD_HUDSUNGLASSES_BLACKLIST

/datum/crafting_recipe/hudsunguardcargo
	blacklist = GUARD_HUDSUNGLASSES_BLACKLIST

/datum/crafting_recipe/hudsunguardsilly
	blacklist = GUARD_HUDSUNGLASSES_BLACKLIST

/datum/crafting_recipe/hudsunsec
	blacklist = GUARD_HUDSUNGLASSES_BLACKLIST

#undef GUARD_HUDSUNGLASSES_BLACKLIST
