/// 生产服漏翻日志（2026-11-03 ~ 11-05，16 局）里几类**整类**缺口的回归门禁，全部按运行期真实形态喂真目录：
///   ① 归一表冲突：`MOD control unit` / `\improper MOD control unit` 译文只差一个空格就被判歧义、两条都删；
///   ② 只剩字符串的「区域名 + 其余」合成名（空气警报负载里的通风口名）；
///   ③ 「数量/已译名 + 短语」前缀（订单清单 `1 Suit Storage Unit`、`食盐 large hypovial`）；
///   ④ 列表记号与多行拼接（指挥部状态摘要的站点特质、站点目标）；
///   ⑤ 空括号尾巴与纯数字前缀的实例名（身份卡、全息芯片）。
/// 每条都配反例，证明规则没有把普通句子劈开。locale 不是 zh-Hans 时跳过（见 i18n_zh_catalog_ready）。
/datum/unit_test/i18n_prod_misses
	var/saved_locale

/datum/unit_test/i18n_prod_misses/Destroy()
	if(!isnull(saved_locale))
		GLOB.i18n_server_locale = saved_locale
	return ..()

/datum/unit_test/i18n_prod_misses/Run()
	saved_locale = GLOB.i18n_server_locale
	if(!i18n_zh_catalog_ready())
		return
	GLOB.i18n_server_locale = LANGUAGE_LOCALE_ZH_HANS
	var/locale = LANGUAGE_LOCALE_ZH_HANS

	// Randomized names compose only at the display boundary.
	var/obj/item/toy/balloon/color_balloon = allocate(/obj/item/toy/balloon)
	color_balloon.current_color = "red"
	color_balloon.update_name()
	TEST_ASSERT_EQUAL(color_balloon.name, "red balloon", "Balloon combinations must retain their canonical inputs.")
	TEST_ASSERT_EQUAL(color_balloon.lang_localize_name_for_display(color_balloon.name), "红色气球", "Balloon colors must be localized as part of the displayed name.")
	ADD_TRAIT(color_balloon, TRAIT_WAS_RENAMED, TRAIT_SOURCE_UNIT_TESTS)
	TEST_ASSERT_EQUAL(color_balloon.lang_localize_name_for_display(color_balloon.name), "red balloon", "A deliberate player rename bypasses the generated display label.")

	var/obj/machinery/computer/slot_machine/slots = allocate(/obj/machinery/computer/slot_machine)
	slots.slot_name_adjective = "Turbo"
	slots.slot_name_noun = "Strike"
	slots.name = "Turbo Strike"
	TEST_ASSERT_EQUAL(slots.lang_localize_name_for_display(slots.name), "劲速制胜", "A generated slot machine name must localize both parts.")
	TEST_ASSERT_EQUAL(slots.name, "Turbo Strike", "Display lookup cannot alter the slot machine's canonical name.")

	var/obj/item/assembly/relic/relic = allocate(/obj/item/assembly/relic)
	relic.name = "ramshackle contraption"
	TEST_ASSERT_EQUAL(relic.lang_localize_name_for_display(relic.name), "摇摇欲坠的奇械", "A relic's generated name must localize both parts.")
	TEST_ASSERT_EQUAL(lang_taste_label("starchy sugar"), "带淀粉味的糖", "Taste components use the scoped dictionary before they are joined.")

	// Production round 1332: check the real type table used by examine and spawn search.
	var/obj/item/magazine = allocate(/obj/item/ammo_box/magazine/security/rocket)
	var/localized_magazine = magazine.lang_localize_desc_for_display(magazine.desc)
	TEST_ASSERT(findtext(localized_magazine, "纳米传讯") && !findtext(localized_magazine, "magazine"), "The full inherited description should be localized: [localized_magazine]")
	TEST_ASSERT(findtext(localized_magazine, "弹射"), "The child magazine must keep its own description")
	TEST_ASSERT(findtext(magazine.desc, "Nanotrasen"), "Displaying a description must preserve the original")
	var/cheer_desc = lang_type_display_text(/obj/item/clothing/under/costume/ba_cheerleader, lang_type_desc_keys())
	TEST_ASSERT(findtext(cheer_desc, "纳米传讯") && findtext(cheer_desc, "フレーフレー"), "The uniform should keep its printed Japanese slogan")
	TEST_ASSERT_EQUAL(lang_reverse_phrase_tgui("Destructive Plant Biomatter Scan"), "破坏性植物生物质扫描", "Experiment tag must resolve through the TGUI payload path")
	var/datum/experiment/ordnance/gaseous/plasma/experiment = new
	var/list/progress = experiment.check_progress()
	TEST_ASSERT_EQUAL(progress[1][2], "你必须使用 NT Frontier 应用发表一篇关于等离子体气体弹壳的论文。", "Experiment progress must include the translated experiment name")
	qdel(experiment)
	var/list/disposal_pipes = GLOB.disposal_pipe_recipes["Disposal Pipes"]
	var/datum/pipe_info/disposal/pipe = disposal_pipes[1]
	TEST_ASSERT_EQUAL(pipe.display_name(bent = TRUE), "弯管", "Pipe dispenser must localize the bent variant")
	TEST_ASSERT_EQUAL(pipe.name, "Pipe", "Recipe identity must survive display lookup")

	var/datum/candidate_poll/poll = new("Borer", "Poll question", 30 SECONDS)
	TEST_ASSERT_EQUAL(poll.response_messages[POLL_RESPONSE_SIGNUP], "你已报名担任皮质钻虫！稍后将随机选出一名候选人。", "Localize the response before substituting the role")
	TEST_ASSERT_EQUAL(poll.role, "Borer", "Ghost role preference keys must remain canonical")
	qdel(poll)

	// ① 运行期名字带 \improper 标记字节，只能落到归一表；两条同英文来源的译文只差空白。
	var/mod_name = "\improper MOD control unit"
	var/localized_mod = lang_reverse_text(mod_name)
	TEST_ASSERT(lang_contains_cjk(localized_mod), "归一表冲突（译文只差空白）不应让 MOD control unit 整条回落英文：[localized_mod]")
	TEST_ASSERT(lang_contains_cjk(lang_reverse_text("MOD Control Unit")), "大小写变体同样应落到归一表")

	// ② 区域名 + 其余（只剩字符串）。从本局地图里挑一个能翻、名字是多词的区域。
	var/area/sample_area
	var/localized_area
	for(var/area/candidate as anything in GLOB.areas)
		var/candidate_name = format_text(candidate.name)
		if(!findtext(candidate_name, " ") || findtext(candidate_name, "'"))
			continue
		var/candidate_localized = candidate.lang_localize_name_for_display(candidate.name)
		if(!lang_contains_cjk(candidate_localized))
			continue
		sample_area = candidate
		localized_area = candidate_localized
		break
	if(sample_area)
		var/area_name = format_text(sample_area.name)
		var/vent_name = "[area_name] 全色空气通风口 KULB2"
		var/localized_vent = lang_localize_chain(vent_name, locale, allow_template = TRUE)
		TEST_ASSERT_EQUAL(localized_vent, "[localized_area] 全色空气通风口 KULB2", "空气警报负载里的通风口名应翻区域前缀、保留已译类型名与 id")
		TEST_ASSERT_NULL(lang_reverse_area_prefixed("[area_name] zxqv quietly hums along", locale), "其余部分落不了地时不得把句子劈成半截")
	else
		TEST_NOTICE(src, "本局地图没有可翻的多词区域，跳过区域前缀断言")

	// ③ 前导数量 / 已译名。
	var/localized_order = lang_localize_chain("1 Suit Storage Unit", locale, allow_template = TRUE)
	TEST_ASSERT(findtext(localized_order, "1 ") == 1 && lang_contains_cjk(localized_order), "数量前缀 + 整串命中的短语应落地：[localized_order]")
	var/localized_delta = lang_localize_chain("+3 bluespace crystal", locale, allow_template = TRUE)
	TEST_ASSERT(findtext(localized_delta, "+3 ") == 1 && lang_contains_cjk(localized_delta), "增减前缀应落地：[localized_delta]")
	var/localized_vial = lang_localize_chain("食盐 large hypovial", locale, allow_template = TRUE)
	TEST_ASSERT(findtext(localized_vial, "食盐") == 1 && !findtext(localized_vial, "hypovial"), "已译前缀 + 英文基础名应补译基础名：[localized_vial]")
	TEST_ASSERT_NULL(lang_reverse_serial_prefixed("- zxqv bluespace crystal", locale), "不含数字也不含中文的前导记号不归本条管")

	// ④ 指挥部状态摘要：`<i>特质名</i> - 报告` 切块后的 ` - 报告`，以及 `\n` 拼接的站点目标。
	var/bullet = " - Due to good performance, we've provided your station with luxury escape pods."
	var/localized_bullet = lang_localize_chain(bullet, locale, allow_template = TRUE)
	TEST_ASSERT(lang_contains_cjk(localized_bullet) && !findtext(localized_bullet, "performance"), "列表记号后的整句应落地：[localized_bullet]")
	TEST_ASSERT_NULL(lang_reverse_edge_decorated("-18 zxqv crystal", locale), "负数不是列表记号")
	var/goal = list(
		"The station is located in a zone full of space debris.",
		"We have a prototype shielding system you must deploy to reduce collision-related accidents.",
		"",
		"You can order the satellites and control systems at cargo.",
	).Join("\n")
	var/localized_goal = lang_localize_chain(goal, locale, allow_template = TRUE)
	TEST_ASSERT(!findtext(localized_goal, "space debris") && !findtext(localized_goal, "satellites"), "多行拼接的站点目标应逐行落地：[localized_goal]")
	TEST_ASSERT_EQUAL(length(splittext(localized_goal, "\n")), 4, "逐行落地必须保留换行结构")

	// ⑤ 实例名：空括号尾巴（字符串）与纯数字前缀（atom 显示边界）。
	var/localized_card = lang_localize_chain("silver identification card ()", locale, allow_template = TRUE)
	TEST_ASSERT(lang_contains_cjk(localized_card) && copytext(localized_card, -3) == " ()", "空括号尾巴应翻前半段、保留括号：[localized_card]")
	var/obj/item/holochip/chip = allocate(/obj/item/holochip, null, 500)
	var/localized_chip = chip.lang_localize_name_for_display(chip.name)
	TEST_ASSERT(findtext(localized_chip, "500 ") == 1 && !findtext(localized_chip, "holochip"), "全息芯片名应翻基础名、保留金额：[localized_chip]")

	// 储物袋放入消息：中文模板不得再引用英文介词槽（in/on）。
	var/put_message = LANG("datum.686a163dc1f81437", list("zxqv thing", "in", "zxqv bag"))
	TEST_ASSERT(!findtext(put_message, " in"), "放入消息不应夹带英文介词：[put_message]")

	// 发薪日：bank_card_talk 的事件名实参。
	var/payday = LANG("datum.4cd20f13fbb84ab3", list("Payday", 5, "cr"))
	TEST_ASSERT(!findtext(payday, "Payday"), "发薪事件名应翻译：[payday]")

	// 2026-11-17 SPLURT production: dynamic labels must translate at display time.
	var/list/production_samples = list(
		"Donator only",
		"Tier 1 Donator only",
		"20 melee hits",
		"1.7 shots",
		"Set intent to Help",
		"Tarkon Budget",
		"Interlink Cryogenics",
	)
	for(var/sample in production_samples)
		var/translated = lang_fallback_apply(sample)
		TEST_ASSERT(lang_contains_cjk(translated) && translated != sample, "Production display label must translate: [sample] -> [translated]")

	// Spawn assets use type paths without instantiating tens of thousands of atoms.
	var/atom/spawn_type = /obj/item/screwdriver
	var/canonical_name = spawn_type::name
	var/spawn_label = lang_type_display_text(spawn_type, lang_type_name_keys())
	TEST_ASSERT(lang_contains_cjk(spawn_label), "Spawn menu must get the Chinese name directly from the type table")
	TEST_ASSERT_EQUAL(spawn_type::name, canonical_name, "Localizing a spawn label must preserve its canonical name")
	var/obj/item/screwdriver/spawn_instance = allocate(spawn_type)
	TEST_ASSERT_EQUAL(lang_type_display_text(spawn_instance, lang_type_name_keys()), spawn_label, "Type and instance display lookups must agree")

	// Report fields remain identifiers in memory; only their rendered output changes.
	var/datum/station_trait/report_trait = allocate(/datum/station_trait/bountiful_bounties)
	var/report_name = report_trait.name
	var/report_message = report_trait.report_message
	var/report = report_trait.get_report()
	TEST_ASSERT(!findtext(report, "Bountiful bounties") && !findtext(report, "It seems collectors"), "Station trait report must translate both title and description: [report]")
	TEST_ASSERT_EQUAL(report_trait.name, report_name, "Station trait name must remain canonical")
	TEST_ASSERT_EQUAL(report_trait.report_message, report_message, "Station trait source report must remain canonical")

	// HUD icons can be requested by global atoms before ConfigLoaded sets the locale.
	GLOB.i18n_server_locale = null
	var/early_hud_icon = lang_hud_icon('icons/effects/parallax.dmi')
	GLOB.i18n_server_locale = LANGUAGE_LOCALE_ZH_HANS
	TEST_ASSERT_EQUAL(early_hud_icon, 'icons/effects/parallax.dmi', "Early HUD lookups must retain their source icon before locale initialization")

	TEST_ASSERT_NULL(lang_reverse_counted_label("advanced mode", locale), "Counted label lookup must not translate nonnumeric phrases")
	TEST_ASSERT_NULL(lang_reverse_counted_label("1 unknown weapon", locale), "Unlisted units must stay unchanged")
	TEST_ASSERT_NULL(lang_reverse_counted_label("1.7 shots", DEFAULT_UI_LOCALE), "English display must stay canonical")

	var/atom/movable/screen/buildmode/modeswitch/fill_button = allocate(/atom/movable/screen/buildmode/modeswitch, null, /datum/buildmode_mode/fill)
	TEST_ASSERT_EQUAL(fill_button.lang_localize_name_for_display(fill_button.name), "填充", "Buildmode should display Chinese hover labels")
	TEST_ASSERT_EQUAL(fill_button.name, "fill", "Buildmode keys must remain canonical for mode switching")

	// Scoped job titles, Intern/Off-Duty prefixes, and nested parentheses.
	TEST_ASSERT_EQUAL(lang_localize_job_title("Security Medic", locale), "安保医疗兵", "Scoped job title lookup must bypass identifier exclusion")
	TEST_ASSERT_EQUAL(lang_localize_job_title("Police Officer (Engineering)", locale), "警官 (工程部)", "Job title helper must translate nested department suffix")
	TEST_ASSERT(findtext(lang_localize_job_title("Intern Medical Doctor", locale), "医疗医生") > 0, "Intern prefix must compose with localized job title")
	TEST_ASSERT_EQUAL(lang_localize_job_title("Off-Duty Paramedic", locale), "休假中急救员（Paramedic）", "Off-Duty prefix must compose with localized job title")
	TEST_ASSERT_EQUAL(lang_reverse_composed_name("Zxqv (Intern Medical Doctor)", locale), "Zxqv ([lang_localize_job_title("Intern Medical Doctor", locale)])", "Composed name must translate Intern job title inside parens")
	TEST_ASSERT_EQUAL(lang_reverse_composed_name("Karl (Police Officer (Engineering))", locale), "卡尔 (警官 (工程部))", "Composed name must handle nested department parens")
	TEST_ASSERT_EQUAL(lang_reverse_composed_name("Zxqv (Police Officer (Engineering))", locale), "Zxqv (警官 (工程部))", "Composed name must preserve untranslated player name with nested department parens")
	TEST_ASSERT_EQUAL(lang_reverse_composed_name("vat-grown human", locale), "培养槽培育的人类", "vat-grown prefix must translate")
	TEST_ASSERT_EQUAL(lang_reverse_composed_name("decayed jumpsuit", locale), "腐坏的连身衣", "decayed prefix must translate")
	TEST_ASSERT_EQUAL(lang_reverse_composed_name("tattered jumpsuit", locale), "破烂的连身衣", "tattered prefix must translate")
	TEST_ASSERT_EQUAL(lang_reverse_composed_name("paper- 'SSV Dauntless Corporate Report'", locale), "纸张 -《SSV Dauntless Corporate Report》", "Bare paper- title must translate without The prefix")
	TEST_ASSERT_EQUAL(lang_reverse_composed_name("The paper- Zxqv employment contract", locale), "纸张 - Zxqv 的雇佣合同", "Employment contract template must match composed paper name")

	// Template anti-hijacking, <br> splitting, and multi-sentence exact match.
	var/br_record = "Patient's immune system responds violently to soy.<br>Patient demonstrates a low tolerance for alcohol. (Wimp)"
	var/br_loc = lang_localize_chain(br_record, locale, allow_template = TRUE)
	TEST_ASSERT(findtext(br_loc, "<br>"), "Line splitting on <br> must preserve the separator")
	TEST_ASSERT(findtext(br_loc, "患者对酒精耐受度极低。（酒量差）"), "<br> second segment must translate cleanly")
	TEST_ASSERT(!findtext(br_loc, "Patient demonstrates"), "No English tail should survive <br> translation")
	TEST_ASSERT_EQUAL(lang_localize_chain("The round is over! You are now visible to the living.", locale, allow_template = TRUE), "回合结束！你现在对生者可见。", "Exact sentence lookup must outrank generic templates")
	TEST_ASSERT_EQUAL(lang_localize_chain("goody case - purchased by Zxqv", locale, allow_template = TRUE), "零食礼盒 - 购买者：Zxqv", "Purchase template must compose catalog item and buyer")
	var/area/diner_area = get_area(run_loc_floor_bottom_left)
	var/saved_area_name = diner_area?.name
	if(diner_area)
		diner_area.name = "\improper The All-American Diner"
		lang_area_name_index_invalidate()
		TEST_ASSERT_EQUAL(lang_localize_chain("The All-American Diner airlock", locale, allow_template = TRUE), "全美餐厅 气闸", "Area-prefixed lookup must preserve leading The before stripping")
		diner_area.name = saved_area_name
		lang_area_name_index_invalidate()

	// Identity protection on display boundary, char_preview, virtualspeaker, and Title-Case arg fallback.
	var/had_next_page_id = GLOB.i18n_identity_names["Next Page"]
	GLOB.i18n_identity_names["Next Page"] = TRUE
	TEST_ASSERT_EQUAL(lang_localize_display_name("Next Page"), "Next Page", "Registered identity names must never be translated by display fallback")
	TEST_ASSERT_EQUAL(lang_localize_arg("Next Page"), "Next Page", "Registered identity names must never be translated as LANG args")
	if(!had_next_page_id)
		GLOB.i18n_identity_names -= "Next Page"
	var/atom/movable/screen/map_view/char_preview/preview = allocate(/atom/movable/screen/map_view/char_preview)
	preview.name = "Next Page"
	TEST_ASSERT_EQUAL(preview.lang_localize_name_for_display(preview.name), "Next Page", "char_preview must preserve identity names verbatim")
	var/mob/living/carbon/human/speaker_mob = allocate(/mob/living/carbon/human)
	var/had_speaker_id = GLOB.i18n_identity_names["Corsac"]
	speaker_mob.fully_replace_character_name(null, "Corsac")
	var/atom/movable/virtualspeaker/mob_vs = allocate(/atom/movable/virtualspeaker, null, speaker_mob)
	TEST_ASSERT_EQUAL(mob_vs.lang_localize_name_for_display("Corsac"), "Corsac", "Virtualspeaker wrapping a mob must leave character name intact")
	if(!had_speaker_id)
		GLOB.i18n_identity_names -= "Corsac"
	var/obj/item/stock_parts/power_store/cell/high/test_cell = allocate(/obj/item/stock_parts/power_store/cell/high)
	var/atom/movable/virtualspeaker/obj_vs = allocate(/atom/movable/virtualspeaker, null, test_cell)
	TEST_ASSERT(obj_vs.lang_localize_name_for_display("the [initial(test_cell.name)]") != "the [initial(test_cell.name)]", "Virtualspeaker wrapping a non-mob atom must localize display name")

	// Blood decals, dynamic descriptions, arg edge cases, materials, and miss filtering.
	var/obj/effect/decal/cleanable/blood/footprints/fp = allocate(/obj/effect/decal/cleanable/blood/footprints)
	TEST_ASSERT(fp.lang_localize_name_for_display(fp.name) != fp.name, "Footprints blood decal must localize without blood_string")
	var/obj/effect/decal/cleanable/blood/gibs/torso/torso_gibs = allocate(/obj/effect/decal/cleanable/blood/gibs/torso)
	TEST_ASSERT(torso_gibs.lang_localize_name_for_display(torso_gibs.name) != torso_gibs.name, "Torso gibs blood decal must localize")
	var/cell_desc_loc = test_cell.lang_localize_desc_for_display(test_cell.desc)
	TEST_ASSERT(findtext(cell_desc_loc, "额定值为") && !findtext(cell_desc_loc, "This one has a rating of"), "Power cell dynamic rating description must localize")
	var/obj/machinery/portable_atmospherics/canister/nitrogen/n2_can = allocate(/obj/machinery/portable_atmospherics/canister/nitrogen)
	var/can_desc_loc = n2_can.lang_localize_desc_for_display(n2_can.desc)
	TEST_ASSERT(findtext(can_desc_loc, "氮气"), "Gas canister description must localize dynamic gas name and description")
	var/obj/item/food/meat/slab/test_meat = allocate(/obj/item/food/meat/slab)
	var/meat_desc_loc = test_meat.lang_localize_desc_for_display("[initial(test_meat.desc)] It's been grilled.")
	TEST_ASSERT_EQUAL(meat_desc_loc, "一大块肉。 它被烤过。", "Appended grilled sentence on food description must localize")

	TEST_ASSERT_EQUAL(lang_localize_arg("20 melee hits"), "20 次近战攻击", "lang_localize_arg must resolve counted labels")
	TEST_ASSERT_EQUAL(lang_localize_arg("Micro-servo"), "微伺服", "Hyphenated Title-Case item names must resolve via lowercase fallback")
	TEST_ASSERT_EQUAL(lang_localize_arg("100 kJ"), "100 kJ", "Numeric energy values must bypass translation cleanly")
	TEST_ASSERT_EQUAL(lang_localize_arg("<img class='icon' src='pda.png'><b>1</b> <em><em>UnknownTag</em></em>"), "<img class='icon' src='pda.png'><b>1</b> <em><em>UnknownTag</em></em>", "Unbalanced wrapped_arg HTML must not be mis-stripped")
	TEST_ASSERT_EQUAL(lang_material("silver"), "白银", "Scoped material lookup must translate excluded material names")
	TEST_ASSERT(!lang_miss_value_candidate("cr"), "Currency suffix 'cr' must be ignored by miss logger")
	TEST_ASSERT(!lang_miss_value_candidate("null"), "Literal 'null' must be ignored by miss logger")
	TEST_ASSERT(!lang_miss_value_candidate(":h"), "Radio channel token must be ignored by miss logger")
	TEST_ASSERT(!lang_miss_value_candidate("ShiftF"), "Keybind chord token must be ignored by miss logger")
	TEST_ASSERT(lang_miss_value_candidate("Untranslated button"), "Genuine multi-word UI string must still pass miss filter")

	// Crusher trophies: every concrete subtype's effect_desc() and examine output must translate cleanly.
	var/mob/living/carbon/human/trophy_examiner = allocate(/mob/living/carbon/human)
	var/obj/item/crusher_trophy/watcher_wing/watcher_trophy = allocate(/obj/item/crusher_trophy/watcher_wing)
	var/watcher_examine = watcher_trophy.examine(trophy_examiner).Join("\n")
	TEST_ASSERT(findtext(watcher_examine, "附着在动能粉碎机上时，效果为：标记引爆会在 <b>0.5</b> 秒内阻止特定生物使用某些攻击。"), "Watcher wing examine must localize effect_desc(): [watcher_examine]")
	TEST_ASSERT(!findtext(watcher_examine, "mark detonation"), "Watcher wing examine must not leave English effect_desc(): [watcher_examine]")

	var/obj/item/kinetic_crusher/test_crusher = allocate(/obj/item/kinetic_crusher)
	watcher_trophy.forceMove(test_crusher)
	test_crusher.trophies += watcher_trophy
	var/crusher_examine = test_crusher.examine(trophy_examiner).Join("\n")
	TEST_ASSERT(findtext(crusher_examine, "它附带了守望者之翼，效果为：标记引爆会在 <b>0.5</b> 秒内阻止特定生物使用某些攻击。"), "Kinetic crusher examine must localize attached trophy name and effect_desc(): [crusher_examine]")

	var/obj/item/crusher_trophy/lobster_claw/lobster_trophy = allocate(/obj/item/crusher_trophy/lobster_claw)
	TEST_ASSERT_EQUAL(lobster_trophy.effect_desc(), "标记引爆会短暂震慑目标 1 秒", "Lobster claw effect_desc() must drop English plural slot cleanly")

	var/obj/item/crusher_trophy/retool_kit/sword_kit = allocate(/obj/item/crusher_trophy/retool_kit)
	sword_kit.forced_skin = /datum/atom_skin/crusher_skin/sword
	TEST_ASSERT_EQUAL(sword_kit.effect_desc(), "使粉碎机呈现剑的外观", "Retool kit effect_desc() must localize preview_name argument")
	TEST_ASSERT_EQUAL(lang_reverse_text("proto-kinetic sword"), "原型动能剑", "Crusher reskin new_name must translate")

	var/static/regex/ascii_word_re = regex(@"[A-Za-z]{2,}")
	for(var/trophy_path in subtypesof(/obj/item/crusher_trophy))
		if(trophy_path == /obj/item/crusher_trophy/retool_kit)
			continue
		var/obj/item/crusher_trophy/trophy_instance = allocate(trophy_path)
		var/effect_text = trophy_instance.effect_desc()
		var/plain_effect = lang_strip_html_tags(effect_text)
		TEST_ASSERT(lang_contains_cjk(plain_effect), "Crusher trophy [trophy_path] effect_desc() must translate: [effect_text]")
		TEST_ASSERT(!findtext(effect_text, "{") && !findtext(effect_text, "\\"), "Crusher trophy [trophy_path] effect_desc() must not leak raw placeholders or escapes: [effect_text]")
		TEST_ASSERT(!ascii_word_re.Find(plain_effect), "Crusher trophy [trophy_path] effect_desc() must not retain English words: [effect_text]")

	// Incremental catalog hot-reload: unchanged files are a no-op; missing or stale forward keys recover from disk.
	TEST_ASSERT_EQUAL(lang_hot_reload_catalogs(sync = TRUE), 0, "Unchanged catalogs must not re-decode on hot-reload")
	var/list/en_forward = GLOB.i18n_catalogs[I18N_CATALOG_FORWARD_BUCKET][DEFAULT_UI_LOCALE]
	var/list/zh_forward = GLOB.i18n_catalogs[I18N_CATALOG_FORWARD_BUCKET][locale]
	var/saved_watcher_en = en_forward["obj.88a8fb3f26ce3615"]
	var/saved_watcher_tpl = zh_forward["obj.88a8fb3f26ce3615"]
	var/saved_wrapper_tpl = zh_forward["obj.52fd13ba2570b10a"]
	en_forward -= "obj.88a8fb3f26ce3615"
	zh_forward -= "obj.88a8fb3f26ce3615"
	zh_forward["obj.52fd13ba2570b10a"] = "stale wrapper {0} {1}"
	var/list/reload_hashes = lang_hot_reload_file_hashes()
	reload_hashes -= "[STRING_DIRECTORY]/[I18N_SUBDIRECTORY]/[DEFAULT_UI_LOCALE]/obj.json"
	reload_hashes -= "[STRING_DIRECTORY]/[I18N_SUBDIRECTORY]/[locale]/obj.json"
	TEST_ASSERT_EQUAL(watcher_trophy.effect_desc(), "标记引爆会在 <b>0.5</b> 秒内阻止特定生物使用某些攻击", "lang_resolve miss must lazily hot-reload its namespace catalog")
	TEST_ASSERT_EQUAL(en_forward["obj.88a8fb3f26ce3615"], saved_watcher_en, "Lazy namespace hot-reload must restore missing English forward key")
	TEST_ASSERT_EQUAL(zh_forward["obj.88a8fb3f26ce3615"], saved_watcher_tpl, "Lazy namespace hot-reload must restore missing zh-Hans forward key")
	TEST_ASSERT_EQUAL(zh_forward["obj.52fd13ba2570b10a"], saved_wrapper_tpl, "Hot-reload must also refresh updated existing templates in the same file")

	// Scoped locale-only table (_state_words.json) hot-reload.
	var/list/state_words_live = lang_state_words()
	state_words_live -= "mild"
	GLOB.i18n_catalogs[I18N_CATALOG_DIRECT_BUCKET][locale]["scoped:state_words"] -= "mild"
	reload_hashes -= "[STRING_DIRECTORY]/[I18N_SUBDIRECTORY]/[locale]/_state_words.json"
	TEST_ASSERT(lang_hot_reload_catalogs(sync = TRUE) >= 1, "Hot-reload must reload modified locale-only scoped files")
	TEST_ASSERT_EQUAL(lang_state_words()["mild"], "轻度", "Hot-reload must refresh scoped:state_words entries")

	// Wound scanner (simple + complex mode) and species bodypart labels.
	var/mob/living/carbon/human/wound_patient = allocate(/mob/living/carbon/human)
	var/obj/item/bodypart/patient_arm = wound_patient.get_bodypart(BODY_ZONE_L_ARM)
	var/datum/wound/burn/flesh/moderate/burn_wound = new
	burn_wound.apply_wound(patient_arm, silent = TRUE)
	var/burn_simple = burn_wound.get_simple_scanner_description()
	TEST_ASSERT(findtext(burn_simple, "检测到二度烧伤！"), "Simple wound scan must localize wound title: [burn_simple]")
	TEST_ASSERT(findtext(burn_simple, "风险：中等烧伤 / 无感染!"), "Simple wound scan must localize Risk label: [burn_simple]")
	TEST_ASSERT(findtext(burn_simple, "描述：患者皮肤烧伤"), "Simple wound scan must localize simple_desc: [burn_simple]")
	TEST_ASSERT(findtext(burn_simple, "<i>治疗指南：药膏和再生网能加速恢复"), "Simple wound scan must localize simple_treat_text: [burn_simple]")
	TEST_ASSERT(findtext(burn_simple, "<i>自制疗法：健康的茶会加速康复"), "Simple wound scan must localize homemade_treat_text: [burn_simple]")
	TEST_ASSERT(!findtext(burn_simple, "detected!") && !findtext(burn_simple, "Treatment Guide:") && !findtext(burn_simple, "Homemade Remedies:"), "Simple wound scan must not leave English labels: [burn_simple]")
	var/burn_complex = burn_wound.get_scanner_description()
	TEST_ASSERT(findtext(burn_complex, "类型：二度烧伤") && findtext(burn_complex, "严重程度：") && findtext(burn_complex, "描述：") && findtext(burn_complex, "推荐治疗："), "Complex wound scan must localize all labels: [burn_complex]")
	TEST_ASSERT(!findtext(burn_complex, "Type:") && !findtext(burn_complex, "Severity:") && !findtext(burn_complex, "Recommended Treatment:"), "Complex wound scan must not leave English labels: [burn_complex]")
	burn_wound.strikes_to_lose_limb = 0
	var/burn_sepsis = burn_wound.get_scanner_description()
	TEST_ASSERT(findtext(burn_sepsis, "类型：二度烧伤") && findtext(burn_sepsis, "感染等级：") && findtext(burn_sepsis, "脓毒坏死"), "Septic burn scan must localize completely: [burn_sepsis]")
	qdel(burn_wound)

	var/datum/wound/bruised/bruise_wound = new
	bruise_wound.apply_wound(patient_arm, silent = TRUE)
	var/bruise_simple = bruise_wound.get_simple_scanner_description()
	TEST_ASSERT(findtext(bruise_simple, "检测到淤青！") && findtext(bruise_simple, "患者皮肤出现淤青"), "Bruised wound scan must localize: [bruise_simple]")
	qdel(bruise_wound)

	var/obj/item/bodypart/arm/left/fly/fly_arm = allocate(/obj/item/bodypart/arm/left/fly)
	TEST_ASSERT_EQUAL(lang_reverse_text("[fly_arm.limb_id] [fly_arm.plaintext_zone]"), "蝇人左臂", "Canonical species limb name must localize cleanly")

	// 2026-12-28 production i18n_misses.log batch regression checks.
	// 1. TGUI panels (RPD, SpyUplink, Atmos reactionInfo, Shuttle, Orbit, Pricetag/Orders).
	TEST_ASSERT(lang_contains_cjk(LANG("manual.rpd_desc_bridge_pipe", null)), "RPD pipe description must translate")
	TEST_ASSERT(lang_contains_cjk(LANG("manual.spy_bounty_abduction", list("John"))), "SpyUplink bounty title must translate")
	TEST_ASSERT(lang_contains_cjk(LANG("manual.atmos_rf_bz_form_bz", list("10"))), "Atmos reaction factor must translate")
	TEST_ASSERT(lang_contains_cjk(LANG("manual.shuttle_dbg_transit_nowhere", null)), "Shuttle transit text must translate")
	TEST_ASSERT(lang_contains_cjk(LANG("manual.orbit_location", list("Bridge"))), "Orbit location text must translate")
	var/pricetag_sale = lang_localize_chain("Pricetag: Crate Sale", locale, allow_template = TRUE)
	TEST_ASSERT(lang_contains_cjk(pricetag_sale) && !findtext(pricetag_sale, "Pricetag:"), "Pricetag sale template must translate: [pricetag_sale]")

	// 2. NTOS apps, job alt titles, mapvote HUD, and radial labels.
	TEST_ASSERT_EQUAL(lang_reverse_text("NT Software Hub"), "NT 软件中心", "NTOS app name must resolve via global_reverse")
	TEST_ASSERT_EQUAL(lang_reverse_text("Plexagon Punch Clock"), "Plexagon 打卡钟", "NTOS app name must resolve via global_reverse")
	TEST_ASSERT(lang_contains_cjk(lang_reverse_text("Themeify")), "Themeify app name must translate")
	TEST_ASSERT_EQUAL(lang_localize_job_title("Junior Blueshield"), "见习蓝盾", "Junior Blueshield job title must translate")
	TEST_ASSERT_EQUAL(lang_localize_job_title("Astromechanic"), "宇航机械师", "Astromechanic job title must translate")
	TEST_ASSERT(lang_contains_cjk(lang_localize_job_title("Head Crystallomancer")), "Alt job title must translate")
	var/atom/movable/screen/mapvote_hud/vote_btn = allocate(/atom/movable/screen/mapvote_hud)
	TEST_ASSERT_EQUAL(vote_btn.lang_localize_name_for_display("vote"), "投票", "Map vote HUD button must translate")

	// 3. Compound dynamic names & fallback rules.
	TEST_ASSERT_EQUAL(lang_reverse_text("small ore vent"), "小型矿石喷口", "Ore vent size prefix must translate")
	TEST_ASSERT_EQUAL(lang_reverse_text("stabilized light-pink extract"), "稳定化浅粉提取物", "Crossbred slime extract must translate")
	var/cutlet_zh = lang_localize_chain("raw monkey meat cutlet", locale, allow_template = TRUE)
	TEST_ASSERT(lang_contains_cjk(cutlet_zh) && !findtext(cutlet_zh, "cutlet") && !findtext(cutlet_zh, "raw"), "Raw cutlet must translate: [cutlet_zh]")
	var/goliath_meat = lang_localize_chain("goliath's meat", locale, allow_template = TRUE)
	TEST_ASSERT(lang_contains_cjk(goliath_meat) && !findtext(goliath_meat, "goliath"), "Possessive mob meat must translate: [goliath_meat]")
	var/botanic_zh = lang_localize_chain("botanic tray (Carrots)", locale, allow_template = TRUE)
	TEST_ASSERT(lang_contains_cjk(botanic_zh) && !findtext(botanic_zh, "botanic tray"), "Botanic tray must translate: [botanic_zh]")
	var/frozen_zh = lang_localize_chain("frozen electrolyzer", locale, allow_template = TRUE)
	TEST_ASSERT(lang_contains_cjk(frozen_zh) && !findtext(frozen_zh, "frozen"), "Frozen prefix must translate: [frozen_zh]")
	var/sharpened_zh = lang_localize_chain("sharpened commander's sabre", locale, allow_template = TRUE)
	TEST_ASSERT(lang_contains_cjk(sharpened_zh) && !findtext(sharpened_zh, "sharpened"), "Sharpened possessive weapon must translate: [sharpened_zh]")
	var/shell_zh = lang_localize_chain("Empty AI Shell-217", locale, allow_template = TRUE)
	TEST_ASSERT(lang_contains_cjk(shell_zh) && findtext(shell_zh, "217") && !findtext(shell_zh, "Empty AI Shell"), "Empty AI Shell serial must translate: [shell_zh]")
	var/disguise_role = lang_localize_chain("Chloe Halford (as Captain)", locale, allow_template = TRUE)
	TEST_ASSERT(findtext(disguise_role, "Chloe Halford") && !findtext(disguise_role, "(as Captain)"), "Disguise role must translate: [disguise_role]")
	var/disguise_name = lang_localize_chain("Wumu (as Orange)", locale, allow_template = TRUE)
	TEST_ASSERT(findtext(disguise_name, "Orange") && !findtext(disguise_name, "橙子"), "Single-word disguise identity must not turn into fruit: [disguise_name]")
	var/vat_zh = lang_localize_chain("vat-grown a grey baby slime (123)", locale, allow_template = TRUE)
	TEST_ASSERT(lang_contains_cjk(vat_zh) && !findtext(vat_zh, "vat-grown"), "Vat-grown mob name must translate: [vat_zh]")
	var/stump_zh = lang_localize_chain("Eia Beail's left arm stump", locale, allow_template = TRUE)
	TEST_ASSERT(findtext(stump_zh, "Eia Beail") && lang_contains_cjk(stump_zh) && !findtext(stump_zh, "stump"), "Limb stump must translate: [stump_zh]")
	var/order_zh = lang_localize_chain("Lori's Mining Order", locale, allow_template = TRUE)
	TEST_ASSERT(findtext(order_zh, "Lori") && lang_contains_cjk(order_zh) && !findtext(order_zh, "Mining Order"), "Mining order template must translate: [order_zh]")
	var/reagent_axe = lang_localize_chain("copporcitite reagent axe", locale, allow_template = TRUE)
	TEST_ASSERT(lang_contains_cjk(reagent_axe) && !findtext(reagent_axe, "copporcitite"), "Material-prefixed item must translate: [reagent_axe]")

	// 4. Catalog translations & chat/action fixes.
	TEST_ASSERT(lang_contains_cjk(lang_reverse_text("Oxygen. The gas most life forms need to be able to survive. Also an oxidizer.")), "Canister gas desc must translate")
	TEST_ASSERT(lang_contains_cjk(lang_reverse_text("chases his tail!")), "Dog tail-chase emote must translate")
	TEST_ASSERT(lang_contains_cjk(lang_reverse_text("unleashes a chilling howl, calling for aid!")), "Wolf howl emote must translate")
	TEST_ASSERT(lang_contains_cjk(LANG("manual.blood_stained_prefix", list("nanite slurry"))), "Blood-stained prefix must translate")
	TEST_ASSERT(lang_contains_cjk(LANG("manual.pellet_hit_multi_limb", list(3, "target", "左臂"))), "Pellet hit limb must translate")

	// 5. Wave-2 prod misses: paradox clone & poll UI, dynamic names, Heretic V2, LogViewer skip, chat/actions.
	TEST_ASSERT_EQUAL(lang_reverse_text("Sign Up"), "报名", "Poll Sign Up button must translate")
	TEST_ASSERT_EQUAL(lang_reverse_text("Teleport"), "传送", "Poll Teleport button must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("clone of Jed Hill (Medical Doctor)", locale, allow_template = TRUE), "Jed Hill (医疗医生)的克隆体", "Paradox clone poll role must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("Jed Hill, the Medical Doctor", locale, allow_template = TRUE), "Jed Hill，医疗医生", "Paradox clone target name+job must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("Bojar Miasma, the Vain", locale, allow_template = TRUE), "Bojar Miasma, the Vain", "Non-job epithet after ', the ' must stay untouched")
	TEST_ASSERT_EQUAL(lang_localize_chain("Off-Duty Station Engineer", locale, allow_template = TRUE), "休假中站点工程师", "Off-Duty job title must translate in fallback/TGUI chain")
	TEST_ASSERT_EQUAL(lang_localize_chain("Empty AI Shell-155: ", locale, allow_template = TRUE), "空 AI 外壳-155: ", "Trailing-space colon AI shell status must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("XT-489 Default Shell-155: ", locale, allow_template = TRUE), "XT-489 默认外壳-155: ", "Deployed AI shell with trailing-space colon must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("emergency crate - Purchased by BVdevil Hall - #2384", locale, allow_template = TRUE), "紧急板条箱 - 购买者：BVdevil Hall - #2384", "Crate order serial must strip ' - #id' cleanly")
	TEST_ASSERT_EQUAL(lang_localize_chain("wt-550 magazine crate (regular) - #5306", locale, allow_template = TRUE), "WT-550 弹匣箱（常规） - #5306", "Order-numbered crate without buyer must translate")
	var/crystal_zh = lang_localize_chain("Masterwork Healium crystal", locale, allow_template = TRUE)
	TEST_ASSERT(lang_contains_cjk(crystal_zh) && !findtext(crystal_zh, "Masterwork") && !findtext(crystal_zh, "crystal"), "Crystallizer quality crystal must translate: [crystal_zh]")
	var/lit_zh = lang_localize_chain("lit flare", locale, allow_template = TRUE)
	TEST_ASSERT(lang_contains_cjk(lit_zh) && !findtext(lit_zh, "lit") && !findtext(lit_zh, "flare"), "Lit item prefix must translate: [lit_zh]")
	var/hollow_zh = lang_localize_chain("hollow bioscrambler anomaly", locale, allow_template = TRUE)
	TEST_ASSERT(lang_contains_cjk(hollow_zh) && !findtext(hollow_zh, "hollow"), "Hollow anomaly prefix must translate: [hollow_zh]")
	var/packed_zh = lang_localize_chain("opium-packed corn cob pipe", locale, allow_template = TRUE)
	TEST_ASSERT(lang_contains_cjk(packed_zh) && !findtext(packed_zh, "opium-packed"), "Reagent-packed pipe must translate: [packed_zh]")
	var/cake_zh = lang_localize_chain("small apple vegan cake", locale, allow_template = TRUE)
	TEST_ASSERT(lang_contains_cjk(cake_zh) && !findtext(cake_zh, "vegan cake"), "Custom food size+ingredient must translate: [cake_zh]")
	var/tree_stump_zh = lang_localize_chain("palm tree stump", locale, allow_template = TRUE)
	TEST_ASSERT(lang_contains_cjk(tree_stump_zh) && !findtext(tree_stump_zh, "stump"), "Tree stump suffix must translate: [tree_stump_zh]")
	TEST_ASSERT_EQUAL(lang_localize_display_name("Unregistered fax 9i9H1"), "未注册传真机 9i9H1", "Unregistered fax template must translate")
	TEST_ASSERT_EQUAL(lang_reverse_text("Hemoglobin Iced Tea"), "血红蛋白冰茶", "Hemoglobin Iced Tea must no longer be excluded from reverse lookup")
	TEST_ASSERT(GLOB.i18n_payload_skip_interfaces["LogViewer"], "LogViewer must be in payload_skip_interfaces")
	TEST_ASSERT(lang_contains_cjk(LANG("manual.heretic_roundend_acolyte_success", list("灰烬"))), "Heretic roundend key must translate")
	TEST_ASSERT(lang_contains_cjk(lang_reverse_text("Pre-Trial")), "Fax network label must translate")
	TEST_ASSERT(lang_contains_cjk(lang_reverse_text("upper body (left leg)")), "Taur bodypart label must translate")
	TEST_ASSERT_EQUAL(lang_zone("upper body (left leg)"), "上半身（左腿）", "Scoped taur zone must translate")
	TEST_ASSERT(lang_contains_cjk(LANG("manual.hallucination_itch_back", null)), "Hallucination itch prompt must translate")
	TEST_ASSERT(lang_contains_cjk(LANG("manual.hallucination_feel_woozy", null)), "Hallucination feel prompt must translate")

	// 6. Wave-3 prod misses: parenthesized job titles (leading space, nested parens, CJK Intern prefix),
	//    Orbit bracket mob names, dynamic meat/reagent/action/manual/clothing/crate/fillet/fantasy/list-input labels.
	TEST_ASSERT_EQUAL(lang_localize_chain(" (Chief Medical Officer)", locale, allow_template = TRUE), " (首席医疗官)", "Leading-space parenthesized job title must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain(" (Union Requisitions Officer)", locale, allow_template = TRUE), " (工会物资征调官)", "Leading-space Union Requisitions Officer must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain(" (Search and Rescue Technician)", locale, allow_template = TRUE), " (搜救技术员)", "Leading-space Search and Rescue Technician must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain(" (Special Operations Medic)", locale, allow_template = TRUE), " (特战医疗兵)", "Leading-space Special Operations Medic must translate")
	var/sec_spec_paren = lang_localize_chain(" (Security Specialist (Science))", locale, allow_template = TRUE)
	TEST_ASSERT(findtext(sec_spec_paren, " (") == 1 && !findtext(sec_spec_paren, "Security Specialist") && !findtext(sec_spec_paren, "Science"), "Nested parenthesized department job must translate: [sec_spec_paren]")
	TEST_ASSERT_EQUAL(lang_localize_chain(" (Intern Emergency Damage Control Technician)", locale, allow_template = TRUE), " (实习生紧急损管技术员)", "Leading-space Intern job title in parens must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain(" (实习生 Emergency Damage Control Technician)", locale, allow_template = TRUE), " (实习生紧急损管技术员)", "CJK-prefixed Intern job title in parens must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("(实习生 Security Officer (Medical))", locale, allow_template = TRUE), "(实习生安保官（医疗）)", "CJK-prefixed nested Security Officer (Medical) must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("(实习生 Special Operations Medic)", locale, allow_template = TRUE), "(实习生特战医疗兵)", "CJK-prefixed Special Operations Medic must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("(实习生 Security Officer (Engineering))", locale, allow_template = TRUE), "(实习生安保官（工程）)", "CJK-prefixed nested Security Officer (Engineering) must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("Konata Smo: Union Requisitions Officer", locale, allow_template = TRUE), "Konata Smo: 工会物资征调官", "Colon-separated Name: Job must translate job title")
	TEST_ASSERT_EQUAL(lang_localize_chain("Swift Cor: Intern Emergency Damage Control Technician", locale, allow_template = TRUE), "Swift Cor: 实习生紧急损管技术员", "Colon-separated Name: Intern Job must translate job title")

	// Orbit bracketed mob names.
	var/rat_orbit = lang_localize_chain("Shogun Miasma, the Vain \[feral regal rat (96)\]", locale, allow_template = TRUE)
	TEST_ASSERT(findtext(rat_orbit, "Shogun Miasma, the Vain \[") == 1 && findtext(rat_orbit, "(96)\]") && !findtext(rat_orbit, "regal rat"), "Orbit bracketed mob type must translate while keeping character title: [rat_orbit]")
	var/drone_orbit = lang_localize_chain("Kabu Weien \[Drone (CBOS-397)\]", locale, allow_template = TRUE)
	TEST_ASSERT(findtext(drone_orbit, "Kabu Weien \[") == 1 && findtext(drone_orbit, "(CBOS-397)\]") && !findtext(drone_orbit, "Drone"), "Orbit bracketed drone tag must translate: [drone_orbit]")

	// Mob meat, Natural alcohol reagents/bottles, maintenance pill bottles, fillets, manuals, actions, crates, clothing prefixes, fantasy coins.
	TEST_ASSERT_EQUAL(lang_localize_chain("Paul Drinkwater meat", locale, allow_template = TRUE), "Paul Drinkwater的肉", "Mob meat must preserve identity name and translate meat")
	TEST_ASSERT_EQUAL(lang_localize_chain("Karin Eku meat", locale, allow_template = TRUE), "Karin Eku的肉", "Second mob meat sample must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("Eat meat", locale, allow_template = TRUE), "Eat meat", "Ordinary non-identity phrase ending in meat must stay untouched")
	TEST_ASSERT_EQUAL(lang_localize_chain("Natural Plum wine", locale, allow_template = TRUE), "天然梅子酒", "Natural alcohol reagent prefix must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("Natural Plum wine bottle", locale, allow_template = TRUE), "天然梅子酒瓶", "Natural alcohol reagent bottle must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("bottle of lucky pills", locale, allow_template = TRUE), "一瓶幸运药丸", "Maintenance pill bottle must translate dynamically")
	TEST_ASSERT_EQUAL(lang_localize_chain("catfish fillet", locale, allow_template = TRUE), "鲶鱼片", "Fish fillet suffix must translate dynamically")
	TEST_ASSERT_EQUAL(lang_localize_chain("Use internal health analyzer", locale, allow_template = TRUE), "使用内置健康分析仪", "Organ Use action must translate")
	var/use_cns = lang_localize_chain("Use CNS skillchip connector implant", locale, allow_template = TRUE)
	TEST_ASSERT(findtext(use_cns, "使用") == 1 && !findtext(use_cns, "Use "), "Organ Use action with implant must translate: [use_cns]")
	TEST_ASSERT_EQUAL(lang_localize_chain("Open Traitor Information", locale, allow_template = TRUE), "打开叛徒信息", "Antag info action must translate Traitor")
	TEST_ASSERT_EQUAL(lang_localize_chain("Open Nightmare Information", locale, allow_template = TRUE), "打开梦魇信息", "Antag info action must translate Nightmare")
	TEST_ASSERT_EQUAL(lang_localize_chain("Open Acolyte Information", locale, allow_template = TRUE), "打开侍僧信息", "Antag info action must translate Acolyte")
	TEST_ASSERT_EQUAL(lang_localize_chain("Galactic Common manual", locale, allow_template = TRUE), "银河通用语手册", "Language manual must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("deluxe Galactic Common manual", locale, allow_template = TRUE), "豪华银河通用语手册", "Deluxe language manual must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("seamless high-heeled jackboots", locale, allow_template = TRUE), "无缝高跟长筒靴", "Seamless clothing prefix must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("unmelting divine archer coat", locale, allow_template = TRUE), "不融神圣弓箭手外套", "Unmelting clothing prefix must translate coat")
	TEST_ASSERT_EQUAL(lang_localize_chain("unmelting divine archer hood", locale, allow_template = TRUE), "不融神圣弓箭手兜帽", "Unmelting clothing prefix must translate hood")
	TEST_ASSERT_EQUAL(lang_localize_chain("shredded binoclard lenses", locale, allow_template = TRUE), "碎裂的复古圆框镜片", "Shredded clothing prefix must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("tracking implant crate", locale, allow_template = TRUE), "追踪植入物箱", "Dynamic supply crate suffix must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("NT HR Department Fax Machine", locale, allow_template = TRUE), "NT 人力资源部传真机", "Fax Machine department suffix must translate")
	var/mythril_inf = lang_localize_chain("mythril inferior coin -1", locale, allow_template = TRUE)
	TEST_ASSERT(findtext(mythril_inf, "秘银") && findtext(mythril_inf, "劣质") && findtext(mythril_inf, "币") && findtext(mythril_inf, "-1"), "Fantasy mythril inferior coin must translate: [mythril_inf]")
	var/mythril_fool = lang_localize_chain("mythril enfeebled coin of the fool -9", locale, allow_template = TRUE)
	TEST_ASSERT(findtext(mythril_fool, "秘银") && (findtext(mythril_fool, "虚弱") || findtext(mythril_fool, "衰弱")) && findtext(mythril_fool, "愚者") && findtext(mythril_fool, "币") && findtext(mythril_fool, "-9"), "Fantasy mythril enfeebled coin of the fool must translate: [mythril_fool]")
	var/slay_coin = lang_localize_chain("blessed coin of goliath slaying +3", locale, allow_template = TRUE)
	TEST_ASSERT(findtext(slay_coin, "受祝福的") && findtext(slay_coin, "屠戮歌利亚") && findtext(slay_coin, "硬币") && findtext(slay_coin, "+3"), "Dynamic fantasy slaying suffix must translate: [slay_coin]")

	// Merged blood decal strings ("oil and blood", "blood and slime jelly").
	TEST_ASSERT_EQUAL(lang_localize_blood_string("oil and blood"), "油、血液", "Merged blood string must localize both liquid types")
	TEST_ASSERT_EQUAL(lang_localize_arg("blood and slime jelly", "obj.13163becfd5101f1", 1), "血液与史莱姆胶质", "Blood decal examine arg must localize merged blood list")

	// ListInputWindow ID trim & chameleon picker labels + scoped color options.
	TEST_ASSERT_EQUAL(lang_localize_list_input_label("Admiral (centcom)"), "海军上将 (centcom)", "ListInputWindow ID trim must translate title and preserve trim icon state")
	TEST_ASSERT_EQUAL(lang_localize_list_input_label("Chief Engineer (stationengineer)"), "总工程师 (stationengineer)", "ListInputWindow stationengineer trim must translate")
	TEST_ASSERT_EQUAL(lang_localize_list_input_label("Atmospheric Technician (atmospherictechnician)"), "大气技师 (atmospherictechnician)", "ListInputWindow atmos trim must translate")
	var/cham_bp = lang_localize_list_input_label("blue banner backpack (backpack-banner blue)")
	TEST_ASSERT(lang_contains_cjk(cham_bp) && findtext(cham_bp, "(backpack-banner blue)"), "ListInputWindow chameleon backpack must translate name and keep icon state: [cham_bp]")
	TEST_ASSERT_EQUAL(lang_localize_list_input_label("green"), "绿色", "ListInputWindow scoped color option must translate")

	// 7. Wave-4 prod misses: mask/laptop display boundary, miss logger readiness gate,
	//    TGUI StripMenu items / alist / atom / <br> segment overlay / CSS class skip,
	//    safe multi-word job title arg lookup, and dynamic compound/stat templates.
	var/obj/item/clothing/mask/breath/wave4_breath = allocate(/obj/item/clothing/mask/breath)
	TEST_ASSERT_EQUAL(wave4_breath.lang_localize_name_for_display(wave4_breath.name), "呼吸面罩", "Breath mask display boundary must resolve via type_vars")
	var/obj/item/modular_computer/laptop/preset/civilian/wave4_laptop = allocate(/obj/item/modular_computer/laptop/preset/civilian)
	TEST_ASSERT_EQUAL(wave4_laptop.lang_localize_name_for_display(wave4_laptop.name), "笔记本电脑", "Laptop display boundary must resolve via type_vars")
	var/obj/item/clothing/mask/surgical/wave4_sterile = allocate(/obj/item/clothing/mask/surgical)
	TEST_ASSERT_EQUAL(wave4_sterile.lang_localize_name_for_display(wave4_sterile.name), "无菌口罩", "Sterile mask display boundary must resolve via type_vars")
	var/obj/item/clothing/head/utility/welding/wave4_welding = allocate(/obj/item/clothing/head/utility/welding)
	TEST_ASSERT_EQUAL(wave4_welding.lang_localize_name_for_display(wave4_welding.name), "焊接头盔", "Welding helmet display boundary must resolve via type_vars")

	// Miss logger must stay silent when runtime is not READY (prevents boot-crash miss storms).
	var/w4_saved_state = GLOB.i18n_runtime_state
	var/w4_saved_log_misses = GLOB.i18n_log_misses
	var/w4_probe_miss = "zxqv unready boot probe"
	GLOB.i18n_runtime_state = I18N_RUNTIME_INITIALIZING
	GLOB.i18n_log_misses = TRUE
	lang_log_miss_value(w4_probe_miss, "display")
	lang_log_miss_scan(w4_probe_miss, "fallback", w4_probe_miss)
	GLOB.i18n_runtime_state = w4_saved_state
	GLOB.i18n_log_misses = w4_saved_log_misses
	TEST_ASSERT(isnull(GLOB.i18n_miss_counts[w4_probe_miss]), "Miss logger must ignore events while runtime is not READY")

	// StripMenu structured data["items"] populates overlay without mutating data["items"]; flat string items stay skipped.
	var/list/strip_payload = list(
		"items" = list(
			"mask" = list("icon" = "AAA", "name" = "breath mask", "alternate" = list("enable_internals")),
			"back" = list("icon" = "BBB", "name" = "satchel"),
			"shoes" = list("icon" = "CCC", "name" = "black shoes"),
			"gloves" = list("icon" = "DDD", "name" = "black gloves"),
		),
	)
	var/list/strip_overlay = list()
	lang_reverse_tree(strip_payload, null, strip_overlay)
	TEST_ASSERT_EQUAL(strip_payload["items"]["mask"]["name"], "breath mask", "StripMenu items must never be mutated in place")
	TEST_ASSERT_EQUAL(strip_overlay["breath mask"], "呼吸面罩", "StripMenu breath mask must populate overlay")
	TEST_ASSERT_EQUAL(strip_overlay["satchel"], "单肩挎包", "StripMenu satchel must populate overlay")
	TEST_ASSERT_EQUAL(strip_overlay["black shoes"], "黑色鞋子", "StripMenu black shoes must populate overlay")
	TEST_ASSERT_EQUAL(strip_overlay["black gloves"], "黑色手套", "StripMenu black gloves must populate overlay")
	var/list/flat_items_overlay = list()
	lang_reverse_tree(list("items" = list("breath mask", "satchel")), null, flat_items_overlay)
	TEST_ASSERT(!length(flat_items_overlay), "Flat string items list (ListInputWindow/CheckboxInput) must remain skipped")

	// /alist traversal (OreSilo user_data) and /atom overlay registration (DestructiveAnalyzer loaded_item).
	var/alist/silo_user_data = alist("name" = "John Walker", "assignment" = "Tarkon Ensign")
	var/list/alist_overlay = list()
	lang_reverse_tree(list("user_data" = silo_user_data), null, alist_overlay)
	TEST_ASSERT_EQUAL(alist_overlay["Tarkon Ensign"], "塔孔少尉", "lang_reverse_tree must traverse /alist entries into overlay")
	var/list/atom_overlay = list()
	lang_reverse_tree(list("loaded_item" = wave4_breath), null, atom_overlay)
	TEST_ASSERT_EQUAL(atom_overlay["breath mask"], "呼吸面罩", "lang_reverse_tree must register /atom display names into overlay")

	// Multi-line <br> overlay segment registration (NtosRecords mi_dis / ma_dis).
	var/list/records_payload = list("mi_dis" = "Patient is a current smoker.<br>Patient is an alcoholic.")
	var/list/records_overlay = list()
	lang_reverse_tree(records_payload, null, records_overlay)
	TEST_ASSERT_EQUAL(records_payload["mi_dis"], "Patient is a current smoker.<br>Patient is an alcoholic.", "NtosRecords mi_dis must stay unmutated in overlay mode")
	TEST_ASSERT(lang_contains_cjk(records_overlay["Patient is a current smoker."]), "Individual <br> quirk line 1 must populate overlay")
	TEST_ASSERT(lang_contains_cjk(records_overlay["Patient is an alcoholic."]), "Individual <br> quirk line 2 must populate overlay")

	// CSS icon class keys and spritesheet class tokens must skip translation and miss logging.
	var/w4_css_saved_log = GLOB.i18n_log_misses
	GLOB.i18n_log_misses = TRUE
	var/list/css_overlay = list()
	var/list/css_payload = list(
		"achievements" = list(
			list("icon_class" = "achievements76x76 achievement-town", "name" = "breath mask"),
			list("class_name" = "design40x32 rapidsyringe"),
			list("badge" = "achievements76x76 achievement-default"),
		),
	)
	lang_reverse_tree(css_payload, null, css_overlay, null, "TGUI Achievements", "static_data")
	// Legacy string_cache (no overlay) must not log tgui misses either.
	lang_reverse_tree(list("ork" = "zxqv bigger dakka test"))
	GLOB.i18n_log_misses = w4_css_saved_log
	TEST_ASSERT(isnull(GLOB.i18n_miss_counts["achievements76x76 achievement-town"]), "Achievements icon_class must never log as miss")
	TEST_ASSERT(isnull(GLOB.i18n_miss_counts["design40x32 rapidsyringe"]), "Techweb spritesheet class_name must never log as miss")
	TEST_ASSERT(isnull(GLOB.i18n_miss_counts["achievements76x76 achievement-default"]), "Spritesheet CSS class value must never log as miss")
	TEST_ASSERT(isnull(GLOB.i18n_miss_counts["zxqv bigger dakka test"]), "Non-overlay load_strings_file traversal must not log tgui misses")
	TEST_ASSERT_EQUAL(css_overlay["breath mask"], "呼吸面罩", "Sibling display fields beside icon_class must still localize")

	// Safe multi-word job title arg lookup while keeping single-token IDs & exclusions strictly intact.
	TEST_ASSERT_EQUAL(lang_localize_arg("Commanding Officer"), "指挥官", "Multi-word job title arg must localize via job_titles")
	TEST_ASSERT_EQUAL(lang_localize_arg("Security Medic"), "Security Medic", "Excluded job title must stay excluded in lang_localize_arg")
	TEST_ASSERT_EQUAL(lang_reverse_text("red"), "red", "Wire color identifier must stay excluded from global reverse")
	TEST_ASSERT_EQUAL(lang_localize_arg("wire_red"), "wire_red", "Technical identifier token must stay untouched in lang_localize_arg")
	TEST_ASSERT_EQUAL(lang_localize_arg("Baker"), "Baker", "Single-word job_titles-only entry must not leak into lang_localize_arg")

	// Dynamic compound patterns in fallback.dm.
	TEST_ASSERT_EQUAL(lang_localize_chain("Micah DELTA - Commanding Officer", locale, allow_template = TRUE), "Micah DELTA - 指挥官", "Name - Job title must translate job while keeping person name")
	TEST_ASSERT_EQUAL(lang_localize_chain("Warning - the reactor is overheating", locale, allow_template = TRUE), "Warning - the reactor is overheating", "Prose with dash must not be mis-parsed as Name - Job")
	TEST_ASSERT_EQUAL(lang_localize_chain("MiniSat - Hallway Port Bow", locale, allow_template = TRUE), "微卫星 - 左舷舰首走廊", "MiniSat camera hallway tag must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("Minisat - External Port Bow", locale, allow_template = TRUE), "微卫星 - 左舷舰首外部", "Minisat external camera tag must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("Solars - Starboard Quarter", locale, allow_template = TRUE), "太阳能阵列 - 右舷舰尾", "Solars Starboard Quarter camera tag must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("Solars - Starboard Bow", locale, allow_template = TRUE), "太阳能阵列 - 右舷舰首", "Solars Starboard Bow camera tag must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("Solars - Port Quarter", locale, allow_template = TRUE), "太阳能阵列 - 左舷舰尾", "Solars Port Quarter camera tag must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("Commons - Night Club Aft", locale, allow_template = TRUE), "公共区 - 夜店后部", "Commons Night Club camera tag must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("MiniSat - zxqv unknown room", locale, allow_template = TRUE), "MiniSat - zxqv unknown room", "Unknown camera location must stay untouched")
	TEST_ASSERT_EQUAL(lang_localize_chain("Sky Bulge (Wielded)", locale, allow_template = TRUE), "Sky Bulge（双手持握）", "Proper-noun weapon (Wielded) suffix must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("fire axe (Wielded)", locale, allow_template = TRUE), "消防斧（双手持握）", "Catalog weapon (Wielded) must translate both parts")
	TEST_ASSERT_EQUAL(lang_localize_chain("unknown zxqv (Wielded)", locale, allow_template = TRUE), "unknown zxqv (Wielded)", "Lowercase uncataloged phrase (Wielded) must stay untouched")
	TEST_ASSERT_EQUAL(lang_localize_chain("painting - YES!YES!YES!", locale, allow_template = TRUE), "画作 - YES!YES!YES!", "Painting title with exclamation marks must translate prefix")
	TEST_ASSERT_EQUAL(lang_localize_chain("SR-2 'Lan Hong Qiu'", locale, allow_template = TRUE), "安全记录-2 'Lan Hong Qiu'", "Printed security record paper must translate SR prefix")
	TEST_ASSERT_EQUAL(lang_localize_chain("0.18 iron (0 to fill)", locale, allow_template = TRUE), "0.18 铁（补满需 0）", "AmmoWorkbench single-material cost must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("0.1 iron (1.7 to fill), 0.02 titanium (0.34 to fill)", locale, allow_template = TRUE), "0.1 铁（补满需 1.7），0.02 钛（补满需 0.34）", "AmmoWorkbench multi-material cost must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("-0.41 iron, -0.27 glass", locale, allow_template = TRUE), "-0.41 铁, -0.27 玻璃", "OreSilo material delta log must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("400 kJ of 400 kJ (100%)", locale, allow_template = TRUE), "400 kJ / 共 400 kJ (100%)", "MODsuit energy ratio with percent must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("223.60 kJ of 398.60 kJ", locale, allow_template = TRUE), "223.60 kJ / 共 398.60 kJ", "Mecha energy ratio without percent must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("Unlocked by 50 players so far", locale, allow_template = TRUE), "目前已有 50 名玩家解锁", "Achievement unlock count must translate")
	var/ach_cmp = lang_localize_chain("1.22% compared to the achievement unlocked by the most players: \"How Do I Switch Hands???)\"", locale, allow_template = TRUE)
	TEST_ASSERT(findtext(ach_cmp, "最多玩家解锁成就") && findtext(ach_cmp, "1.22%"), "Achievement comparison tooltip must translate: [ach_cmp]")
	TEST_ASSERT_EQUAL(lang_localize_chain("- Vitamin production 6% -", locale, allow_template = TRUE), "- 维生素产量 6% -", "Plant examine reagent production must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("Fragile Nutriment production 4%", locale, allow_template = TRUE), "易逝营养物产量 4%", "PlantAnalyzer fragile reagent production must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain(" 1 Tarkon Industries Protolathe", locale, allow_template = TRUE), " 1 塔孔工业原型机", "Leading-space serial-prefixed machine name must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain(" 1 Departmental Circuit Imprinter - 科学", locale, allow_template = TRUE), " 1 部门电路刻录机 - 科学", "Leading-space partially-translated machine name must translate")
	TEST_ASSERT_EQUAL(lang_localize_chain("1 High-Performance Liquid Chromatography Machine（机器电路板）.", locale, allow_template = TRUE), "1 高效液相色谱仪（机器电路板）.", "Serial-prefixed item with CJK paren suffix must translate")
	var/bounty_mixed = lang_localize_chain("A bundle of compressed hardlight data, containing a completed bounty. Sell this on the cargo shuttle to claim it! 销售标签表明这是奖励。", locale, allow_template = TRUE)
	TEST_ASSERT(!findtext(bounty_mixed, "compressed hardlight data") && findtext(bounty_mixed, "销售标签表明这是奖励。"), "Multi-sentence English catalog prefix before CJK tail must translate: [bounty_mixed]")

	// Right-pane skin buttons, statpanel tabs/verbs, and tgui-panel scoped tables.
	var/list/skin_labels = lang_skin_labels()
	TEST_ASSERT_EQUAL(skin_labels["infobuttons.reconnect"], "重连", "Skin Reconnect button must localize")
	TEST_ASSERT_EQUAL(skin_labels["infobuttons.options"], "菜单", "Skin Menu button must localize")
	TEST_ASSERT_EQUAL(skin_labels["inputbuttons.saybutton"], "说话", "Legacy Say button must localize")
	TEST_ASSERT_NULL(skin_labels["infobuttons.wiki"], "Skin Wiki proper noun must remain untranslated")
	TEST_ASSERT_NULL(skin_labels["inputbuttons.oocbutton"], "Skin OOC proper noun must remain untranslated")

	var/list/tab_labels = lang_statpanel_tab_labels()
	TEST_ASSERT_EQUAL(tab_labels["Ghost"], "幽灵", "Statpanel Ghost tab must localize")
	TEST_ASSERT_NULL(tab_labels["OOC"], "Statpanel OOC tab must stay English")

	var/list/verb_labels = lang_statpanel_verb_labels()
	TEST_ASSERT_EQUAL(verb_labels["Vote"], "发起投票", "Statpanel Vote verb must localize")
	TEST_ASSERT_EQUAL(verb_labels["go2relay"], "切换线路", "Statpanel go2relay verb must localize")
	TEST_ASSERT_EQUAL(verb_labels["Toggle Fullscreen"], "切换全屏", "Statpanel Toggle Fullscreen verb must localize")
	TEST_ASSERT_NULL(verb_labels["OOC"], "Statpanel OOC verb must stay English")
	TEST_ASSERT_NULL(verb_labels["LOOC"], "Statpanel LOOC verb must stay English")

	var/list/panel_labels = lang_tgui_panel_labels()
	TEST_ASSERT_EQUAL(panel_labels["Command"], "指令", "Chat CommandBar Command mode must localize")
	TEST_ASSERT_EQUAL(panel_labels["Say"], "说话", "Chat CommandBar Say mode must localize")
	TEST_ASSERT_EQUAL(panel_labels["Me"], "动作", "Chat CommandBar Me mode must localize")
	TEST_ASSERT_EQUAL(panel_labels["Reconnect"], "重连", "Chat Reconnect button must localize")
	TEST_ASSERT_NULL(panel_labels["OOC"], "Chat CommandBar OOC mode must stay English")
	TEST_ASSERT_NULL(panel_labels["LOOC"], "Chat LOOC label must stay English")

	// 8. Wave-5: paper localization, long miss capture, and SI-unit miss filtering.
	var/obj/item/paper/law_rack_tutorial/law_rack = allocate(/obj/item/paper/law_rack_tutorial)
	TEST_ASSERT_EQUAL(LAZYLEN(law_rack.raw_text_inputs), 1, "Law rack tutorial paper must initialize with one text block")
	var/law_rack_text = law_rack.raw_text_inputs[1].raw_text
	TEST_ASSERT(lang_contains_cjk(law_rack_text) && findtext(law_rack_text, "广播模块架") && !findtext(law_rack_text, "brand new way to interact"), "Law rack tutorial paper must localize via obj.json reverse lookup: [law_rack_text]")
	TEST_ASSERT_EQUAL(lang_localize_paper_text("\r\n[law_rack.default_raw_text]\r\n", "/obj/item/paper/law_rack_tutorial#default_raw_text"), "\r\n[law_rack_text]\r\n", "Paper localization must normalize CRLF and preserve outer whitespace")

	var/obj/item/paper/guides/carnivorous_blood/blood_guide = allocate(/obj/item/paper/guides/carnivorous_blood)
	var/blood_guide_text = blood_guide.raw_text_inputs[1].raw_text
	TEST_ASSERT(lang_contains_cjk(blood_guide_text) && !findtext(blood_guide_text, "Carnivorous Blood"), "Carnivorous blood guide must localize despite bracket escapes and biohazard symbols: [blood_guide_text]")

	var/obj/item/paper/lures_instructions/lures_guide = allocate(/obj/item/paper/lures_instructions)
	var/lures_guide_text = lures_guide.raw_text_inputs[1].raw_text
	TEST_ASSERT(lang_contains_cjk(lures_guide_text) && !findtext(lures_guide_text, "Thank you for buying this set"), "Fishing lures instructions must localize cleanly: [lures_guide_text]")

	var/obj/item/paper/paperslip/corporate/fluff/spare_id_safe_code/spare_code_paper = allocate(/obj/item/paper/paperslip/corporate/fluff/spare_id_safe_code)
	var/spare_code_text = spare_code_paper.raw_text_inputs[1].raw_text
	TEST_ASSERT(lang_contains_cjk(spare_code_text) && !findtext(spare_code_text, "dedicated safe on the bridge"), "Dynamic Captain spare ID safe code paper must localize via LANG: [spare_code_text]")

	// Player-written paper text added directly via add_raw_text must never be translated or logged as a miss.
	var/w5_saved_log_misses = GLOB.i18n_log_misses
	var/w5_saved_site_count = GLOB.i18n_miss_site_count
	GLOB.i18n_log_misses = TRUE

	var/obj/item/paper/player_note_paper = allocate(/obj/item/paper)
	var/player_note_text = "Zxqv player handwritten memo about brig keys"
	player_note_paper.add_raw_text(player_note_text)
	TEST_ASSERT_EQUAL(player_note_paper.raw_text_inputs[1].raw_text, player_note_text, "Player-written paper text must stay verbatim")
	TEST_ASSERT(isnull(GLOB.i18n_miss_counts[player_note_text]), "Player-written paper text must never be logged as a miss")

	// Long untranslated game paper must be captured by lang_log_miss_long with clipped preview <= 240 bytes.
	var/w5_long_paper = "<b>Zxqv Untranslated Paper Notice</b><br>This synthetic game-authored document exceeds two hundred forty bytes so that we verify lang_log_miss_long strips markup, flattens whitespace, appends original length and short md5 digest, and never gets silently dropped by the 240-byte cap."
	var/w5_long_expected_prefix = "Zxqv Untranslated Paper Notice This synthetic game-authored document exceeds two hundred forty bytes so that we verify lang_log_miss_long strips markup, flattens whitespace, append"
	var/w5_long_expected_key = "[w5_long_expected_prefix]… \[len=[length(w5_long_paper)], md5=[copytext(md5(w5_long_paper), 1, 9)]\]"
	GLOB.i18n_miss_counts -= w5_long_expected_key
	GLOB.i18n_miss_sites -= w5_long_expected_key
	lang_localize_paper_text(w5_long_paper, "/obj/item/paper/w5_probe#default_raw_text")
	TEST_ASSERT(length(w5_long_expected_key) <= 240, "Clipped long miss preview must fit within 240 bytes")
	TEST_ASSERT_EQUAL(GLOB.i18n_miss_counts[w5_long_expected_key], 1, "Untranslated long paper must be captured by lang_log_miss_long")
	GLOB.i18n_miss_counts -= w5_long_expected_key
	GLOB.i18n_miss_sites -= w5_long_expected_key

	// Already translated Chinese paper must not trigger lang_log_miss_long.
	var/w5_zh_paper = "已翻译的测试纸张内容 Alpha Beta Gamma"
	lang_log_miss_long(w5_zh_paper, "paper", "/obj/item/paper/w5_zh_probe#default_raw_text")
	TEST_ASSERT(isnull(GLOB.i18n_miss_counts[w5_zh_paper]), "Already translated Chinese text must not log as a long miss")

	// lang_log_miss_value must capture >240-byte non-freetext game values clipped, while skipping player freetext fields.
	var/w5_long_desc = "Zxqv synthetic untranslated item description that stretches past two hundred forty bytes in length to ensure game-authored descriptions are clipped and recorded instead of being silently dropped while still skipping player free text fields cleanly."
	var/w5_long_desc_key = "[copytext(w5_long_desc, 1, 216)]…"
	GLOB.i18n_miss_counts -= w5_long_desc_key
	GLOB.i18n_miss_sites -= w5_long_desc_key
	lang_log_miss_value(w5_long_desc, "tgui", "TGUI Probe", null, "data.raw_text")
	lang_log_miss_value(w5_long_desc, "tgui", "TGUI Probe", null, "static_data.flavor_text")
	TEST_ASSERT(isnull(GLOB.i18n_miss_counts[w5_long_desc_key]), "Long player freetext fields must not be logged by lang_log_miss_value")
	lang_log_miss_value(w5_long_desc, "desc", "/obj/item/w5_probe", null, "static_data.desc")
	TEST_ASSERT_EQUAL(GLOB.i18n_miss_counts[w5_long_desc_key], 1, "Long non-freetext game values must be clipped and logged by lang_log_miss_value")
	GLOB.i18n_miss_counts -= w5_long_desc_key
	GLOB.i18n_miss_sites -= w5_long_desc_key
	GLOB.i18n_miss_site_count = w5_saved_site_count
	GLOB.i18n_log_misses = w5_saved_log_misses

	// SI/game unit readouts and keypad masks must be filtered out of miss logging.
	for(var/noise_readout in list("101.34 kPa", "747.416 MeV", "-3.386 MeV", "570 kW", "74.25 K", "0.00 moles", "0.50 x", "x2.5", "50 cr", "400 kJ", "{0} kPa", "CODE: *----", "TIME: 180--"))
		TEST_ASSERT(!lang_miss_value_candidate(noise_readout), "SI/game readout or keypad mask must be rejected by miss filter: [noise_readout]")
	TEST_ASSERT(lang_miss_value_candidate("20 melee hits"), "Counted gameplay UI phrase must still pass miss filter")
	TEST_ASSERT(lang_miss_value_candidate("1.7 shots"), "Counted shot phrase must still pass miss filter")

	// 9. Antagonist objectives: static get_localized_explanation_text(), dynamic LANG() objectives, and manual.obj_* templates.
	var/datum/objective/hijack/obj_hijack = allocate(/datum/objective/hijack)
	var/hijack_zh = obj_hijack.get_localized_explanation_text()
	TEST_ASSERT(lang_contains_cjk(hijack_zh) && !findtext(hijack_zh, "Hijack the emergency shuttle"), "Static hijack objective must localize via get_localized_explanation_text(): [hijack_zh]")

	var/datum/objective/survive/obj_survive = allocate(/datum/objective/survive)
	var/survive_zh = obj_survive.get_localized_explanation_text()
	TEST_ASSERT(lang_contains_cjk(survive_zh) && !findtext(survive_zh, "Stay alive"), "Static survive objective must localize via get_localized_explanation_text(): [survive_zh]")

	var/datum/objective/escape/obj_escape = allocate(/datum/objective/escape)
	var/escape_zh = obj_escape.get_localized_explanation_text()
	TEST_ASSERT(lang_contains_cjk(escape_zh) && !findtext(escape_zh, "Escape on the shuttle"), "Static escape objective must localize via get_localized_explanation_text(): [escape_zh]")

	var/mob/living/carbon/human/obj_target_mob = allocate(/mob/living/carbon/human/consistent)
	obj_target_mob.fully_replace_character_name(null, "Zxqv Qwrp")
	obj_target_mob.mind_initialize()
	obj_target_mob.mind.name = "Zxqv Qwrp"
	obj_target_mob.mind.set_assigned_role(SSjob.get_job_type(/datum/job/chief_engineer))

	var/datum/objective/assassinate/obj_assassinate = allocate(/datum/objective/assassinate)
	obj_assassinate.target = obj_target_mob.mind
	obj_assassinate.update_explanation_text()
	var/assassinate_zh = obj_assassinate.get_localized_explanation_text()
	TEST_ASSERT(lang_contains_cjk(assassinate_zh) && findtext(assassinate_zh, "总工程师") && findtext(assassinate_zh, "Zxqv Qwrp") && !findtext(assassinate_zh, "{") && !findtext(assassinate_zh, "\\") && !findtext(assassinate_zh, "Assassinate"), "Dynamic assassinate objective must localize job title and phrasing cleanly: [assassinate_zh]")

	var/datum/objective/protect/obj_protect = allocate(/datum/objective/protect)
	obj_protect.target = obj_target_mob.mind
	obj_protect.update_explanation_text()
	var/protect_zh = obj_protect.get_localized_explanation_text()
	TEST_ASSERT(lang_contains_cjk(protect_zh) && findtext(protect_zh, "总工程师") && findtext(protect_zh, "Zxqv Qwrp") && !findtext(protect_zh, "{") && !findtext(protect_zh, "\\") && !findtext(protect_zh, "Protect"), "Dynamic protect objective must localize cleanly: [protect_zh]")

	var/datum/objective/maroon/obj_maroon = allocate(/datum/objective/maroon)
	obj_maroon.target = obj_target_mob.mind
	obj_maroon.update_explanation_text()
	var/maroon_zh = obj_maroon.get_localized_explanation_text()
	TEST_ASSERT(lang_contains_cjk(maroon_zh) && findtext(maroon_zh, "总工程师") && findtext(maroon_zh, "Zxqv Qwrp") && !findtext(maroon_zh, "{") && !findtext(maroon_zh, "\\") && !findtext(maroon_zh, "Prevent"), "Dynamic maroon objective must localize cleanly: [maroon_zh]")

	var/datum/objective_item/test_steal_item = allocate(/datum/objective_item)
	test_steal_item.name = "the chief engineer's belt"
	var/datum/objective/steal/obj_steal = allocate(/datum/objective/steal)
	obj_steal.owner = obj_target_mob.mind
	obj_steal.set_target(test_steal_item)
	var/steal_zh = obj_steal.get_localized_explanation_text()
	TEST_ASSERT(lang_contains_cjk(steal_zh) && findtext(steal_zh, "总工程师的工具腰带") && !findtext(steal_zh, "{") && !findtext(steal_zh, "\\") && !findtext(steal_zh, "Steal"), "Dynamic steal objective must localize steal item name cleanly: [steal_zh]")

	// Verify manual.obj_* templates render cleanly with zero placeholder or escape leaks.
	var/list/obj_template_checks = list(
		LANG("manual.obj_free", null),
		LANG("manual.obj_uplink_directive", list("ALPHA")),
		LANG("manual.obj_ert_your_mission", list("协助空间站。")),
		LANG("manual.obj_ert_official_review", list("NSV Test")),
		LANG("manual.obj_capture", list(5)),
		LANG("manual.obj_absorb", list(4)),
		LANG("manual.obj_destroy_ai", list("HAL-9000")),
	)
	for(var/rendered_obj in obj_template_checks)
		TEST_ASSERT(lang_contains_cjk(rendered_obj) && !findtext(rendered_obj, "{") && !findtext(rendered_obj, "\\"), "manual.obj_* template must render cleanly in zh-Hans: [rendered_obj]")

	// 10. Ghost spawners: dynamic Initialize() flavour_text (hermit, prisoner_transport) & static spawner texts.
	var/obj/effect/mob_spawn/ghost_role/human/hermit/test_hermit = allocate(/obj/effect/mob_spawn/ghost_role/human/hermit)
	TEST_ASSERT(lang_contains_cjk(test_hermit.flavour_text) && !findtext(test_hermit.flavour_text, "Each day you barely scrape by") && !findtext(test_hermit.flavour_text, "you're an exile") && !findtext(test_hermit.flavour_text, "you were"), "Hermit ghost spawner flavour_text must localize both prefix and random backstory: [test_hermit.flavour_text]")

	var/obj/effect/mob_spawn/ghost_role/human/hermit/icemoon/test_icemoon_hermit = allocate(/obj/effect/mob_spawn/ghost_role/human/hermit/icemoon)
	TEST_ASSERT(lang_contains_cjk(test_icemoon_hermit.flavour_text) && !findtext(test_icemoon_hermit.flavour_text, "hunting polar bears") && !findtext(test_icemoon_hermit.flavour_text, "you were"), "Icemoon hermit ghost spawner flavour_text must localize both prefix and random backstory: [test_icemoon_hermit.flavour_text]")

	var/obj/effect/mob_spawn/ghost_role/human/prisoner_transport/test_prisoner = allocate(/obj/effect/mob_spawn/ghost_role/human/prisoner_transport)
	TEST_ASSERT(lang_contains_cjk(test_prisoner.flavour_text) && !findtext(test_prisoner.flavour_text, "your ship crashed") && !findtext(test_prisoner.flavour_text, "regardless of that"), "Prisoner transport spawner flavour_text must localize cleanly: [test_prisoner.flavour_text]")

	TEST_ASSERT(lang_contains_cjk(lang_reverse_text("You are a syndicate science technician, employed in a top secret research facility developing biological weapons.")), "Lavaland syndicate ghost spawner you_are_text must localize via _ui_misc")
	TEST_ASSERT(lang_contains_cjk(lang_reverse_text("Light - Your body emits a glowing light")), "Spacevine venus_flavor_text must localize via _ui_misc")

	// 11. ERT polldesc & ghost poll prompts.
	var/datum/ert/red/ert_red = new
	var/ert_red_zh = ert_red.get_localized_polldesc()
	TEST_ASSERT(lang_contains_cjk(ert_red_zh) && findtext(ert_red_zh, "红色警戒") && !findtext(ert_red_zh, "Code Red"), "Code Red ERT polldesc must localize cleanly: [ert_red_zh]")
	var/datum/ert/blue/ert_blue = new
	TEST_ASSERT(lang_contains_cjk(ert_blue.get_localized_polldesc()) && !findtext(ert_blue.get_localized_polldesc(), "Code Blue"), "Code Blue ERT polldesc must localize cleanly")
	var/datum/ert/deathsquad/ert_ds = new
	TEST_ASSERT(lang_contains_cjk(ert_ds.get_localized_polldesc()) && !findtext(ert_ds.get_localized_polldesc(), "Strike Team"), "Static ERT polldesc must localize via _poll.json: [ert_ds.get_localized_polldesc()]")
	var/ert_poll_q = LANG("manual.poll_ert_question", list(span_notice(ert_red_zh)))
	TEST_ASSERT(lang_contains_cjk(ert_poll_q) && findtext(ert_poll_q, "红色警戒") && !findtext(ert_poll_q, "Code Red") && !findtext(ert_poll_q, "{"), "ERT ghost poll question must render cleanly: [ert_poll_q]")
	for(var/poll_rendered in list(
		LANG("manual.poll_ert_drone", null),
		LANG("manual.poll_heretic_eldritch_monster", null),
		LANG("manual.poll_santa", null),
		LANG("manual.poll_imposter_wizard", null),
		LANG("manual.poll_battlecruiser_crew", null),
		LANG("manual.poll_no_return_warning", null),
		LANG("manual.poll_imaginary_friend", list(span_notice("Test Crew"))),
	))
		TEST_ASSERT(lang_contains_cjk(poll_rendered) && !findtext(poll_rendered, "{") && !findtext(poll_rendered, "\\"), "manual.poll_* template must render cleanly: [poll_rendered]")
