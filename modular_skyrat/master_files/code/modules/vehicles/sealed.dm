// ZH EDIT - I18N CODEMOD - 玩家可见字符串已改写为 LANG()；请勿手改 key，见 modular_zh/modules/i18n/readme.md
/obj/vehicle/sealed/mob_try_enter(mob/rider)
	if(!istype(rider))
		return FALSE
#ifdef DMRUN
	var/mob_scale = isliving(rider) ? dmrun_mob_scale(rider) : dmrun_effective_scale(rider)
	if(HAS_TRAIT(rider, TRAIT_OVERSIZED))
		mob_scale = max(mob_scale, 2.0)
	if(mob_scale > dmrun_effective_scale(src) * 1.6)
		to_chat(rider, span_warning(LANG("obj.313f0031a1f3e683", null)))
		return FALSE
#else
	if(HAS_TRAIT(rider, TRAIT_OVERSIZED))
		to_chat(rider, span_warning(LANG("obj.313f0031a1f3e683", null)))
		return FALSE
#endif

	return ..()
