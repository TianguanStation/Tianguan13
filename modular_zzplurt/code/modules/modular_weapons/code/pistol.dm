// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md
//Pistol as in anything that is compact and fired one handed
/obj/item/gun/ballistic/revolver/protector_revolver
	fire_delay = 4 //Remove this if the upstream ever bothers to address it.

/obj/item/gun/ballistic/automatic/pistol/m1911/gold
	name = "Gold-Trimmed M1911"
	desc = "A classic .460 ceres handgun with a small magazine capacity. Now much more expensive for those antique collectors!"
	icon = 'modular_skyrat/modules/modular_weapons/icons/obj/company_and_or_faction_based/romulus_technology/pistol.dmi'
	icon_state = "m1911"

/obj/item/gun/ballistic/automatic/pistol/m1911/gold/give_manufacturer_examine()
	AddElement(/datum/element/manufacturer_examine, COMPANY_NANOTRASEN)

/obj/item/gun/ballistic/automatic/pistol/m45a5
	name = "M45A5 \"Goliath\" Heavy Service Pistol"
	desc = "A large-frame, semi-automatic sidearm chambered in .460 Rowland, the M45A5 \"Goliath\" is built for sheer stopping power. \
		Its reinforced construction and high-pressure recoil system give it a profile reminiscent of old Desert Eagle-pattern pistols, delivering \
		immense force at the cost of heavy recoil and limited practicality. Reliable and brutally effective, it excels at close-range to mid-range \
		engagements where power matters more than finesse."
	icon = 'modular_skyrat/modules/modular_weapons/icons/obj/company_and_or_faction_based/romulus_technology/pistol.dmi'
	icon_state = "m45a5"
	w_class = WEIGHT_CLASS_NORMAL
	accepted_magazine_type = /obj/item/ammo_box/magazine/m45a5
	can_suppress = FALSE
	special_mags = TRUE
	recoil = 2.5
	fire_delay = 1 SECONDS
	force = 10
	fire_sound = 'modular_skyrat/modules/modular_weapons/sounds/pistol_heavy.ogg'

/obj/item/gun/ballistic/automatic/pistol/m45a5/give_manufacturer_examine()
	AddElement(/datum/element/manufacturer_examine, COMPANY_ROMTECH)

/obj/item/gun/ballistic/automatic/pistol/m45a5/examine(mob/user)
	. = ..()
	. += span_notice(LANG("obj.b663717df67087e6", null))

/obj/item/gun/ballistic/automatic/pistol/m45a5/examine_more(mob/user)
	. = ..()

	. += LANG("obj.f29cce4459e56f21", null)

	return .

/obj/item/gun/ballistic/automatic/pistol/viceroy
	name = "\improper NTX-12 \"Viceroy\" Executive Pistol"
	desc = "A premium sidearm issued exclusively to high-ranking Nanotrasen executives, \
		the NTX-12 \"Viceroy\" is designed for both personal defense and quiet authority, \
		the Viceroy combines compact ergonomics with reinforced internal systems capable of \
		handling its unusually powerful round. Chambered in 9x19mm. Its angular slide \
		and dense barrel assembly reflect its purpose: controlled, decisive force in the hands \
		of those who command it. A polished polymer grip with embedded smart-sensor nodes ensures \
		user-specific recoil compensation, making it both secure and effortless to wield."
	icon = 'modular_zzplurt/icons/obj/guns/48x32_nt_guns.dmi'
	icon_state = "viceroy"
	w_class = WEIGHT_CLASS_NORMAL
	accepted_magazine_type = /obj/item/ammo_box/magazine/viceroy
	can_suppress = FALSE
	recoil = 0.25
	fire_delay = 0.2 // fuck if I know if this changes anything.
	fire_sound = 'modular_skyrat/modules/modular_weapons/sounds/pistol_light.ogg'
	rack_sound = 'sound/items/weapons/gun/pistol/rack.ogg'
	lock_back_sound = 'sound/items/weapons/gun/pistol/slide_lock.ogg'
	bolt_drop_sound = 'sound/items/weapons/gun/pistol/slide_drop.ogg'

/obj/item/gun/ballistic/automatic/pistol/viceroy/give_manufacturer_examine()
	AddElement(/datum/element/manufacturer_examine, COMPANY_NANOTRASEN)

/obj/item/gun/ballistic/automatic/pistol/viceroy/examine(mob/user)
	. = ..()
	. += span_notice(LANG("obj.b663717df67087e6", null))

/obj/item/gun/ballistic/automatic/pistol/viceroy/examine_more(mob/user)
	. = ..()

	. += LANG("obj.c65eced1e80408eb", null)

	return .
