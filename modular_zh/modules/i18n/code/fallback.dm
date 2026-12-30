// NovaSector 全量汉化 (i18n) —— 运行时输出落地层。
//
// 一层：整串精确反查 + 模板逆匹配。聊天由 I18N_CHAT_FALLBACK 门控；browse / 状态栏 /
// 大厅 maptext / 气泡在 locale≠en 时一直走。
// 已被 LANG 处理过的中文在入口按「无拉丁字母」短路，不付切块税。
//
// 这里曾有第二层「字面 Aho-Corasick 子串替换」，已整层删除，理由见 lang_localize_chain。

#define I18N_FALLBACK_CACHE_MAX 2048
#define I18N_FALLBACK_CACHE_MAX_LENGTH 512
#define I18N_FALLBACK_HTML_CACHE_MAX 1024
#define I18N_FALLBACK_HTML_CACHE_MAX_LENGTH 1024
/// 「跨内联标签整段查表」前置 pass 的输入上限：聊天行/检查行量级。浏览器整页不走这条路。
#define I18N_INLINE_RUN_MAX_LENGTH 2048
/// `span_tooltip()` 拼出来的提示属性前缀。切块器唯一会去翻的属性（见 lang_localize_tooltip_attrs）。
#define I18N_TOOLTIP_ATTR "data-content=\""

/// locale -> current generation alist(input -> translated)；2-generation swap avoids freeze-on-full while preserving direct map access.
GLOBAL_LIST_EMPTY(i18n_fallback_cache)
/// locale -> list(reverse_table_ref, curr_cache_ref, prev_generation_alist) companion metadata for 2-generation swap & invalidation.
GLOBAL_LIST_EMPTY(i18n_fallback_cache_gen)
/// locale -> list(reverse_table_ref, curr_html_alist, prev_html_alist, curr_miss_alist, prev_miss_alist, logged_mode).
GLOBAL_LIST_EMPTY(i18n_fallback_html_cache)
/// 全中文输出不需要进模板引擎或 rust-g AC。
GLOBAL_VAR_INIT(i18n_ascii_letter_regex, regex(@"[A-Za-z]"))

/// 缓存短 HTML 片段输出（含漏翻事件的按 source_html 记下 miss 列表以便命中时补记），绑定到当前 reverse 表引用。
/proc/lang_fallback_html_cache_store(locale, source_html, translated_html, list/recorded_misses = null)
	var/list/reverse_ref = GLOB.i18n_reverse[locale]
	if(!islist(reverse_ref))
		return
	if(!islist(GLOB.i18n_fallback_html_cache))
		GLOB.i18n_fallback_html_cache = list()
	var/logged_mode = !!GLOB.i18n_log_misses
	var/list/entry = GLOB.i18n_fallback_html_cache[locale]
	var/list/curr_html
	var/list/curr_miss
	if(islist(entry) && entry[1] == reverse_ref && (!logged_mode || entry[6]))
		curr_html = entry[2]
		curr_miss = entry[4]
		if(length(curr_html) >= I18N_FALLBACK_HTML_CACHE_MAX)
			entry[3] = curr_html
			entry[5] = curr_miss
			curr_html = alist()
			curr_miss = alist()
			entry[2] = curr_html
			entry[4] = curr_miss
	else
		curr_html = alist()
		curr_miss = alist()
		entry = list(reverse_ref, curr_html, null, curr_miss, null, logged_mode)
		GLOB.i18n_fallback_html_cache[locale] = entry
	curr_html[source_html] = translated_html
	if(length(recorded_misses))
		curr_miss[source_html] = recorded_misses

/// 只缓存有界的完整输入。miss 采集开启时同样缓存：命中时按 i18n_miss_runs 补记次数。
/// 满后执行双代轮换（alist），避免长局写满后永久冻结导致热路径回退。
/proc/lang_fallback_cache_store(locale, source_text, translated_text)
	if(length(source_text) > I18N_FALLBACK_CACHE_MAX_LENGTH)
		return translated_text
	var/list/reverse_ref = GLOB.i18n_reverse[locale]
	var/list/cache = GLOB.i18n_fallback_cache[locale]
	var/list/meta = GLOB.i18n_fallback_cache_gen[locale]
	if(!islist(cache) || (islist(meta) && meta[2] == cache && meta[1] != reverse_ref))
		cache = alist()
		GLOB.i18n_fallback_cache[locale] = cache
		meta = list(reverse_ref, cache, null)
		GLOB.i18n_fallback_cache_gen[locale] = meta
	else if(length(cache) >= I18N_FALLBACK_CACHE_MAX)
		var/list/prev_cache = cache
		cache = alist()
		GLOB.i18n_fallback_cache[locale] = cache
		meta = list(reverse_ref, cache, prev_cache)
		GLOB.i18n_fallback_cache_gen[locale] = meta
	else if(!islist(meta) || meta[2] != cache)
		meta = list(reverse_ref, cache, null)
		GLOB.i18n_fallback_cache_gen[locale] = meta
	cache[source_text] = translated_text
	return translated_text

/// 对一段文本应用落地替换。locale 为 null 时用全服 locale；缺省 locale（英文）直接返回。
/// 三条落地链共用的核心：**整串精确 →（剥冠词再精确）→ 模板逆匹配**。
///
/// 从前聊天、TGUI 负载（P1）、显示边界各写了一遍这个顺序，于是：
///   · 顺序只在一处修对过（「整串精确必须排在模板之前」那条，其余两处曾各自被泛化骨架模板劫持）；
///   · 聊天链手写的精确查表只看 exact 表，归一表那批键在聊天路径上永远查不到（实测抓到过）。
/// 现在顺序只有这一处。
///
/// **曾经还有第四层：字面 Aho-Corasick 子串替换，已整层删除。** 两条理由：
///   · 覆盖收益是负的。生产语料实测（40 局 GAME-SAY/EMOTE，496 条英文）：整串精确+模板拿下
///     298 条（60%），只有 AC 能翻的 22 条（4.4%），而那 22 条的产物是「中文碎片嵌在英文句里」
///     （`Arresting level 5 scumbag +Yan+ in the 前部中央主通道.`）—— 比全英文更难看。
///   · 代价是结构性的。字典由反查表自动生成（93,039 条多词模式），每局 `world.Reboot()` 清 GLOB
///     后重建一次：三份列表 + `json_encode` 出两个约 5 MB 的**连续**字符串交给 rust。32 位
///     DreamDaemon 的 brk 堆跑久了满是空洞，这种大块连续分配正是最先失败的那类
///     （生产实测 7 天 18 次 SIGABRT，栈全部落在 librust_g.so，且总在回合切换的瞬间）。
///   另外 AC 没有词边界概念、取最短匹配，历史上反复从单词内部开火（`", Col"` 把
///   `Smith, Colonel` 咬成 `Smith, 列onel`），`lang_fallback_pattern_safe` 那一整套闸门就是
///   为它写的，一并删掉。
///
/// 原先靠 AC 落地的那 21 条大厅/状态栏/法则标签改为**在渲染点整串精确反查**
///（`strings/i18n/*/_chrome.json`，译文逐字未变）。模板引擎自己的锚自动机（`i18n_tpl_*`，
/// 约 1.6 万条锚）不在此列，它是精确的第二层证据、量级也小 30 倍，保留。
/proc/lang_localize_chain(text, locale, allow_template, exact_already_checked = FALSE)
	// 热路径调用方（TGUI 负载）已经跑过更强的精确/归一化/后缀反查；这里再跑一遍会让每次 miss
	// 的归一化与正则工作翻倍（一局数百万次调用，profiler 里 lang_reverse_text_in/lang_collapse_ws
	// 重复计数即此）。
	if(!exact_already_checked)
		. = lang_reverse_text_in(text, locale)
		if(. != text)
			return
	else
		. = text
	var/counted = lang_reverse_counted_label(text, locale) || lang_reverse_tgui_dynamic_stats(text, locale)
	if(counted)
		return counted
	// 整串 miss 之后、模板之前：**剥掉英文冠词再精确查一次**。
	//
	// BYOND 对非专有名词自动补 "The"/"a"（`"[atom]"` 的渲染），于是名字到达落地层时是
	// `The mi-go`、`a wrench` —— 整串不是目录键，而剥掉冠词的余下部分早就在目录里。
	// 从前只有 `lang_localize_arg` 和聊天的 name-span 分支各自做了这件事，于是「名字独立成块、
	// 但包在 name span 以外的标签里」（`<b>[src]</b>` 那类）整块落不了地：实测 `The mi-go` /
	// `The alien runner` 各 100 次打满计数，判据是漏翻记录里**片段与整块逐字节相同**。
	// 与其继续猜是哪个标签，不如把这条并进共用链 —— 它要求**余下部分整串精确命中目录**，
	// 比模板逆匹配和字面 AC 都保守，放在这个位置不会抢走任何更具体的证据。中文无冠词，丢掉即可。
	var/stripped = lang_strip_article(text)
	if(stripped)
		. = lang_reverse_text_in(stripped, locale)
		if(. != stripped)
			return
		. = text
	// 名字 + 编号尾巴（`radio navigation gigabeacon 9-222`、`… #3`、`… (12)`）：运行期把序号拼在
	// 类型名后面。atom 本身走显示边界时有 lang_localize_type_affixed_name 按类型拆，但名字一旦先变成
	// **字符串**（无线电说话人名、模板捕获值、LANG 的文本实参），类型信息就丢了，整串又不是目录键
	// → 「The radio navigation gigabeacon 9-222 哔哔响」。这里只认最窄的形状：尾巴是**单个不含字母、
	// 含数字**的 token，前半段**整串精确命中**目录。两条都满足才动，所以不会把普通句子劈开。
	var/serial = lang_reverse_serial_suffixed(stripped || text, locale) || lang_reverse_serial_prefixed(stripped || text, locale)
	if(serial)
		return serial
	var/decorated = lang_reverse_edge_decorated(stripped || text, locale)
	if(decorated)
		return decorated
	var/templated = FALSE
	if(allow_template)
		// 多句全文若每一句都能精确反查命中（如 "A slab of meat. It's been grilled." /
		// "The round is over! You are now visible to the living."），优先走整句精确反查，
		// 防止泛化骨架（"You are now {0}."）提前劫持第二句。
		var/exact_sentences = lang_reverse_sentences_exact(text, locale, require_all = TRUE)
		if(exact_sentences)
			return exact_sentences
		var/after_template = lang_template_apply(text, locale)
		if(after_template != text)
			text = after_template
			templated = TRUE
	// 多句拼接（「模板句 + 另一句纯串」、医疗记录里一串怪癖说明）：整串既不是键，模板也只吃得下其中
	// 一句——订购台的「Thank you for your purchase! 请注意：…」就是模板翻了后缀、提前返回，基础句永远英文。
	// 按句切开，**逐句只做整串精确反查**（不递归进整条链，所以不会自己调自己），没命中的句子原样保留。
	// 多行拼接（站点目标报告是 `list(句, 句, "", 句).Join("\n")`，纸张/记录同理）：整串不是键、模板也没
	// 吃下整段时，按行切开、逐行走整条链。每一行不再含换行，递归必然终止。
	if(!templated)
		var/by_line = lang_localize_lines(text, locale, allow_template)
		if(by_line)
			return by_line
	var/by_sentence = lang_reverse_sentences_exact(text, locale)
	if(by_sentence)
		return by_sentence
	// 组合名拆段排在模板**之后**：整条骨架（`{0} (Machine Board)`）是更具体的证据。反过来的话
	// `Thermomachine (Machine Board)` 会被拆成「温控机 (Machine Board)」—— 后半段像专名、原样留下。
	if(!templated)
		var/composed = lang_reverse_composed_name(stripped || text, locale, template_checked = allow_template)
		if(composed)
			return composed
		// 先拿原串试区域名（保留 `"The All-American Diner ..."` 的 `"The "` 前缀），未命中再试剥冠词版本
		var/area_prefixed = lang_reverse_area_prefixed(text, locale) || (stripped && lang_reverse_area_prefixed(stripped, locale))
		if(area_prefixed)
			return area_prefixed
		lang_count_layer_hit(I18N_LAYER_MISS)
	return text

/// 见 lang_localize_chain 的「名字 + 编号尾巴」一段。不是这个形状、或前半段查不到时返回 null。
/proc/lang_reverse_serial_suffixed(text, locale)
	if(!istext(text))
		return null
	// 同时支持 `"foo 9-222"` / `"foo #3"` 与货箱订单号 `"crate - #2384"` / `"crate - Purchased by Name - #2384"`，
	// 避免先剥 `#2384` 时把前面的 `" -"` 留在 base 尾部导致 `{0} - Purchased by {1}` 捕获出 `"Name -"`。
	var/static/regex/serial_tail = regex(@"^(.*[A-Za-z].*?)( +- +| +)([^A-Za-z\s]*[0-9][^A-Za-z\s]*)$")
	if(serial_tail.Find(text))
		var/base = serial_tail.group[1]
		var/sep = findtext(serial_tail.group[2], "-") ? " - " : " "
		var/localized = lang_reverse_text_in(base, locale)
		if(localized == base)
			localized = lang_reverse_composed_name(base, locale)
			if(!localized)
				return null
		return "[localized][sep][serial_tail.group[3]]"
	// 连字符编号后缀（`Empty AI Shell-217`、`Unformatted Cyborg-42`、`XT-489 Default Shell-155`）：
	// 前半段须含空格且整串精确命中目录（或符合 `[AI名] [赛博格型号] Shell` 形态），
	// 防止型号/编号（`MK-2`、`XT-489`、`DS-2`）被误拆。
	var/static/regex/hyphen_serial = regex(@"^(.+ .+)-([0-9]+)$")
	if(hyphen_serial.Find(text))
		var/hyphen_base = hyphen_serial.group[1]
		var/localized_hyphen = lang_reverse_text_in(hyphen_base, locale)
		if(localized_hyphen == hyphen_base)
			localized_hyphen = lang_reverse_ai_shell_name(hyphen_base, locale) || hyphen_base
		if(localized_hyphen != hyphen_base)
			return "[localized_hyphen]-[hyphen_serial.group[2]]"
	return null

/// AI 外壳部署后的运行期命名（`/mob/living/silicon/robot/proc/deploy_init` 拼出的
/// `"[AI.real_name] [designation] Shell"`，如 `XT-489 Default Shell`）。保留 AI 名称，翻型号与「外壳」。
/proc/lang_reverse_ai_shell_name(text, locale)
	if(!istext(text) || length(text) <= 7 || copytext(text, length(text) - 5) != " Shell")
		return null
	var/prefix = trim(copytext(text, 1, length(text) - 5))
	if(!length(prefix) || !findtext(prefix, " "))
		return null
	var/static/list/multi_designations = list(
		"Syndicate Assault" = "辛迪加突击",
		"Syndicate Medical" = "辛迪加医疗",
		"Syndicate Saboteur" = "辛迪加破坏",
		"Spider Clan Assault" = "蜘蛛帮突击",
		"Spider Clan Medical" = "蜘蛛帮医疗",
		"Spider Clan Saboteur" = "蜘蛛帮破坏",
		"Central Command" = "中央指挥部",
	)
	var/static/list/single_designations = list(
		"Default" = "默认",
		"Standard" = "标准",
		"Engineering" = "工程",
		"Medical" = "医疗",
		"Security" = "安保",
		"Miner" = "采矿",
		"Service" = "服务",
		"Janitor" = "清洁",
		"Peacekeeper" = "维和",
		"Cargo" = "货运",
		"Research" = "科研",
		"Clown" = "小丑",
		"Syndicate" = "辛迪加",
		"Highlander" = "高地人",
	)
	for(var/desig in multi_designations)
		var/suffix = " [desig]"
		var/suffix_len = length(suffix)
		if(length(prefix) > suffix_len && copytext(prefix, length(prefix) - suffix_len + 1) == suffix)
			var/ai_name = trim(copytext(prefix, 1, length(prefix) - suffix_len + 1))
			if(length(ai_name))
				return "[ai_name] [multi_designations[desig]]外壳"
	var/last_space = findlasttext(prefix, " ")
	if(last_space > 1)
		var/desig_word = copytext(prefix, last_space + 1)
		var/desig_zh = single_designations[desig_word]
		if(desig_zh)
			var/ai_name = trim(copytext(prefix, 1, last_space))
			if(length(ai_name))
				return "[ai_name] [desig_zh]外壳"
	return null

/// 同一件事的另一个方向：**数量/增减在前**（`1 Suit Storage Unit` 订单清单、`+3 bluespace crystal` 材料增减、
/// `500 credit holochip` 作字符串时、`10 shotgun shells`）。首 token 不含拉丁字母、且含数字或**已是中文**
/// （`食盐 large hypovial`：试剂名在拼名时已译好、基础名没有），余下部分整串精确命中才动；首 token 原样保留。
/proc/lang_reverse_serial_prefixed(text, locale)
	var/static/regex/serial_head = regex(@"^(\s*)([^A-Za-z\s]+) +(.*[A-Za-z].*?)(\s*)$")
	var/static/regex/has_digit = regex(@"[0-9]")
	if(!istext(text) || !serial_head.Find(text))
		return null
	var/lead_ws = serial_head.group[1]
	var/head = serial_head.group[2]
	if(!has_digit.Find(head) && !lang_contains_cjk(head))
		return null
	var/base = serial_head.group[3]
	var/tail_ws = serial_head.group[4]
	var/cjk_tail = ""
	var/localized = lang_reverse_text_in(base, locale)
	if(localized == base)
		localized = lang_reverse_composed_name(base, locale)
	if(!localized)
		// 订单清单/描述中已带中文括号后缀的条目（如 `1 High-Performance Liquid Chromatography Machine（机器电路板）.`）
		var/static/regex/cjk_paren_tail = regex(@"^(.*[A-Za-z])(（[^（）]+）[。.!?]?)$")
		if(cjk_paren_tail.Find(base))
			var/en_part = cjk_paren_tail.group[1]
			var/loc_en = lang_reverse_text_in(en_part, locale)
			if(loc_en == en_part)
				loc_en = lang_reverse_composed_name(en_part, locale)
			if(loc_en && loc_en != en_part)
				localized = loc_en
				cjk_tail = cjk_paren_tail.group[2]
	if(!localized)
		return null
	if(lang_contains_cjk(head) && lang_contains_cjk(localized))
		return "[lead_ws][head][localized][cjk_tail][tail_ws]" // 中文名词之间不留空格（同 MOD 主题拼名）
	return "[lead_ws][head] [localized][cjk_tail][tail_ws]"

/// 运行期在名字两侧拼缀的组合名（显示边界、LANG 实参、TGUI 负载里都很常见）：
///   · `A (B)`  —— `tray (Watermelon Vines)`、`Thermomachine (Machine Board)`、`departmental card (Service Budget)`、
///                 `Lin Muchen (Supply Foreman)`、`Karl (Police Officer (Engineering))`、`Chloe Halford (as Captain)`；
///   · `A [B]`  —— `cardboard cutout [Ship Rogue]`、`Vk (as Captain) [Vk]`；
///   · `A - B`  —— `poster - Ion Rifle`、`painting - Helldiver`、`Departmental Techfab - Service`；
///   · `A's B`  —— `Lin Muchen's travel suitcase`、`Eia Beail's left arm stump`、`goliath's meat`；
///   · 常见运行期前缀/后缀 —— `broken`/`frozen`/`sharpened`/`reinforced`/`lightly-fried`/`sprinkled`/`burnt`/
///     `weakened`/`vat-grown`/`decayed`/`tattered`/`damaged`/`mangy`/`worn out`/`SEVA`/`Intern`、
///     `raw X cutlet` / `X cutlet` / `X geyser` / `X fitting` / `X (Wielded)` / `X Single-Pack` 与材料前缀。
/// 整串永远不是目录键，而每一段本身早就在目录里（或是人名/玩家自起的标题，本就不该翻）。
/// 安全线：每段只做**整串精确反查**（可递归拆）；至少一段命中；没命中的那段必须**长得像专名**
/// （没有小写开头的词）—— `Warning - the reactor is overheating` 这种散文不会被劈成「警告 - the reactor…」。
/// 带句末标点、过长或含标签的一律不拆。不是这个形状、或没有任何一段命中时返回 null。
/proc/lang_reverse_composed_name(text, locale, depth = 0, template_checked = FALSE)
	if(!istext(text) || depth > 2 || length(text) > 100 || findtext(text, "<"))
		return null
	if(findtext(text, "\improper") || findtext(text, "\proper"))
		text = lang_strip_grammar_macros(text)
	var/text_length = length(text)
	if(!text_length)
		return null
	// 画作名（`painting - YES!YES!YES!`、`painting - Helldiver`）：标题由玩家自由命名，允许含句末标点或小写词。
	if(text_length > 11 && findtextEx(text, "painting - ") == 1)
		var/painting_title = copytext(text, 12)
		if(length(trim(painting_title)))
			var/loc_painting = lang_reverse_text_in(painting_title, locale)
			return "画作 - [loc_painting]"
	var/last_ch = text2ascii(text, text_length)
	switch(last_ch)
		if(46, 33, 63, 58, 59, 44) // . ! ? : ; ,
			return null
	// 空括号尾巴：身份卡没有职位时拼成 `silver identification card ()`。翻前半段、括号原样留下。
	if(text_length > 3 && copytext(text, text_length - 2) == " ()")
		var/head_piece = lang_composed_piece(copytext(text, 1, text_length - 2), locale, depth)
		return head_piece && "[head_piece] ()"
	// 未注册传真机（`Unregistered fax 9i9H1`）：随机字母数字 ID 原样保留，不进实参反查免刷漏翻日志。
	if(text_length > 17 && findtextEx(text, "Unregistered fax ") == 1 && !findtext(text, " ", 18))
		return "未注册传真机 [copytext(text, 18)]"
	// 打印出的安全档案纸张（`SR-2 'Lan Hong Qiu'`）：保留序号与角色名。
	if(text_length > 6 && last_ch == 39 && findtextEx(text, "SR-") == 1)
		var/static/regex/sr_paper_re = regex(@"^SR-([0-9]+) '(.+)'$")
		if(sr_paper_re.Find(text))
			return "安全记录-[sr_paper_re.group[1]] '[sr_paper_re.group[2]]'"
	// 悖论克隆体角色名（`clone of Jed Hill (Medical Doctor)` / `Clone Of ...`）：排在括号拆分之前，
	// 避免 `paren_open` 先切出 `"clone of Jed Hill"`（含小写词被拒）。
	if(text_length > 9 && findtext(text, "clone of ") == 1)
		var/clone_target = trim(copytext(text, 10))
		if(length(clone_target))
			var/loc_clone_target = lang_composed_piece(clone_target, locale, depth)
			if(loc_clone_target)
				return "[loc_clone_target]的克隆体"
			if(GLOB.i18n_identity_names?[clone_target] || lang_composed_name_like(clone_target))
				return "[clone_target]的克隆体"
		return null
	// 双手持握尾巴（twohanded 组件拼在武器名后）：先剥除、内部递归（可与材料前缀/磨利前缀组合）。
	var/has_wielded = (text_length > 10 && last_ch == 41 && copytext(text, text_length - 9) == " (Wielded)")
	// 支持嵌套括号（`Karl (Police Officer (Engineering))`）：找与末尾 `)` 配对的 ` (`。
	var/paren_open = 0
	if(!has_wielded && text_length > 4 && last_ch == 41)
		var/cand_open = lang_matching_paren_open(text)
		if(cand_open > 2 && text2ascii(text, cand_open - 1) == 32)
			paren_open = cand_open
	// 末尾单组方括号标签（`cardboard cutout [Ship Rogue]`、`Vk (as Captain) [Vk]`）。
	var/bracket_open = 0
	if(text_length > 4 && last_ch == 93)
		var/cand_br = findlasttext(text, " \[")
		if(cand_br > 1 && !findtext(text, "\[", 1, cand_br) && !findtext(text, "\]", cand_br + 2, text_length))
			bracket_open = cand_br + 1
	var/dash = findtext(text, " - ")
	var/comma_the = findtextEx(text, ", the ")
	var/comma_pos = comma_the ? 0 : findtextEx(text, ", ")
	var/colon_pos = findtextEx(text, ": ")
	var/poss_pos = findtextEx(text, "'s ")
	var/has_poss = (poss_pos > 1 && poss_pos + 3 <= text_length && !findtext(text, "\n"))
	var/packed_pos = findtextEx(text, "-packed ")
	var/has_packed = (packed_pos > 1 && packed_pos + 8 <= text_length && !findtext(text, "\n"))
	var/has_single_pack = (text_length > 12 && copytext(text, text_length - 11) == " Single-Pack")
	var/has_cutlet = (text_length > 7 && last_ch == 116 && copytext(text, text_length - 6) == " cutlet")
	var/has_fillet = (text_length > 7 && last_ch == 116 && copytext(text, text_length - 6) == " fillet")
	var/has_meat = (text_length > 5 && last_ch == 116 && copytext(text, text_length - 4) == " meat")
	var/has_geyser = (text_length > 7 && last_ch == 114 && copytext(text, text_length - 6) == " geyser")
	var/has_fitting = (text_length > 8 && last_ch == 103 && copytext(text, text_length - 7) == " fitting")
	var/has_stump = (text_length > 6 && last_ch == 112 && copytext(text, text_length - 5) == " stump")
	var/has_manual = (text_length > 7 && last_ch == 108 && copytext(text, text_length - 6) == " manual")
	var/has_bottle = (text_length > 7 && last_ch == 101 && copytext(text, text_length - 6) == " bottle")
	var/has_crate = (text_length > 6 && last_ch == 101 && (copytext(text, text_length - 5) == " crate" || copytext(text, text_length - 5) == " Crate"))
	var/has_fax_machine = (text_length > 12 && last_ch == 101 && copytext(text, text_length - 11) == " Fax Machine")
	var/has_bottle_of_pills = (text_length > 16 && last_ch == 115 && findtextEx(text, "bottle of ") == 1 && copytext(text, text_length - 5) == " pills")
	var/has_open_info = (text_length > 17 && last_ch == 110 && findtextEx(text, "Open ") == 1 && copytext(text, text_length - 11) == " Information")
	var/has_paper_title = (text_length > 9 && last_ch == 39 && findtextEx(text, "paper- '") == 1)
	var/has_paper_prefix = (findtextEx(text, "The paper- ") == 1 || findtextEx(text, "paper- ") == 1)

	var/static/list/item_prefixes = list(
		"frozen" = "冰冻",
		"super-sharpened" = "超级磨利的",
		"sharpened" = "磨利的",
		"reinforced" = "强化",
		"lightly-fried" = "微炸",
		"deep-fried" = "深炸",
		"fried" = "油炸",
		"sprinkled" = "撒糖霜",
		"burnt" = "烧焦的",
		"weakened" = "削弱的",
		"vat-grown" = "培养槽培育的",
		"decayed" = "腐坏的",
		"tattered" = "破烂的",
		"damaged" = "受损的",
		"mangy" = "破旧的",
		"shredded" = "撕碎的",
		"seamless" = "无缝",
		"unmelting" = "不融",
	)
	// 不剥冠词的物品状态前缀：避免 `"lit the fuse"` / `"empty the beaker"` 等动宾短语误触发。
	var/static/list/strict_item_prefixes = list(
		"lit" = "点燃的",
		"hollow" = "空心",
		"stable" = "稳定",
		"empty" = "空",
	)
	var/static/list/crystallizer_first_words = list(
		"Masterwork" = TRUE,
		"Supreme" = TRUE,
		"Good" = TRUE,
		"Decent" = TRUE,
		"Average" = TRUE,
		"Ok" = TRUE,
		"Poor" = TRUE,
		"Ugly" = TRUE,
		"Cracked" = TRUE,
		"Oh" = TRUE,
	)
	var/static/list/custom_food_first_words = list(
		"small" = TRUE,
		"standard" = TRUE,
		"big" = TRUE,
		"ridiculous" = TRUE,
		"monstrous" = TRUE,
	)
	var/first_space = findtext(text, " ")
	var/first_word = first_space > 1 ? copytext(text, 1, first_space) : null
	var/first_word_lower = first_word ? LOWER_TEXT(first_word) : null
	var/prefix_zh = first_word_lower ? item_prefixes[first_word_lower] : null
	var/strict_prefix_zh = first_word_lower ? strict_item_prefixes[first_word_lower] : null
	var/has_broken = (first_word_lower == "broken")
	var/has_intern = (first_word == "Intern")
	var/has_off_duty = (first_word == "Off-Duty")
	var/has_toggle = (first_word == "Toggle")
	var/has_use = (first_word == "Use")
	var/has_natural = (first_word == "Natural")
	var/has_seva = (first_word == "SEVA")
	var/has_worn_out = (first_word_lower == "worn" && findtext(text, "worn out ") == 1)
	var/has_crystal_quality = (first_word && crystallizer_first_words[first_word])
	var/has_custom_food = (first_word && custom_food_first_words[first_word])
	var/has_prefix = !isnull(prefix_zh) || !isnull(strict_prefix_zh) || has_broken || has_intern || has_off_duty || has_toggle || has_use || has_natural || has_seva || has_worn_out || has_crystal_quality || has_custom_food
	var/has_fantasy_hint = (first_space > 1) && (lang_fantasy_has_affix_hint(text, first_word_lower))

	var/mat_zh = null
	var/mat_split = 0
	if(first_space > 1 && !has_prefix && locale == (GLOB.i18n_server_locale || DEFAULT_UI_LOCALE))
		var/list/mat_table = lang_scoped_table("materials.json")
		mat_zh = mat_table?[first_word] || mat_table?[first_word_lower]
		if(mat_zh)
			mat_split = first_space
		else if(first_word_lower == "metal" || first_word_lower == "hot" || first_word_lower == "bluespace" || first_word_lower == "alien" || first_word_lower == "runed" || first_word_lower == "titanium" || first_word_lower == "plastitanium")
			var/second_space = findtext(text, " ", first_space + 1)
			if(second_space > first_space + 1)
				var/mat_two = copytext(text, 1, second_space)
				mat_zh = mat_table?[mat_two] || mat_table?[LOWER_TEXT(mat_two)]
				if(mat_zh)
					mat_split = second_space

	if(!has_wielded && !paren_open && !bracket_open && dash <= 1 && comma_the <= 1 && comma_pos <= 1 && colon_pos <= 1 && !has_poss && !has_packed && !has_prefix && !has_single_pack && !has_cutlet && !has_fillet && !has_meat && !has_geyser && !has_fitting && !has_stump && !has_manual && !has_bottle && !has_crate && !has_fax_machine && !has_bottle_of_pills && !has_open_info && !has_paper_title && !has_paper_prefix && !mat_zh && !has_fantasy_hint)
		return null
	// 整条骨架（`{0} (Machine Board)`、`{0}'s Mining Order`）比按段拆更具体：调用方没试过模板的（LANG 实参）先试一次。
	// 捕获值会回到 lang_localize_arg，但它严格更短，必然收敛。
	if(!template_checked && depth == 0)
		var/templated = lang_template_apply(text, locale)
		if(templated != text)
			return templated
	if(has_wielded)
		var/wield_head = copytext(text, 1, text_length - 9)
		var/loc_wield = lang_composed_piece(wield_head, locale, depth)
		if(loc_wield)
			return "[loc_wield]（双手持握）"
		// 专名武器或玩家自命名武器（如 `Sky Bulge (Wielded)`）：保留专名，仅本地化双手持握标记。
		if(GLOB.i18n_identity_names?[wield_head] || lang_composed_name_like(wield_head))
			return "[wield_head]（双手持握）"
		return null
	if(bracket_open)
		var/br_a = copytext(text, 1, bracket_open - 1)
		var/br_b = copytext(text, bracket_open + 1, text_length)
		var/loc_br_a = lang_composed_piece(br_a, locale, depth)
		var/loc_br_b = lang_composed_piece(br_b, locale, depth) || lang_reverse_serial_suffixed(br_b, locale)
		var/br_a_ok = !isnull(loc_br_a) || GLOB.i18n_identity_names?[br_a] || lang_composed_name_like(br_a)
		if(!br_a_ok)
			var/br_a_the = findtextEx(br_a, ", the ")
			if(br_a_the > 1 && lang_composed_name_like(copytext(br_a, 1, br_a_the)) && lang_composed_name_like(copytext(br_a, br_a_the + 6)))
				br_a_ok = TRUE
		var/br_b_ok = !isnull(loc_br_b) || GLOB.i18n_identity_names?[br_b] || lang_composed_name_like(br_b)
		if((loc_br_a || loc_br_b) && br_a_ok && br_b_ok)
			return "[loc_br_a || br_a] \[[loc_br_b || br_b]\]"
		return null
	if(has_paper_title)
		var/paper_title = copytext(text, 9, text_length)
		var/loc_paper = lang_composed_piece(paper_title, locale, depth)
		return "纸张 -《[loc_paper || paper_title]》"
	if(paren_open)
		var/piece_a = copytext(text, 1, paren_open - 1)
		var/piece_b = copytext(text, paren_open + 1, text_length)
		// 伪装/身份卡名形如 `Chloe Halford (as Captain)`、`MANGO WILLIAN (as Mango William)`。
		if(findtextEx(piece_b, "as ") == 1)
			var/disguise = trim(copytext(piece_b, 4))
			if(length(disguise))
				var/loc_as_a = lang_composed_piece(piece_a, locale, depth)
				if(!loc_as_a)
					if(!lang_composed_name_like(piece_a) && !GLOB.i18n_identity_names?[piece_a])
						return null
					loc_as_a = piece_a
				var/loc_as_b = disguise
				var/disguise_valid = FALSE
				if(GLOB.i18n_identity_names?[disguise])
					disguise_valid = TRUE
				else
					var/job_as_b = lang_localize_job_title(disguise, locale, allow_reverse_fallback = FALSE)
					if(job_as_b != disguise)
						loc_as_b = job_as_b
						disguise_valid = TRUE
					else if(findtext(disguise, " "))
						var/comp_as_b = lang_composed_piece(disguise, locale, depth)
						if(comp_as_b)
							loc_as_b = comp_as_b
							disguise_valid = TRUE
					if(!disguise_valid && lang_composed_name_like(disguise))
						disguise_valid = TRUE
				if(disguise_valid)
					var/disguise_sep = lang_contains_cjk(loc_as_b) ? "" : " "
					return "[loc_as_a] (扮作[disguise_sep][loc_as_b])"
			return null
		var/list/parts = lang_composed_pieces(list(piece_a, piece_b), locale, depth)
		if(parts)
			return "[parts[1]] ([parts[2]])"
		// 括号里常是职位/备用职称（`Zoed (Intern Medical Doctor)` / `Karl (Police Officer (Engineering))`）
		var/loc_b = lang_localize_job_title(piece_b, locale)
		if(loc_b != piece_b)
			var/loc_a = lang_composed_piece(piece_a, locale, depth)
			if(loc_a)
				return "[loc_a] ([loc_b])"
			if(lang_composed_name_like(piece_a))
				return "[piece_a] ([loc_b])"
		return null
	if(dash > 1)
		var/dash_a = copytext(text, 1, dash)
		var/dash_b = copytext(text, dash + 3)
		var/list/parts = lang_composed_pieces(list(dash_a, dash_b), locale, depth)
		if(parts)
			return "[parts[1]] - [parts[2]]"
		// `<Name> - <Job>`（通讯台授权名 `Micah DELTA - Commanding Officer`、豁免/实习职位等）
		var/loc_dash_job = lang_localize_job_title(dash_b, locale, allow_reverse_fallback = FALSE)
		if(loc_dash_job != dash_b)
			var/loc_dash_a = lang_composed_piece(dash_a, locale, depth)
			if(loc_dash_a)
				return "[loc_dash_a] - [loc_dash_job]"
			if(GLOB.i18n_identity_names?[dash_a] || lang_composed_name_like(dash_a))
				return "[dash_a] - [loc_dash_job]"
		// 监控台/分区摄像头标签（`MiniSat - Hallway Port Bow`、`Solars - Starboard Quarter`、`Commons - Night Club Aft`）
		var/loc_cam = lang_reverse_camera_area_tag(dash_a, dash_b, locale)
		if(loc_cam)
			return loc_cam
		return null
	// `<Name>, the <Job>`（悖论克隆目标 `Jed Hill, the Medical Doctor`）与 `<Name>, <Job>`：
	// 严格要求后半段命中职位域（`allow_reverse_fallback = FALSE`），避免普通逗号分句或称号（`Bojar Miasma, the Vain`）被误改。
	if(comma_the > 1)
		var/person_name = copytext(text, 1, comma_the)
		var/job_part = copytext(text, comma_the + 6)
		if(length(job_part) && (GLOB.i18n_identity_names?[person_name] || lang_composed_name_like(person_name)))
			var/loc_role = lang_localize_job_title(job_part, locale, allow_reverse_fallback = FALSE)
			if(loc_role != job_part)
				return "[person_name]，[loc_role]"
	if(comma_pos > 1)
		var/person_name = copytext(text, 1, comma_pos)
		var/job_part = copytext(text, comma_pos + 2)
		if(length(job_part) && (GLOB.i18n_identity_names?[person_name] || lang_composed_name_like(person_name)))
			var/loc_role = lang_localize_job_title(job_part, locale, allow_reverse_fallback = FALSE)
			if(loc_role != job_part)
				return "[person_name]，[loc_role]"
	// `<Name>: <Job>`（人员选择列表 `Konata Smo: Union Requisitions Officer`、`Swift Cor: Intern Emergency Damage Control Technician`）
	if(colon_pos > 1)
		var/colon_name = copytext(text, 1, colon_pos)
		var/colon_job = copytext(text, colon_pos + 2)
		if(length(colon_job) && (GLOB.i18n_identity_names?[colon_name] || lang_composed_name_like(colon_name)))
			var/loc_colon_role = lang_localize_job_title(colon_job, locale, allow_reverse_fallback = FALSE)
			if(loc_colon_role != colon_job)
				return "[colon_name]: [loc_colon_role]"
	if(has_open_info)
		var/info_mid = copytext(text, 6, text_length - 11)
		var/loc_info_mid = lang_composed_piece(info_mid, locale, depth, allow_article_strip = FALSE)
		if(loc_info_mid)
			return "打开[loc_info_mid]信息"
	if(has_bottle_of_pills)
		var/pill_singular = copytext(text, 11, text_length)
		var/loc_pill = lang_composed_piece(pill_singular, locale, depth, allow_article_strip = FALSE)
		if(loc_pill)
			return "一瓶[loc_pill]"
	if(has_cutlet)
		if(first_word_lower == "raw" && text_length > 11)
			var/cutlet_inner = copytext(text, 5, text_length - 6)
			var/loc_cutlet = lang_composed_piece(cutlet_inner, locale, depth)
			if(!loc_cutlet)
				var/job_cutlet = lang_localize_job_title(cutlet_inner, locale, allow_reverse_fallback = FALSE)
				if(job_cutlet != cutlet_inner)
					loc_cutlet = job_cutlet
			if(loc_cutlet)
				var/raw_prefix = (copytext_char(loc_cutlet, 1, 2) == "生") ? "" : "生"
				var/cutlet_suffix = (copytext_char(loc_cutlet, -1) == "肉") ? "排" : "肉排"
				return "[raw_prefix][loc_cutlet][cutlet_suffix]"
			if(lang_composed_name_like(cutlet_inner))
				return "生 [cutlet_inner] 肉排"
		else if(text_length > 7)
			var/cooked_inner = copytext(text, 1, text_length - 6)
			var/loc_cooked = lang_composed_piece(cooked_inner, locale, depth)
			if(!loc_cooked)
				var/job_cooked = lang_localize_job_title(cooked_inner, locale, allow_reverse_fallback = FALSE)
				if(job_cooked != cooked_inner)
					loc_cooked = job_cooked
			if(loc_cooked)
				var/cooked_suffix = (copytext_char(loc_cooked, -1) == "肉") ? "排" : "肉排"
				return "[loc_cooked][cooked_suffix]"
			if(lang_composed_name_like(cooked_inner))
				return "[cooked_inner] 肉排"
	if(has_fillet)
		var/fillet_head = copytext(text, 1, text_length - 6)
		var/loc_fish = lang_composed_piece(fillet_head, locale, depth, allow_article_strip = FALSE)
		if(loc_fish)
			return (copytext_char(loc_fish, -1) == "鱼") ? "[loc_fish]片" : "[loc_fish]鱼片"
	if(has_meat)
		var/meat_head = copytext(text, 1, text_length - 4)
		if(GLOB.i18n_identity_names?[meat_head] || (findtext(meat_head, " ") && lang_composed_name_like(meat_head)))
			return lang_template_text("_root.name_possessive", list(meat_head, "肉"), locale)
		var/job_meat = lang_localize_job_title(meat_head, locale, allow_reverse_fallback = FALSE)
		if(job_meat != meat_head)
			return lang_template_text("_root.name_possessive", list(job_meat, "肉"), locale)
	if(has_bottle)
		var/bottle_head = copytext(text, 1, text_length - 6)
		var/loc_bottle = lang_composed_piece(bottle_head, locale, depth, allow_article_strip = FALSE)
		if(loc_bottle)
			return "[loc_bottle]瓶"
	if(has_manual)
		var/manual_head = copytext(text, 1, text_length - 6)
		var/manual_tier_zh = ""
		if(findtextEx(manual_head, "deluxe ") == 1)
			manual_tier_zh = "豪华"
			manual_head = copytext(manual_head, 8)
		else if(findtextEx(manual_head, "extended ") == 1)
			manual_tier_zh = "扩展"
			manual_head = copytext(manual_head, 10)
		var/loc_manual = lang_composed_piece(manual_head, locale, depth, allow_article_strip = FALSE)
		if(loc_manual)
			return "[manual_tier_zh][loc_manual]手册"
	if(has_crate)
		var/crate_head = copytext(text, 1, text_length - 5)
		var/loc_crate = lang_composed_piece(crate_head, locale, depth, allow_article_strip = FALSE)
		if(!loc_crate && length(crate_head) > 3 && text2ascii(crate_head, length(crate_head)) == 115)
			loc_crate = lang_composed_piece(copytext(crate_head, 1, length(crate_head)), locale, depth, allow_article_strip = FALSE)
		if(loc_crate)
			return "[loc_crate]箱"
	if(has_fax_machine)
		var/fax_head = copytext(text, 1, text_length - 11)
		var/loc_fax_head = lang_composed_piece(fax_head, locale, depth, allow_article_strip = FALSE)
		if(loc_fax_head)
			return "[loc_fax_head]传真机"
	// 前缀判定排在所有格 `'s ` 之前：`broken Uncle Git's special reserve` / `tattered CentCom intern's uniform` /
	// `sharpened commander's sabre` 内部自带 `'s `，若先走所有格会因前缀小写而误判返回 null。
	if(has_broken)
		var/localized_rest = lang_composed_piece(copytext(text, first_space + 1), locale, depth)
		if(localized_rest)
			return lang_template_text("_root.name_broken", list(localized_rest), locale)
	if(has_intern)
		var/loc_intern = lang_localize_job_title(text, locale)
		if(loc_intern != text)
			return loc_intern
	if(has_off_duty)
		var/off_rest = copytext(text, first_space + 1)
		var/loc_off_rest = lang_localize_job_title(off_rest, locale)
		if(loc_off_rest != off_rest)
			var/loc_off_duty = lang_localize_job_title(text, locale)
			if(loc_off_duty != text)
				return loc_off_duty
	if(has_toggle)
		var/toggle_rest = copytext(text, first_space + 1)
		var/loc_toggle = lang_composed_piece(toggle_rest, locale, depth, allow_article_strip = FALSE)
		if(loc_toggle)
			return "切换[loc_toggle]"
	if(has_use)
		var/use_rest = copytext(text, first_space + 1)
		var/loc_use = lang_composed_piece(use_rest, locale, depth, allow_article_strip = FALSE)
		if(loc_use)
			return "使用[loc_use]"
	if(has_natural)
		var/nat_rest = copytext(text, first_space + 1)
		var/loc_nat = lang_composed_piece(nat_rest, locale, depth, allow_article_strip = FALSE)
		if(loc_nat)
			return "天然[loc_nat]"
	if(has_worn_out)
		var/loc_worn = lang_composed_piece(copytext(text, 10), locale, depth)
		if(loc_worn)
			return "磨损的[loc_worn]"
	if(has_seva)
		var/loc_seva = lang_composed_piece(copytext(text, first_space + 1), locale, depth)
		if(loc_seva)
			return "SEVA [loc_seva]"
	if(has_crystal_quality)
		var/loc_crystal = lang_reverse_crystallizer_name(text, locale)
		if(loc_crystal)
			return loc_crystal
	if(has_custom_food)
		var/loc_food = lang_reverse_custom_food(text, locale, depth)
		if(loc_food)
			return loc_food
	if(!isnull(prefix_zh))
		var/prefix_rest = copytext(text, first_space + 1)
		var/loc_prefixed = lang_composed_piece(prefix_rest, locale, depth)
		if(!loc_prefixed && first_word_lower == "frozen")
			loc_prefixed = lang_reverse_area_prefixed(prefix_rest, locale)
		if(loc_prefixed)
			return "[prefix_zh][loc_prefixed]"
	if(!isnull(strict_prefix_zh))
		var/strict_rest = copytext(text, first_space + 1)
		var/loc_strict = lang_composed_piece(strict_rest, locale, depth, allow_article_strip = FALSE)
		if(loc_strict)
			return "[strict_prefix_zh][loc_strict]"
	if(has_packed)
		var/packed_filling = copytext(text, 1, packed_pos)
		var/packed_container = copytext(text, packed_pos + 8)
		var/loc_container = lang_composed_piece(packed_container, locale, depth, allow_article_strip = FALSE)
		if(loc_container)
			var/loc_filling = lang_composed_piece(packed_filling, locale, depth, allow_article_strip = FALSE)
			if(!loc_filling)
				var/cap_filling = capitalize(packed_filling)
				if(cap_filling != packed_filling)
					var/cap_hit = lang_reverse_text_in(cap_filling, locale)
					if(cap_hit != cap_filling)
						loc_filling = cap_hit
			if(loc_filling)
				return "装满[loc_filling]的[loc_container]"
	if(has_geyser)
		var/geyser_head = copytext(text, 1, text_length - 6)
		var/loc_geyser = lang_composed_piece(geyser_head, locale, depth)
		if(loc_geyser)
			return "[loc_geyser]间歇泉"
	if(has_fitting)
		var/fit_head = copytext(text, 1, text_length - 7)
		var/loc_fit = lang_composed_piece(fit_head, locale, depth)
		if(loc_fit)
			return "[loc_fit]接头"
	if(has_single_pack)
		var/pack_head = copytext(text, 1, text_length - 11)
		var/localized_pack = lang_composed_piece(pack_head, locale, depth)
		if(localized_pack)
			return "[localized_pack]单件装"
	if(has_poss)
		var/owner = copytext(text, 1, poss_pos)
		var/thing = copytext(text, poss_pos + 3)
		if(thing == "Fax Machine")
			var/loc_fax_owner = lang_composed_piece(owner, locale, depth) || (lang_composed_name_like(owner) ? owner : null)
			if(loc_fax_owner)
				return lang_template_text("_root.name_possessive", list(loc_fax_owner, "传真机"), locale)
			return null
		// 个人物品的名字是小写类型名（`travel suitcase`、`lunchbox`、`left arm stump`）；Title Case 的「X's Y」多半是整个专名
		// （区域 `Dentist's Office`、`Mind's Garden`），拆开只会得到「Dentist的办公室」这种半截译文。
		var/thing_first = text2ascii(thing, 1)
		if(thing_first < 97 || thing_first > 122)
			return null
		var/localized_thing = lang_composed_piece(thing, locale, depth)
		if(!localized_thing)
			return null
		if(lang_composed_name_like(owner))
			// 主人几乎总是玩家角色名：原样保留，绝不拿去查表（角色名 `Not` 会撞上电路「非门」的 `不是`）。
			return lang_template_text("_root.name_possessive", list(owner, localized_thing), locale)
		// 小写开头的拥有者不是玩家角色名，多为生物/物品类型名（`goliath's meat`、`chasm lobstrosity's meat`、
		// `lesser Gorilla (643)'s meat`）；排除英语不定代词后直接查表组合。
		if(owner == "one" || owner == "someone" || owner == "nothing")
			return null
		var/localized_owner = lang_composed_piece(owner, locale, depth, allow_article_strip = FALSE)
		if(!localized_owner)
			return null
		return lang_template_text("_root.name_possessive", list(localized_owner, localized_thing), locale)
	// `<tree> stump` 排在所有格 `'s ` 之后：保证 `Eia Beail's left arm stump` 走肢体残肢而非树桩。
	if(has_stump)
		var/stump_head = copytext(text, 1, text_length - 5)
		var/loc_stump = lang_composed_piece(stump_head, locale, depth, allow_article_strip = FALSE)
		if(!loc_stump)
			var/lower_stump = LOWER_TEXT(stump_head)
			if(lower_stump != stump_head)
				loc_stump = lang_composed_piece(lower_stump, locale, depth, allow_article_strip = FALSE)
		if(loc_stump)
			return (copytext_char(loc_stump, -1) == "树") ? "[loc_stump]桩" : "[loc_stump]树桩"
	if(mat_zh && mat_split > 1)
		var/mat_rest = copytext(text, mat_split + 1)
		var/loc_mat_rest = lang_composed_piece(mat_rest, locale, depth)
		if(loc_mat_rest)
			return "[mat_zh][loc_mat_rest]"
	if(has_fantasy_hint)
		var/loc_fantasy = lang_reverse_fantasy_name(text, locale, depth)
		if(loc_fantasy)
			return loc_fantasy
	return null

/// 快速检测串是否可能带有 `/datum/component/fantasy` 词缀，避免对普通漏翻走全套词缀表。
/proc/lang_fantasy_has_affix_hint(text, first_word_lower)
	var/static/list/fantasy_first_words = list(
		"greater" = TRUE, "major" = TRUE, "blessed" = TRUE, "superior" = TRUE,
		"empowered" = TRUE, "honed" = TRUE, "true" = TRUE, "glorious" = TRUE, "robust" = TRUE,
		"lesser" = TRUE, "minor" = TRUE, "blighted" = TRUE, "inferior" = TRUE, "enfeebled" = TRUE,
		"rusted" = TRUE, "unsteady" = TRUE, "tragic" = TRUE, "gimped" = TRUE, "cursed" = TRUE,
		"tactical" = TRUE, "pyromantic" = TRUE, "vampiric" = TRUE,
		"aesthetic" = TRUE, "beautiful" = TRUE, "gorgeous" = TRUE, "pretty" = TRUE,
		"fugly" = TRUE, "ugly" = TRUE, "grotesque" = TRUE, "hideous" = TRUE,
		"soul-stealing" = TRUE, "soul-hungering" = TRUE, "soul-devouring" = TRUE,
		"thunderfury," = TRUE,
	)
	if(first_word_lower && fantasy_first_words[first_word_lower])
		return TRUE
	return findtextEx(text, " of ") || findtextEx(text, ", ") || findtextEx(text, " cursed with ")

/// 奇幻词缀组件（`/datum/component/fantasy`，如秘银硬币 `mythril inferior coin -1`、
/// `mythril enfeebled coin of the fool -9`）的前缀/后缀合成名本地化。
/// 严格要求剥掉词缀后的基础物品名本身能通过目录/组合名落地（不剥冠词），零散文误伤。
/proc/lang_reverse_fantasy_name(text, locale, depth)
	var/static/list/fantasy_prefixes = list(
		"Thunderfury, Blessed " = "雷霆之怒·逐风者的祝福",
		"greater " = "高等",
		"major " = "强效",
		"blessed " = "受祝福的",
		"superior " = "精良",
		"empowered " = "充能",
		"honed " = "精磨",
		"true " = "真·",
		"glorious " = "荣耀",
		"robust " = "强韧",
		"lesser " = "次级",
		"minor " = "微弱",
		"blighted " = "枯萎的",
		"inferior " = "劣质",
		"enfeebled " = "虚弱的",
		"rusted " = "生锈的",
		"unsteady " = "不稳的",
		"tragic " = "悲惨的",
		"gimped " = "残缺的",
		"cursed " = "被诅咒的",
		"tactical " = "战术",
		"pyromantic " = "烈焰",
		"vampiric " = "吸血",
		"aesthetic " = "雅致的",
		"beautiful " = "美丽的",
		"gorgeous " = "华丽的",
		"pretty " = "精致的",
		"fugly " = "丑陋无比的",
		"ugly " = "丑陋的",
		"grotesque " = "怪诞的",
		"hideous " = "骇人的",
		"soul-stealing " = "摄魂",
		"soul-hungering " = "噬魂",
		"soul-devouring " = "吞魂",
	)
	var/static/list/fantasy_suffixes = list(
		" of the Windseeker" = "逐风者之",
		" of the fool" = "愚者之",
		" of strength" = "力量之",
		" of speed" = "迅捷之",
		" of dexterity" = "敏捷之",
		" of constitution" = "体质之",
		" of intelligence" = "智力之",
		" of wisdom" = "智慧之",
		" of charisma" = "魅力之",
		" of the forest" = "森林之",
		" of the hills" = "山丘之",
		" of the plains" = "原野之",
		" of the sea" = "沧海之",
		" of the sun" = "烈阳之",
		" of the moon" = "明月之",
		" of the void" = "虚空之",
		" of the world" = "尘世之",
		" of many secrets" = "秘闻之",
		" of many tales" = "传奇之",
		" of many colors" = "斑斓之",
		" of rending" = "撕裂之",
		" of sundering" = "破甲之",
		" of the night" = "暗夜之",
		" of the day" = "白昼之",
		" of draining" = "枯竭之",
		" of burden" = "沉重之",
		" of discomfort" = "不适之",
		" of awkwardness" = "尴尬之",
		" of poor hygiene" = "邋遢之",
		" of timidity" = "怯懦之",
		" of dooting" = "吹号之",
		" of spooks" = "惊魂之",
		" of rattling" = "咔哒作响之",
		" of the bones" = "骸骨之",
		", eternally hungry" = "永饥之",
		" of the glutton" = "暴食之",
		" cursed with hunger" = "饥荒诅咒之",
		", consumer of all" = "吞噬万物之",
		" of the feast" = "盛宴之",
		", transforming" = "变形之",
		" of the polymorph" = "变身之",
		" cursed with polymorphing" = "变形诅咒之",
		", changer of all" = "万变之",
		" of changing" = "易形之",
	)
	var/working = text
	var/prefix_zh = ""
	var/suffix_zh = ""
	var/matched_any = FALSE

	// 1. 剥前缀
	for(var/pfx in fantasy_prefixes)
		if(findtextEx(working, pfx) == 1)
			prefix_zh = fantasy_prefixes[pfx]
			working = copytext(working, length(pfx) + 1)
			matched_any = TRUE
			break

	// 2. 剥后缀
	var/wlen = length(working)
	for(var/sfx in fantasy_suffixes)
		var/slen = length(sfx)
		if(wlen > slen && copytext(working, wlen - slen + 1) == sfx)
			suffix_zh = fantasy_suffixes[sfx]
			working = copytext(working, 1, wlen - slen + 1)
			wlen = length(working)
			matched_any = TRUE
			break

	// 2b. 动态后缀：`of <mob> slaying` / `of <mob> summoning` / `of <proj> shrapnel`
	if(!length(suffix_zh) && findtextEx(working, " of "))
		var/static/list/dynamic_suffixes = list(
			" slaying" = "屠戮",
			" summoning" = "召唤",
			" shrapnel" = "弹片",
		)
		for(var/dsfx in dynamic_suffixes)
			var/dslen = length(dsfx)
			if(wlen > dslen + 4 && copytext(working, wlen - dslen + 1) == dsfx)
				var/of_pos = findlasttextEx(working, " of ", wlen - dslen + 1, 1)
				if(of_pos > 1)
					var/target_part = copytext(working, of_pos + 4, wlen - dslen + 1)
					var/loc_target = lang_composed_piece(target_part, locale, depth, allow_article_strip = FALSE)
					if(loc_target)
						suffix_zh = "[dynamic_suffixes[dsfx]][loc_target]之"
						working = copytext(working, 1, of_pos)
						matched_any = TRUE
				break

	if(!matched_any || !length(working))
		return null
	var/loc_base = lang_composed_piece(working, locale, depth, allow_article_strip = FALSE)
	if(!loc_base)
		return null
	return "[prefix_zh][suffix_zh][loc_base]"

/// 结晶器（`/obj/machinery/atmospherics/components/binary/crystallizer`）产物的品质前缀合成名，
/// 涵盖全部 10 档品质与全部 17 种产物。`Good`/`Poor`/`Average`/`Ok` 等常见形容词严格限定产物名，零误翻。
/proc/lang_reverse_crystallizer_name(text, locale)
	var/static/list/quality_prefixes = list(
		"Masterwork" = "杰作级",
		"Supreme" = "顶级",
		"Good" = "优质",
		"Decent" = "良好",
		"Average" = "普通",
		"Ok" = "合格",
		"Poor" = "劣质",
		"Ugly" = "丑陋",
		"Cracked" = "裂纹",
		"Oh God why" = "天哪为什么会这样的",
	)
	var/static/list/crystallizer_products = list(
		"hyper-noblium crystal" = TRUE,
		"metal hydrogen" = TRUE,
		"healium crystal" = TRUE,
		"proto-nitrate crystal" = TRUE,
		"hot ice" = TRUE,
		"ammonia crystals" = TRUE,
		"supermatter shard" = TRUE,
		"n2o crystal" = TRUE,
		"diamond" = TRUE,
		"solid plasma" = TRUE,
		"crystal power cell" = TRUE,
		"zaukerite" = TRUE,
		"standard fuel pellet" = TRUE,
		"advanced fuel pellet" = TRUE,
		"exotic fuel pellet" = TRUE,
		"crystal foam" = TRUE,
		"nitrium crystal" = TRUE,
	)
	var/quality_zh
	var/rest
	var/unambiguous = FALSE
	if(findtextEx(text, "Oh God why ") == 1)
		quality_zh = quality_prefixes["Oh God why"]
		rest = copytext(text, 12)
		unambiguous = TRUE
	else
		var/sp = findtext(text, " ")
		if(sp <= 1)
			return null
		var/first = copytext(text, 1, sp)
		quality_zh = quality_prefixes[first]
		if(!quality_zh)
			return null
		rest = copytext(text, sp + 1)
		unambiguous = (first == "Masterwork")
	if(!length(rest))
		return null
	var/rest_clean = lang_strip_grammar_macros(rest)
	var/rest_lower = LOWER_TEXT(rest_clean)
	if(!unambiguous && !crystallizer_products[rest_lower])
		return null
	var/loc_rest = lang_reverse_text_in(rest_clean, locale)
	if(loc_rest == rest_clean && rest_lower != rest_clean)
		var/lower_hit = lang_reverse_text_in(rest_lower, locale)
		if(lower_hit != rest_lower)
			loc_rest = lower_hit
	if(loc_rest == rest_clean)
		return null
	return "[quality_zh][loc_rest]"

/// 自定义食材食物（`/datum/component/ingredients_holder`）的份量 + 首食材 + 基底食物合成名，
/// 如 `small apple vegan cake` → 「小份苹果纯素蛋糕」、`small apple pie` → 「小份苹果派」。
/proc/lang_reverse_custom_food(text, locale, depth)
	var/static/list/food_sizes = list(
		"small" = "小份",
		"standard" = "标准份",
		"big" = "大份",
		"ridiculous" = "超大份",
		"monstrous" = "巨无霸份",
	)
	// 按长度降序匹配基底食物后缀，避免 `"cake"` 抢走 `"vegan cake"` 或 `"vegan cake slice"`。
	var/static/list/food_bases = list(
		"simple fried noodles",
		"vegan cake slice",
		"boiled spaghetti",
		"hard-shell taco",
		"rootbread slice",
		"egg fried rice",
		"pizza slice",
		"bread slice",
		"okonomiyaki",
		"vegan cake",
		"cake slice",
		"pie slice",
		"sandwich",
		"bibimbap",
		"onigiri",
		"burger",
		"rollie",
		"pizza",
		"bread",
		"salad",
		"sushi",
		"cake",
		"pie",
	)
	var/sp = findtext(text, " ")
	if(sp <= 1)
		return null
	var/size_zh = food_sizes[copytext(text, 1, sp)]
	if(!size_zh)
		return null
	var/rest = copytext(text, sp + 1)
	var/rest_len = length(rest)
	if(!rest_len)
		return null
	var/matched_base = null
	for(var/base in food_bases)
		var/suffix = " [base]"
		var/suffix_len = length(suffix)
		if(rest_len > suffix_len && copytext(rest, rest_len - suffix_len + 1) == suffix)
			matched_base = base
			break
	if(!matched_base)
		return null
	// 整段食物名已收录时优先直译（`apple pie` → 「苹果派」→ 「小份苹果派」）。
	var/whole_hit = lang_composed_piece(rest, locale, depth, allow_article_strip = FALSE)
	if(whole_hit)
		return "[size_zh][whole_hit]"
	var/ing = trim(copytext(rest, 1, rest_len - length(matched_base)))
	if(!length(ing))
		return null
	var/loc_base = lang_reverse_text_in(matched_base, locale)
	if(loc_base == matched_base)
		return null
	var/loc_ing = lang_composed_piece(ing, locale, depth, allow_article_strip = FALSE)
	if(!loc_ing)
		var/job_ing = lang_localize_job_title(ing, locale, allow_reverse_fallback = FALSE)
		if(job_ing != ing)
			loc_ing = job_ing
	if(loc_ing)
		return "[size_zh][loc_ing][loc_base]"
	if(GLOB.i18n_identity_names?[ing] || lang_composed_name_like(ing))
		return "[size_zh] [ing] [loc_base]"
	return null

/// 切块器在标签边界切开后，块的两端常挂着半截装饰：`Third Degree Burns (`（后面是 `<span>中等</span>)`）、
/// `Marker Beacon Storage:`（后面是数量）、`Empty AI Shell-217:`、以及整段包在圆括号里的 `(Head of Security)` /
/// `(Lori's Mining Order)`。整串不是目录键，剥掉两端的括号/冒号/空白之后正是。
/// 列表项的前导记号同理：`<i>特质名</i> - 报告正文`（指挥部状态摘要）切块后是 ` - Due to good performance…`，
/// 站点目标的 `* 5 unique animal data`。记号后必须跟空白（`-18 bluespace crystal` 这种负数不算）。
/// 只在内层**整串精确命中**（或编号/组合名命中）时才动，装饰原样接回。
/proc/lang_reverse_edge_decorated(text, locale)
	var/static/regex/edges = regex(@"^([\s()]*(?:[-*]\s+)?)(.*?[A-Za-z].*?)([\s(:]*)$")
	// 热路径（每次整串 miss 都会到这里）：只有首尾确实挂着括号/冒号/列表记号才跑正则。
	var/text_length = length(text)
	if(!istext(text) || !text_length || text_length > 400)
		return null
	var/lead_spaces = spantext(text, " \t\n")
	if(lead_spaces >= text_length)
		return null
	var/trim_end = text_length
	while(trim_end > lead_spaces + 1)
		var/tail_ch = text2ascii(text, trim_end)
		if(tail_ch != 32 && tail_ch != 9 && tail_ch != 10)
			break
		trim_end--
	var/first = text2ascii(text, lead_spaces + 1)
	var/last = text2ascii(text, trim_end)
	// 整串（忽略首尾空白后）被成对圆括号包裹（` (Head of Security)`、`(Lori's Mining Order)`、
	// ` (Security Specialist (Science))`、` (实习生 Security Officer (Medical))`）：
	// 剥外层括号查内层后保留原首尾空白接回。
	if(first == 40 && last == 41 && trim_end - lead_spaces >= 2)
		var/trimmed_paren = copytext(text, lead_spaces + 1, trim_end + 1)
		if(lang_matching_paren_open(trimmed_paren) == 1)
			var/inner_paren = copytext(trimmed_paren, 2, length(trimmed_paren))
			var/regex/ascii_re = GLOB.i18n_ascii_letter_regex
			if(ascii_re.Find(inner_paren, 1))
				var/paren_hit = lang_reverse_text_in(inner_paren, locale)
				if(paren_hit == inner_paren)
					paren_hit = lang_localize_job_title(inner_paren, locale)
				if(paren_hit == inner_paren)
					paren_hit = lang_reverse_composed_name(inner_paren, locale) || inner_paren
				if(paren_hit == inner_paren)
					paren_hit = lang_template_apply(inner_paren, locale)
				if(paren_hit != inner_paren)
					var/lead_ws = lead_spaces ? copytext(text, 1, lead_spaces + 1) : ""
					var/tail_ws = trim_end < text_length ? copytext(text, trim_end + 1) : ""
					return "[lead_ws]([paren_hit])[tail_ws]"
	var/bullet = (first == 45 || first == 42) && text2ascii(text, lead_spaces + 2) == 32 // "- " "* "
	if(!bullet && first != 40 && first != 41 && last != 40 && last != 58) // ( ) … ( :
		return null
	if(!edges.Find(text))
		return null
	var/lead = edges.group[1]
	var/inner = edges.group[2]
	var/tail = edges.group[3]
	if(!length(lead) && !length(tail))
		return null
	var/hit = lang_reverse_text_in(inner, locale)
	if(hit == inner)
		hit = lang_reverse_serial_suffixed(inner, locale) || lang_reverse_composed_name(inner, locale)
		if(!hit)
			return null
	return "[lead][hit][tail]"

/// 「区域名 + 其余」的合成名，只剩**字符串**时（TGUI 负载、LANG 文本实参、聊天块）。atom 本身走显示边界
/// 有 lang_localize_area_prefixed_name 按 atom 拆，但空气警报把 `vent.name` 先 `sanitize()` 成字符串塞进负载
/// （`P-T Atmospheric Center 全色空气通风口 KULB2`）、防火门/卷帘/APC 的名字作 LANG 实参（`against Bar
/// emergency shutter jRulb`）之后，类型信息就没了 —— 生产服这一类单是空气警报的通风口列表就两千多次。
/// 前缀按全站区域名最长匹配（区域名后必须跟空格），区域名走它自己的显示边界；**其余部分必须也落地**才动：
/// 整串精确命中、本身已是中文（类型名在 update_name 时已译好）、或「整串命中的短语 + 单个 id token」。
/// 三条都不满足就原样返回 null —— 以区域名开头的普通句子（`Space is cold`）不会被劈成半截。
/proc/lang_reverse_area_prefixed(text, locale)
	if(!istext(text) || length(text) > 120 || findtext(text, "<"))
		return null
	var/plain = format_text(text)
	if(findtext(plain, "&") && findtext(plain, ";"))
		plain = html_decode(plain)
	var/area/prefix_area = lang_area_by_name_prefix(plain)
	if(isnull(prefix_area))
		return null
	var/area_name = format_text(prefix_area.name)
	var/rest = trim(copytext(plain, length(area_name) + 1))
	if(!length(rest))
		return null
	var/localized_rest = lang_area_prefixed_rest(rest, locale)
	if(isnull(localized_rest))
		return null
	var/localized_area = prefix_area.lang_localize_name_for_display(prefix_area.name)
	if(localized_area == prefix_area.name)
		localized_area = area_name
	if(localized_area == area_name && localized_rest == rest)
		return null
	return "[localized_area] [localized_rest]"

/// lang_reverse_area_prefixed 的「其余部分」：落得了地返回显示形态，否则 null。
/proc/lang_area_prefixed_rest(rest, locale)
	var/hit = lang_reverse_text_in(rest, locale)
	if(hit != rest)
		return hit
	var/static/regex/latin_word = regex(@"[A-Za-z]{2,}")
	var/last_space = findlasttext(rest, " ")
	var/head = last_space ? copytext(rest, 1, last_space) : rest
	var/tail = last_space ? copytext(rest, last_space) : ""
	// 已是中文（通风口的类型名在 update_name 时就翻好了）：只容许尾巴那个 id token 还是拉丁字母。
	if(lang_contains_cjk(head) && !latin_word.Find(head))
		return rest
	if(!last_space)
		return null
	hit = lang_reverse_text_in(head, locale)
	if(hit != head)
		return "[hit][tail]"
	return null

/// 组合名的一段：整串精确反查，miss 再按同样的形状递归拆（必要时剥去英文冠词）；都不行返回 null。
/proc/lang_composed_piece(piece, locale, depth, allow_article_strip = TRUE)
	piece = trim(piece)
	if(!length(piece) || GLOB.i18n_identity_names[piece])
		return null // 本局登记过的玩家角色名：保持原样（见 identity_names.dm）
	var/hit = lang_reverse_text_in(piece, locale)
	if(hit != piece)
		return hit
	. = lang_reverse_composed_name(piece, locale, depth + 1)
	if(.)
		return
	if(allow_article_strip)
		var/stripped = lang_strip_article(piece)
		if(stripped)
			hit = lang_reverse_text_in(stripped, locale)
			if(hit != stripped)
				return hit
			return lang_reverse_composed_name(stripped, locale, depth + 1)
	return null

/// 两段都翻（没命中的那段要像专名，原样保留）；一段都没命中返回 null。
/proc/lang_composed_pieces(list/pieces, locale, depth)
	var/list/result = list()
	var/hit_any = FALSE
	for(var/piece in pieces)
		var/localized = lang_composed_piece(piece, locale, depth)
		if(localized)
			hit_any = TRUE
			result += localized
		else if(lang_composed_name_like(piece))
			result += piece
		else
			return null
	return hit_any ? result : null

/// 「像专名」：每个词都不以小写字母开头（人名、型号、玩家起的画名）。散文必然带小写虚词/动词。
/proc/lang_composed_name_like(text)
	var/static/regex/lowercase_word = regex(@"(^|\s)[a-z]")
	return istext(text) && length(trim(text)) && !lowercase_word.Find(text)

/// 取一条 manual 模板键并按 locale 填参（参数已是显示形态，不再本地化）。目录缺键时退回英文骨架。
/proc/lang_template_text(key, list/fill, locale)
	var/template = lang_template(key, locale)
	if(!istext(template))
		return null
	// 单趟扫描：实参写进输出后不再参与匹配（玩家起的名字里可能恰好有 `{1}`，见 lang_interpolate）。
	var/list/out = list()
	var/pos = 1
	var/static/regex/placeholder = regex(@"\{(\d+)\}")
	// 形参不能叫 `args`：那是 DM 内置的「本 proc 实参列表」。三元也不能直接接在 `+=` 后面
	// （`out += cond ? a : b` 先算 `+=`），单独算出 piece 再追加。
	while(placeholder.Find(template, pos))
		out += copytext(template, pos, placeholder.index)
		var/arg_index = text2num(placeholder.group[1]) + 1
		var/piece = placeholder.match
		if(arg_index >= 1 && arg_index <= length(fill))
			piece = "[fill[arg_index]]"
		out += piece
		// **不能用 `placeholder.next`**：不带 "g" 标志的正则不设置它，pos 原地不动 → 死循环、列表撑爆
		// （32 位 DreamDaemon 直接 OOM）。
		pos = placeholder.index + length(placeholder.match)
	out += copytext(template, pos)
	return jointext(out, "")

/// 可见文本（剥掉 HTML 标签之后）是否含拉丁字母。标签里的 `span`/`class` 不算——
/// 否则带样式的已译中文行永远付切块税。
/proc/lang_html_visible_has_latin(html)
	var/regex/ascii_letter_regex = GLOB.i18n_ascii_letter_regex
	if(!ascii_letter_regex.Find(html, 1))
		return FALSE
	if(!findtext(html, "<"))
		return TRUE
	return ascii_letter_regex.Find(lang_strip_html_tags(html), 1)

/proc/lang_fallback_apply(text, locale)
	if(!istext(text) || !length(text))
		return text
	if(isnull(locale))
		locale = GLOB.i18n_server_locale || DEFAULT_UI_LOCALE
	if(locale == DEFAULT_UI_LOCALE)
		return text
	var/source_text = text
	var/list/cache = GLOB.i18n_fallback_cache[locale]
	if(length(text) <= I18N_FALLBACK_CACHE_MAX_LENGTH && islist(cache))
		var/list/reverse_ref = GLOB.i18n_reverse[locale]
		var/list/meta = GLOB.i18n_fallback_cache_gen[locale]
		var/meta_matches = islist(meta) && meta[2] == cache
		if(!meta_matches || meta[1] == reverse_ref)
			var/cached = cache[text]
			if(isnull(cached) && meta_matches)
				var/list/prev_cache = meta[3]
				if(islist(prev_cache))
					cached = prev_cache[text]
					if(!isnull(cached) && length(cache) < I18N_FALLBACK_CACHE_MAX)
						cache[text] = cached
			if(!isnull(cached))
				if(GLOB.i18n_log_misses)
					var/list/miss_runs = GLOB.i18n_miss_runs["fallback"] // 内联：缓存命中是热路径
					if(miss_runs?[text])
						lang_log_miss_runs(miss_runs[text], "fallback")
				return cached
	// 剥掉 BYOND 文本宏 \improper / \proper（0xFF 起头的控制字节）：模板引擎的锚匹配走 rustg，
	// 按 UTF-8 处理字符串，这些非 UTF-8 字节会被替换成 U+FFFD（显示为 ��，如「那是 ��space」）。中文无
	// 大小写，这两个宏（控制后随单词首字母大小写）本就无意义 → 直接剥除。findtext 门控让无宏的
	// 热路径（绝大多数聊天行）零额外开销。
	if(findtext(text, "\improper") || findtext(text, "\proper"))
		text = replacetext(text, "\improper ", "")
		text = replacetext(text, "\proper ", "")
		text = replacetext(text, "\improper", "")
		text = replacetext(text, "\proper", "")
	// 无拉丁字母：精确与模板都不可能命中，直接短路。
	var/regex/ascii_letter_regex = GLOB.i18n_ascii_letter_regex
	if(!ascii_letter_regex.Find(text, 1))
		return lang_fallback_cache_store(locale, source_text, text)
	// 单词/无空白串：整串精确反查仍然要跑（emote 的 `chitters.` 是目录键），但不进模板引擎
	// —— 锚长门槛下它一条也匹配不上，白跑。
	var/has_word_separator = findtext(text, " ") || findtext(text, "\t") || findtext(text, "\n")
	if(!has_word_separator)
		text = lang_localize_chain(text, locale, allow_template = FALSE)
		if(GLOB.i18n_log_misses)
			lang_log_miss_scan(text, "fallback", source_text)
		return lang_fallback_cache_store(locale, source_text, text)
	// 整串精确 → 模板逆匹配，顺序由 lang_localize_chain 统一定义。
	// **整串精确必须排在模板之前**：目录里若正好有这一整句，它是最具体的证据。否则先跑的模板
	// 引擎会被泛化骨架劫持——`It appears to {0}`、`{0} produces a {1}.` 这类三两个词的模板会
	// 吞掉任意同形句子，把捕获到的英文原样塞回中文脚手架（「它看起来像be completely inactive.」）。
	text = lang_localize_chain(text, locale, allow_template = TRUE)
	// 漏翻采集：所有层过完仍残留的多词英文 run（config I18N_LOG_MISSES 门控，见 miss_log.dm）。
	if(GLOB.i18n_log_misses)
		lang_log_miss_scan(text, "fallback", source_text)
	return lang_fallback_cache_store(locale, source_text, text)

/// 说话者是否只说**代码写好的台词**（售货机、机器、NPC），因而可以整句走目录落地。
/// 聊天框在输出层整行落地，而头顶气泡和 TTS 拿的是落地前的原文，于是出现「聊天框中文、
/// 气泡和语音英文」。玩家操控的 mob（含经无线电转播的 virtualspeaker）说的是玩家自己打的字，
/// 不能进反查链改写 —— 见 chatmessage.dm 里只对 emote 开放气泡落地的那段说明。
/proc/lang_speaker_is_scripted(atom/movable/speaker)
	if(istype(speaker, /atom/movable/virtualspeaker))
		var/atom/movable/virtualspeaker/relay = speaker
		speaker = relay.source
	if(!ismovable(speaker))
		return FALSE
	if(ismob(speaker))
		var/mob/mob_speaker = speaker
		return !mob_speaker.ckey && !mob_speaker.mind
	return TRUE

/// 落地代码台词；玩家的话原样返回。
/proc/lang_localize_scripted_speech(atom/movable/speaker, text)
	if(!lang_speaker_is_scripted(speaker))
		return text
	return lang_fallback_apply(text, GLOB.i18n_server_locale)

/// 下一句的起点：**句末标点之后**那个空格的下标（找不到返回 0）。
///
/// **必须认全角标点。** 这个 proc 的输入是「已译中文基础句 + 若干英文后缀」拼成的一整行，
/// 基础句结尾是 `。` 而不是 `.`；只认 ASCII 句号的话第一刀会切在 `contractors.` 之后，
/// 于是第一段变成「中文 + 第一条英文后缀」的混合串——它不是任何目录键，整段落不了地，
/// 而第二条后缀恰好独立成段、翻得好好的。表现就是**只有第一条后缀是英文**，
/// 很容易被误读成「那一条漏译」（实测 i18n_real_catalog ⑥c 就是这么红的）。
///
/// **返回的是标点之后的下标，不是标点自身的下标。** `findtext`/`copytext` 按**字节**计
/// （`length("。") == 3`，`length_char` 才是 1），调用侧拿「标点下标 + 1」去切会把全角标点
/// 劈成两半：前一段以半个字符收尾、后一段以两个续行字节开头，两侧都再也匹配不上目录 ——
/// 症状与「压根没切」一模一样（后缀照旧整段英文），排查时极易误判成切点没找到。
/proc/lang_next_sentence_break(text, cursor)
	var/static/list/enders = list(". ", "。 ", "! ", "！ ", "? ", "？ ")
	var/earliest = 0
	. = 0
	for(var/ender in enders)
		var/found = findtext(text, ender, cursor)
		if(!found)
			continue
		if(earliest && found >= earliest)
			continue
		earliest = found
		. = found + length(ender) - 1

/// 见 lang_localize_chain 的「多行拼接」一段。至少两行、且至少一行落地才返回，否则 null。
/// 同时支持 `\n` 与 TGUI 医疗记录/照片描述里的 `<br>`/`<br/>`/`</br>` 分行。
/proc/lang_localize_lines(text, locale, allow_template)
	if(!istext(text) || length(text) > 8192)
		return null
	var/sep
	if(findtext(text, "\n"))
		sep = "\n"
	else if(findtext(text, "<br>"))
		sep = "<br>"
	else if(findtext(text, "<br/>"))
		sep = "<br/>"
	else if(findtext(text, "</br>"))
		sep = "</br>"
	else
		return null
	var/list/lines = splittext(text, sep)
	if(length(lines) < 2)
		return null
	var/regex/ascii_letter_regex = GLOB.i18n_ascii_letter_regex
	var/hit_any = FALSE
	for(var/i in 1 to length(lines))
		var/line = lines[i]
		if(!length(line) || !ascii_letter_regex.Find(line, 1))
			continue
		var/localized = lang_localize_chain(line, locale, allow_template)
		if(localized != line)
			lines[i] = localized
			hit_any = TRUE
	return hit_any ? jointext(lines, sep) : null

/// 见 lang_localize_chain 的「多句拼接」一段。至少两句、且至少一句命中才返回，否则 null。
/// 只认含拉丁字母的句子；已经是中文的句子（模板刚翻好的那句）原样跳过。
/// `require_all = TRUE` 时要求所有含拉丁字母的句子都必须整句命中，否则返回 null。
/proc/lang_reverse_sentences_exact(text, locale, require_all = FALSE)
	if(!istext(text) || length(text) > 4096)
		return null
	// 英文多句目录条目后直接拼上已译中文句（如赏金物品描述 + ` 销售标签表明这是…`）：
	// 先整体查英文前缀，避免按句点切开后两半均无法命中完整描述键。
	if(!require_all && lang_contains_cjk(text))
		var/static/regex/en_prefix_cjk_tail = regex(@"^([\x20-\x7E]+?)(\s+[一-鿿].*)$")
		if(en_prefix_cjk_tail.Find(text))
			var/en_prefix = en_prefix_cjk_tail.group[1]
			var/prefix_hit = lang_reverse_text_in(en_prefix, locale)
			if(prefix_hit != en_prefix)
				return "[prefix_hit][en_prefix_cjk_tail.group[2]]"
	if(!findtext(text, ". ") && !findtext(text, "! ") && !findtext(text, "? ") && !findtext(text, "。 ") && !findtext(text, "！ ") && !findtext(text, "？ "))
		return null
	var/regex/ascii_letter_regex = GLOB.i18n_ascii_letter_regex
	var/list/pieces = list()
	var/start = 1
	var/cursor = 1
	var/text_length = length(text)
	while(cursor <= text_length)
		var/split = lang_next_sentence_break(text, cursor)
		if(!split)
			pieces += copytext(text, start)
			break
		pieces += copytext(text, start, split)
		start = split
		cursor = split + 1
	if(length(pieces) < 2)
		return null
	var/hit_any = FALSE
	for(var/i in 1 to length(pieces))
		var/piece = pieces[i]
		if(!ascii_letter_regex.Find(piece, 1))
			continue
		var/hit = lang_reverse_text_in(piece, locale)
		if(hit == piece)
			if(require_all)
				return null
			continue
		// 切点把空格留给了下一句：命中的那句要把前导空白接回去。
		var/lead_length = spantext(piece, " \t\n")
		pieces[i] = (lead_length ? copytext(piece, 1, lead_length + 1) : "") + hit
		hit_any = TRUE
	return hit_any ? jointext(pieces, "") : null

/// 把「基础句 + 若干整句后缀」里的后缀**逐句**落地。
///
/// 每个后缀（`" Targetable by contractors."`）各自是目录键，拼起来的整串不是。从前这里靠字面 AC
/// 的子串替换蒙混过去 —— 那一层已整层删除（见 lang_localize_chain），改为按句切开、逐句走整串
/// 精确反查：更准（没有词边界风险、不会从单词内部开火），而且天然支持「其中一句没译」——
/// 那一句保持英文，其余照译，不会像 AC 那样把半句中文塞进英文里。
///
/// 切点由 `lang_next_sentence_break` 给出（半角与全角句末标点都认）：标点连同它属于前一句，
/// 后面那个空格归下一句（中文译文自带标点，接缝不丢）。
/proc/lang_localize_sentence_suffixes(text, locale)
	if(!istext(text) || !length(text))
		return text
	var/text_length = length(text)
	if(text_length < 2)
		return lang_fallback_apply(text, locale)
	var/list/pieces = list()
	var/start = 1
	var/cursor = 1
	while(cursor <= text_length)
		var/split = lang_next_sentence_break(text, cursor)
		if(!split)
			pieces += copytext(text, start)
			break
		pieces += copytext(text, start, split)
		start = split
		cursor = split + 1
	var/list/localized = list()
	for(var/piece in pieces)
		localized += lang_fallback_apply(piece, locale)
	return jointext(localized, "")

/// `<span class='name'>` 里那一整块的本地化。只做**整串精确**反查（外加剥冠词后再试一次），
/// 不过模板引擎、不过字面 AC：这里的内容要么是类型标签（该翻），要么是玩家角色名（绝不能碰），
/// 子串替换在这么短的串上只有误伤。名字到达这里时常常已经带了 BYOND 自动补的冠词
/// （`get_voice()` 返回 `"[src]"`，引擎对非专名补 "The"）—— 而玩家角色名是专名、永不带冠词，
/// 所以「带冠词」本身就证明了它不是身份名。
/proc/lang_localize_name_chunk(text, locale)
	if(!istext(text) || !length(text) || locale == DEFAULT_UI_LOCALE)
		return text
	. = lang_reverse_text_in(text, locale)
	if(. != text)
		return
	var/stripped = lang_strip_article(text)
	if(!stripped)
		return text
	. = lang_reverse_text_in(stripped, locale)
	if(. != stripped)
		return
	// 「类型名 + 编号」（无线电导航信标 `radio navigation gigabeacon 9-222` 说话时）、区域前缀或组合名。
	// 只在剥掉冠词之后才试 —— 冠词已经证明它不是玩家角色名。
	. = lang_reverse_serial_suffixed(stripped, locale) || lang_reverse_area_prefixed(text, locale) || lang_reverse_area_prefixed(stripped, locale) || lang_reverse_composed_name(stripped, locale, template_checked = TRUE)
	if(.)
		return
	// 漏翻采集：聊天里的说话者/emote 名字整块没翻。单词名（wolf/animal）在这里最常见，
	// 而 run 采集器的多词门槛正好把它们全挡了 —— 这一类只有在这里才看得见。
	lang_log_miss_value(text, "namespan")
	return text

/// `span_tooltip()` 的提示文字住在 **HTML 属性**里（`<span data-component="Tooltip"
/// data-content="Remove surgically." class="tooltip">`），而 `lang_fallback_apply_html`
/// 按标签切块、只把标签**之间**的纯文本送去查表 —— 属性一律跳过。跳过是对的（`class`/`href`
/// 里是样式名和链接，翻了当场把配色和跳转弄坏），但 `data-content` 是个例外：它按构造就是
/// 给玩家看的散文，别处再没有第二条路径能碰到它。
///
/// 症状很有辨识度：**悬浮提示整条英文，而它锚定的那段正文是中文**（健康扫描仪的断肢/辐射/
/// 异物提示皆然，三条译文一直躺在目录里）。逐个改调用点走不通 —— `conditional_tooltip` 是
/// `#define`，且有一批提示是运行期拼出来的。
///
/// 只认 `data-content`，且只认双引号（`span_tooltip` 就是这么拼的）。内容交给与正文**同一条**
/// 落地链，理由同上：同样的散文不该因为所处位置不同而拿到不同待遇。
/proc/lang_localize_tooltip_attrs(tag, locale)
	var/at = findtext(tag, I18N_TOOLTIP_ATTR)
	if(!at)
		return tag
	var/value_start = at + length(I18N_TOOLTIP_ATTR)
	var/value_end = findtext(tag, "\"", value_start)
	if(!value_end || value_end <= value_start)
		return tag
	var/value = copytext(tag, value_start, value_end)
	var/localized = lang_fallback_apply(value, locale)
	if(localized == value)
		return tag
	return copytext(tag, 1, value_start) + localized + copytext(tag, value_end)

/// Finds the closing `>` for an HTML tag without treating a quoted `>` as the end of the tag.
///
/// PERF：原实现按**字节**推进（`copytext(html, i, i+1)` 每字节分配一个新字符串），而本 proc 是
/// `lang_fallback_apply_html` 的内循环——每条 to_chat、每个浏览器页面的**每一个标签**都要跑一遍，
/// 且跑两遍（内联 run 前置 pass + 切块器各一次）。记录台/健康扫描那种几十 KB、上千标签的页面，
/// 光这里就是几十万次字符串分配。改成用 findtext 直接跳到下一个 `>` / 引号：native 扫描、
/// 每个标签常数次调用，逐字节行为等价（引号内的 `>` 仍不算结束）。
/proc/lang_html_tag_end(html, tag_start)
	var/index = tag_start + 1
	while(TRUE)
		var/close = findtext(html, ">", index)
		if(!close)
			return
		// 取 `>` 之前最早出现的引号；没有（或在 `>` 之后）说明这个 `>` 就是标签结束。
		var/single_quote = findtext(html, "'", index)
		var/double_quote = findtext(html, "\"", index)
		var/quote_at
		if(single_quote && (!double_quote || single_quote < double_quote))
			quote_at = single_quote
		else
			quote_at = double_quote
		if(!quote_at || quote_at > close)
			return close
		// 引号先开：整段引号内容跳过（属性值里的 `>` 不是标签结束）。
		var/quote_end = findtext(html, copytext(html, quote_at, quote_at + 1), quote_at + 1)
		if(!quote_end)
			return
		index = quote_end + 1

/// 标签名允许的字符集，喂给 native 的 spantext（见下）。
#define I18N_TAG_NAME_CHARS "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
#define I18N_TAG_LEAD_WHITESPACE " \t\n"

/// Returns the name of an HTML raw-text element whose body must never be localized.
///
/// PERF：同 lang_html_tag_end——原实现逐字节 `copytext` 扫名字。`spantext(串, 字符集, 起点)`
/// 是 native 的「从起点开始有多少个连续字符属于该集合」，一次调用顶掉整个循环，零中间分配。
/proc/lang_html_raw_text_tag_name(tag)
	var/index = 2 + spantext(tag, I18N_TAG_LEAD_WHITESPACE, 2)
	var/first_character = copytext(tag, index, index + 1)
	if(first_character == "/" || first_character == "!" || first_character == "?")
		return
	var/name_end = index + spantext(tag, I18N_TAG_NAME_CHARS, index)
	var/tag_name = LOWER_TEXT(copytext(tag, index, name_end))
	switch(tag_name)
		if("script", "style", "textarea")
			return tag_name

/// 「纯排版」内联标签：夹在句子中间、不打断一句话的那些。用于把被它们切开的文本重新连成整句
/// 再查表（见 lang_localize_inline_runs）。`a` 不在内，链接文本常是独立的可点标识符。
GLOBAL_LIST_INIT(i18n_inline_tags, list(
	"b", "i", "u", "em", "strong", "span", "font", "small", "big", "sub", "sup",
))

/// 取标签名与「是否闭合标签」。`<b>`→("b", FALSE)，`</b>`→("b", TRUE)，`<br/>`→("br", FALSE)。
/proc/lang_html_tag_parts(tag)
	var/index = 2
	var/closing = FALSE
	if(copytext(tag, index, index + 1) == "/")
		closing = TRUE
		index++
	var/name_end = index + spantext(tag, I18N_TAG_NAME_CHARS, index) // PERF: native 扫名字，见 lang_html_raw_text_tag_name
	return list(LOWER_TEXT(copytext(tag, index, name_end)), closing)

/// 目录键里**夹着内联标签**的整句，切块后两半都查不到。
///
/// `lang_fallback_apply_html` 按标签切块、只把标签之间的纯文本送去查表，而目录键是照抄源码
/// 字面量的，标签就嵌在句子中间：
///   `examine_text = "There is a sticker displaying the <b>Chief Engineer's SEAL OF APPROVAL.</b>"`
/// 切出来是 "There is a sticker displaying the " 和 "Chief Engineer's SEAL OF APPROVAL." 两个
/// 半句，谁都不是目录键 → 整句回退英文，还会被字面 AC 只咬中间那个职业名（玩家看到的
/// 「There is a sticker displaying the 总工程师's SEAL OF APPROVAL」就是这么来的）。
///
/// 这里先做一遍「跨内联标签把整段文本连起来、整段精确查表」。命中就整段换成译文（内联排版
/// 随之丢失——一句完整译文远比一个加粗重要）；**没命中则原样交还给切块器**，行为与从前逐字节
/// 一致，所以这道前置 pass 不会引入新的误翻面。
/// depth 用来保证 run 不会跨出它所在的元素：闭合一个 run 之前就已打开的标签（如外层
/// `<span class='notice'>` 的 `</span>`）时，run 到此为止，外层标签仍由切块器原样输出。
/// 一段 run 的整段查表。命中返回译文；不该查或查不到返回 null（调用方原样保留）。
/// 只查**含内联标签且标签配平**的多词整段——单词段与不配平段交还切块器，避免新增误翻面。
/proc/lang_inline_run_lookup(run_text, saw_inline_tag, depth, locale)
	if(!saw_inline_tag || depth || !length(run_text))
		return null
	var/stripped = lang_strip_html_tags(run_text)
	if(!length(stripped) || !findtext(stripped, " "))
		return null
	// 走 lang_reverse_text_in 而不是直接索引 exact 表：归一表（剥标签/剥宏/大小写…）也要能命中，
	// 否则「目录键里嵌着标签、运行期送来的是裸句」那一类在这条前置 pass 上照样查不到。
	var/hit = lang_reverse_text_in(stripped, locale)
	return hit == stripped ? null : hit

/// 整行是不是「**单独一个**纯文本块、且它本身就是目录键」。
///
/// 只被整行模板 pass 用作闸门。要解决的是泛化骨架抢在整块精确查表之前命中：
/// `You feel like {0}.` 把 `<span class='notice'>You feel like you could be safe on your own.</span>`
/// 吃成「你感觉像you could be safe on your own。」——整句译文一直躺在目录里，只是轮不到。
///
/// **判据必须是「整行只有这一个文本块」，不能是「存在某个块命中」**：目录里躺着 `You can` 这类
/// 拼句碎片（当年字面 AC 那几起事故的主角），按「存在即否决」写会把**正经**跨块模板一并否掉——
/// `You can <b>examine closely</b> to learn a little more about {0}.` 的框架分落三个 chunk，
/// 只有整行 pass 够得着它，而 `You can` 恰好命中 → 模板被否 → 玩家看到「你可以 凑近细看 to learn…」。
/// 单块时切块器一定翻得动整行、模板不可能做得更好；多块时模板跨块工作，该让它赢。
/// （i18n_html_tag_keys ③ 与 i18n_real_catalog ①c2 正反两面各守一边。）
/proc/lang_line_is_single_exact_chunk(html, locale)
	var/html_length = length(html)
	var/cursor = 1
	var/seen_text = FALSE
	var/hit = FALSE
	while(cursor <= html_length)
		var/tag_start = findtext(html, "<", cursor)
		var/chunk = trim(copytext(html, cursor, tag_start || 0))
		if(length(chunk))
			if(seen_text)
				return FALSE // 多于一个文本块 → 交给整行模板
			seen_text = TRUE
			// 与 lang_inline_run_lookup 同一条安全线：只认多词整句（含逐句均命中的多句拼接）。
			hit = findtext(chunk, " ") && (lang_reverse_text_in(chunk, locale) != chunk || !isnull(lang_reverse_sentences_exact(chunk, locale, require_all = TRUE)))
		if(!tag_start)
			break
		var/tag_end = lang_html_tag_end(html, tag_start)
		if(!tag_end)
			break
		cursor = tag_end + 1
	return hit

/proc/lang_localize_inline_runs(html, locale)
	var/list/reverse = GLOB.i18n_reverse[locale] || lang_build_reverse(locale)
	if(!length(reverse))
		return null
	var/list/output = list()
	var/html_length = length(html)
	var/cursor = 1
	var/run_start = 1
	var/depth = 0
	var/saw_inline_tag = FALSE
	var/changed = FALSE

	while(cursor <= html_length)
		var/tag_start = findtext(html, "<", cursor)
		if(!tag_start)
			break
		var/tag_end = lang_html_tag_end(html, tag_start)
		if(!tag_end)
			break
		var/tag = copytext(html, tag_start, tag_end + 1)
		var/list/parts = lang_html_tag_parts(tag)
		var/tag_name = parts[1]
		var/closing = parts[2]
		var/breaks_run = TRUE
		if(tag_name in GLOB.i18n_inline_tags)
			// run 必须是某个元素的**内容**，不能跨过该元素自己的边界标签，否则整条替换会把外层
			// `<span class='notice'>…</span>` 一起吃掉、聊天配色全丢（i18n_html_tag_keys 抓的就是这个）。
			// 判据：run 至今还没有任何非空白文本时遇到的**开标签**，属于外壳而不是句子的一部分
			// —— 让它成为边界、run 从它之后重新开始；这样它的闭合标签也会在 depth==0 时收尾。
			// 已经有文本之后遇到的开标签才是句中排版（`… the <b>SEAL</b>`），吸收进 run。
			if(!closing)
				// PERF：只需判断「run 至今有没有非空白文本」，原写法为此切一份子串再 trim 一份
				// （每条聊天行的每个内联开标签两次分配）。spantext 直接在原串上数空白，无分配。
				if(run_start + spantext(html, I18N_TAG_LEAD_WHITESPACE, run_start) < tag_start)
					depth++
					saw_inline_tag = TRUE
					breaks_run = FALSE
			else if(depth)
				depth--
				saw_inline_tag = TRUE
				breaks_run = FALSE
		if(breaks_run)
			var/run_text = copytext(html, run_start, tag_start)
			var/translated = lang_inline_run_lookup(run_text, saw_inline_tag, depth, locale)
			if(translated)
				output += translated
				changed = TRUE
			else
				output += run_text
			output += tag
			run_start = tag_end + 1
			depth = 0
			saw_inline_tag = FALSE
		cursor = tag_end + 1

	var/tail = copytext(html, run_start)
	var/tail_translated = lang_inline_run_lookup(tail, saw_inline_tag, depth, locale)
	if(tail_translated)
		output += tail_translated
		changed = TRUE
	else
		output += tail

	if(!changed)
		return null
	return output.Join()

/// 仅本地化 HTML 中的 `data-content="..."` 属性（用于可见文本已全中文、仅携带 tooltip 属性的聊天/无线电行）。
/proc/lang_localize_tooltip_attrs_only(html, locale)
	var/cursor = 1
	var/at = findtext(html, I18N_TOOLTIP_ATTR, cursor)
	if(!at)
		return html
	var/attr_len = length(I18N_TOOLTIP_ATTR)
	var/list/output
	while(at)
		var/value_start = at + attr_len
		var/value_end = findtext(html, "\"", value_start)
		if(!value_end)
			break
		if(value_end > value_start)
			var/value = copytext(html, value_start, value_end)
			var/localized = lang_fallback_apply(value, locale)
			if(localized != value)
				if(!output)
					output = list()
				output += copytext(html, cursor, value_start)
				output += localized
				cursor = value_end
		at = findtext(html, I18N_TOOLTIP_ATTR, value_end + 1)
	if(!output)
		return html
	output += copytext(html, cursor)
	return output.Join()

/// Localizes visible HTML text while preserving tags, attributes, scripts, styles, and form values.
/proc/lang_fallback_apply_html(html, locale)
	if(!istext(html) || !length(html))
		return html
	if(isnull(locale))
		locale = GLOB.i18n_server_locale || DEFAULT_UI_LOCALE
	if(locale == DEFAULT_UI_LOCALE)
		return html
	var/source_html = html
	var/can_cache = length(source_html) <= I18N_FALLBACK_HTML_CACHE_MAX_LENGTH
	var/list/reverse_ref = GLOB.i18n_reverse[locale]
	if(can_cache && islist(reverse_ref) && islist(GLOB.i18n_fallback_html_cache))
		var/list/entry = GLOB.i18n_fallback_html_cache[locale]
		if(islist(entry) && entry[1] == reverse_ref && (!GLOB.i18n_log_misses || entry[6]))
			var/list/curr_html = entry[2]
			var/cached = curr_html[source_html]
			var/list/hit_miss_map = null
			if(!isnull(cached))
				hit_miss_map = entry[4]
			else
				var/list/prev_html = entry[3]
				if(islist(prev_html))
					cached = prev_html[source_html]
					if(!isnull(cached))
						hit_miss_map = entry[5]
						if(length(curr_html) < I18N_FALLBACK_HTML_CACHE_MAX)
							curr_html[source_html] = cached
							var/list/prev_recorded = hit_miss_map?[source_html]
							if(islist(prev_recorded))
								var/list/curr_miss = entry[4]
								curr_miss[source_html] = prev_recorded
			if(!isnull(cached))
				if(GLOB.i18n_log_misses)
					var/list/recorded = hit_miss_map?[source_html]
					if(islist(recorded))
						for(var/list/ev as anything in recorded)
							lang_log_miss(ev[1], ev[2], null, ev[3], ev[4], ev[5])
				return cached
	// 可见文本无拉丁字母 → 零切块。必须在 inline-run / 整行模板 / 切块循环之前。
	// 标签里的 class 名不算（否则带 span 的已译中文行永远走切块器）。
	// 有 tooltip 属性时不能直接跳过，但只需本地化 data-content 属性，跳过 inline-run / 整行模板 / 逐块切分。
	var/has_tooltip_attr = findtext(html, I18N_TOOLTIP_ATTR)
	if(!lang_html_visible_has_latin(html))
		if(!has_tooltip_attr)
			return html
		if(!findtext(html, "<script") && !findtext(html, "<style") && !findtext(html, "<textarea"))
			var/list/prev_capture_fast = GLOB.i18n_miss_capture_buf
			var/list/fast_misses = null
			if(can_cache && GLOB.i18n_log_misses)
				fast_misses = list()
				GLOB.i18n_miss_capture_buf = fast_misses
			var/fast_result = lang_localize_tooltip_attrs_only(html, locale)
			if(fast_misses)
				GLOB.i18n_miss_capture_buf = prev_capture_fast
				if(islist(prev_capture_fast) && length(fast_misses))
					prev_capture_fast += fast_misses
			if(can_cache)
				lang_fallback_html_cache_store(locale, source_html, fast_result, fast_misses)
			return fast_result
	var/list/prev_capture = GLOB.i18n_miss_capture_buf
	var/list/html_misses = null
	if(can_cache && GLOB.i18n_log_misses)
		html_misses = list()
		GLOB.i18n_miss_capture_buf = html_misses
	// 「整句被内联标签切开」的前置 pass。只对聊天行大小的片段做，且**跳过含原文本元素的文档**
	// （script/style/textarea 的内容绝不能碰）——浏览器整页走原来的切块路径。
	if(locale != DEFAULT_UI_LOCALE && length(html) <= I18N_INLINE_RUN_MAX_LENGTH \
		&& !findtext(html, "<script") && !findtext(html, "<style") && !findtext(html, "<textarea"))
		// **整串精确必须排在模板之前——这条在「整行」这个作用域上曾经漏掉。**
		// lang_localize_inline_runs 跨内联标签把整段文本连起来**整段精确查表**，是这一层里最具体
		// 的证据；而下面那条整行模板 pass 会让目录里「三两个词 + 占位符」的泛化骨架抢先命中，把
		// 捕获到的英文原样塞进中文脚手架：`You feel like {0}.` 把
		// `<span class='notice'>You feel like you could be safe on your own.</span>` 吃成
		// 「你感觉像you could be safe on your own。」——**整句译文一直都在目录里**，只是轮不到。
		// 这与 lang_localize_chain 里那条同源（见 i18n_real_catalog ①c），当时只修了块作用域。
		var/inlined = lang_localize_inline_runs(html, locale)
		if(!isnull(inlined))
			html = inlined
		// 整行模板 pass：目录模板的字面段里带着标签（如含 `<a href>` 的投票行）或被内联标签切开（如 `You can <b>...</b> to learn...`）。
		var/templated = lang_template_apply(html, locale)
		// **整串精确赢过泛化模板**，在整行作用域上同样成立。上面那条前置 pass 只管「被内联标签
		// 切开的句子」（lang_inline_run_lookup 要求 saw_inline_tag），而绝大多数聊天行是
		// `<span class='notice'>整句</span>` 这种**没被切开**的形态 —— 它本该由下面的切块器整块
		// 精确查表，却被这条整行模板 pass 抢先吃掉：`You feel like {0}.` 把
		// 「You feel like you could be safe on your own.」变成「你感觉像you could be safe on your own。」，
		// 而整句译文一直躺在目录里。
		// 闸门放在**模板已经命中之后**：只有那时才多走一趟切块扫描去确认「有没有哪一块本来就是
		// 目录键」，命中就丢掉模板结果、把这一行交还给切块器。没有模板命中的行（绝大多数）零额外开销。
		if(templated != html && !lang_line_is_single_exact_chunk(html, locale))
			html = templated
	var/list/output = list()
	var/cursor = 1
	var/html_length = length(html)
	// 上一个发出的标签是不是 `span_name()` 的开标签。聊天行里的名字被包在里面**独立成块**经过
	// 切块器：整句反查与模板引擎都碰不到它（它自己就是一整块），只剩字面 AC —— 而 AC 有多词
	// 门槛，`wolf`/`animal` 这种单词名永远捞不着，玩家看到「The wolf 说，「……」」。
	// 逐个改那 54 个 span_name() 调用点是走不完的（而且新调用点随时会加），所以在**切块器**里
	// 认这个形状：整块就是一个名字 → 走整串精确反查（含剥冠词），不经 AC。
	var/in_name_span = FALSE
	// 整行扫一次，而不是每个标签扫一次：这是每条 to_chat 的必经路径，而带 tooltip 的行是少数。
	has_tooltip_attr = locale != DEFAULT_UI_LOCALE && (has_tooltip_attr || findtext(html, I18N_TOOLTIP_ATTR))
	while(cursor <= html_length)
		var/tag_start = findtext(html, "<", cursor)
		if(!tag_start)
			output += lang_fallback_apply(copytext(html, cursor), locale)
			break
		if(tag_start > cursor)
			var/chunk = copytext(html, cursor, tag_start)
			output += in_name_span ? lang_localize_name_chunk(chunk, locale) : lang_fallback_apply(chunk, locale)
		var/tag_end = lang_html_tag_end(html, tag_start)
		if(!tag_end)
			output += lang_fallback_apply(copytext(html, tag_start), locale)
			break
		var/tag = copytext(html, tag_start, tag_end + 1)
		output += has_tooltip_attr ? lang_localize_tooltip_attrs(tag, locale) : tag
		cursor = tag_end + 1
		in_name_span = findtext(tag, "class='name'") || findtext(tag, "class=\"name\"")

		var/raw_text_tag = lang_html_raw_text_tag_name(tag)
		if(!raw_text_tag)
			continue
		var/closing_tag_start = findtext(html, "</[raw_text_tag]", cursor)
		if(!closing_tag_start)
			output += copytext(html, cursor)
			break
		output += copytext(html, cursor, closing_tag_start)
		var/closing_tag_end = lang_html_tag_end(html, closing_tag_start)
		if(!closing_tag_end)
			output += copytext(html, closing_tag_start)
			break
		output += copytext(html, closing_tag_start, closing_tag_end + 1)
		cursor = closing_tag_end + 1
	var/result = output.Join()
	if(html_misses)
		GLOB.i18n_miss_capture_buf = prev_capture
		if(islist(prev_capture) && length(html_misses))
			prev_capture += html_misses
	if(can_cache)
		lang_fallback_html_cache_store(locale, source_html, result, html_misses)
	return result

#undef I18N_FALLBACK_CACHE_MAX
#undef I18N_FALLBACK_CACHE_MAX_LENGTH
#undef I18N_FALLBACK_HTML_CACHE_MAX
#undef I18N_FALLBACK_HTML_CACHE_MAX_LENGTH
#undef I18N_INLINE_RUN_MAX_LENGTH
#undef I18N_TOOLTIP_ATTR
#undef I18N_TAG_NAME_CHARS
#undef I18N_TAG_LEAD_WHITESPACE

/// `tgui_input_list` 选项的纯显示本地化（`items_map` 保留英文原值，回传与比较均不受影响）。
/// 在常规显示链之外额外覆盖三类菜单专用形态：
///   ① `radial_menu_labels.json` / `job_titles.json` / `_state_words.json` 中的显式域菜单标签
///      （如 `Body Size`/`Gender`/`Mutant Parts`、表情键、颜色选项，避免进入 global_reverse 引发标识符碰撞）；
///   ② 变色龙外观 / ID 纹饰选择项 `"[显示名] ([icon_state])"`（如 `Admiral (centcom)`、
///      `blue banner backpack (backpack-banner blue)`）：括号内为全小写图标态标识，保留原文、翻前半段。
/proc/lang_localize_list_input_label(text)
	if(!istext(text) || !length(text))
		return text
	var/locale = GLOB.i18n_server_locale || DEFAULT_UI_LOCALE
	if(locale == DEFAULT_UI_LOCALE)
		return text
	if(GLOB.i18n_identity_names?[text])
		return text
	var/exact = lang_reverse_text_in(text, locale)
	if(exact != text)
		return exact
	var/job_hit = lang_localize_job_title(text, locale, allow_reverse_fallback = FALSE)
	if(job_hit != text)
		return job_hit
	var/list/radial_labels = lang_scoped_table("radial_menu_labels.json")
	var/scoped_hit = radial_labels?[text]
	if(istext(scoped_hit))
		return scoped_hit
	var/list/state_words = lang_state_words()
	scoped_hit = state_words?[text]
	if(istext(scoped_hit))
		return scoped_hit
	var/text_len = length(text)
	if(text_len > 4 && text2ascii(text, text_len) == 41)
		var/paren_open = lang_matching_paren_open(text)
		if(paren_open > 2 && text2ascii(text, paren_open - 1) == 32)
			var/tag = copytext(text, paren_open + 1, text_len)
			var/static/regex/icon_state_tag = regex(@"^[a-z0-9][a-z0-9_ ,-]{0,47}$")
			if(length(tag) && icon_state_tag.Find(tag))
				var/head = copytext(text, 1, paren_open - 1)
				var/loc_head = lang_localize_job_title(head, locale, allow_reverse_fallback = FALSE)
				if(loc_head == head)
					loc_head = lang_composed_piece(head, locale, 0)
				if(!loc_head)
					loc_head = radial_labels?[head]
				if(istext(loc_head) && loc_head != head)
					return "[loc_head] ([tag])"
	return lang_localize_display_name(text, exact_already_checked = TRUE)

/// Strict numeric labels such as "1.7 shots" are too short for the general template matcher.
/// Keep unit words scoped so ordinary phrases and identifiers do not become reverse keys.
/proc/lang_reverse_counted_label(text, locale)
	if(!istext(text) || !length(text) || length(text) > 80 || locale == DEFAULT_UI_LOCALE || locale != GLOB.i18n_server_locale)
		return null
	var/first = text2ascii(text)
	if(first < 48 || first > 57)
		return null
	var/static/regex/counted_label = regex(@"^([0-9]+(?:\.[0-9]+)?) ([A-Za-z][A-Za-z ]*)$")
	if(!counted_label.Find(text))
		return null
	var/number = counted_label.group[1]
	var/unit = counted_label.group[2]
	var/list/labels = lang_scoped_table("counted_labels.json")
	var/template = labels[unit]
	return istext(template) ? replacetext(template, "{0}", number) : null

/// 监控台与区域分区标签（`<分区> - <方位/位置>`，如 `MiniSat - Hallway Port Bow`、`Solars - Starboard Quarter`、
/// `Commons - Night Club Aft`、`Minisat - External Port Bow`）。严格限定已知分区前缀与已知位置/方位词，零散文误伤。
/proc/lang_reverse_camera_area_tag(prefix, location, locale)
	if(!istext(prefix) || !istext(location) || !length(prefix) || !length(location))
		return null
	var/static/list/sector_prefixes = list(
		"MiniSat" = "微卫星",
		"Minisat" = "微卫星",
		"Solars" = "太阳能阵列",
		"Commons" = "公共区",
		"Corporate" = "企业部",
		"Command" = "指挥部",
		"Security" = "安保部",
		"Medical" = "医疗部",
		"Engineering" = "工程部",
		"Science" = "科研部",
		"Cargo" = "货运部",
		"Service" = "服务部",
		"Maintenance" = "维护区",
		"Arrivals" = "抵达区",
		"Escape" = "逃生区",
	)
	var/loc_prefix = sector_prefixes[prefix]
	if(!loc_prefix)
		return null
	var/loc_place = lang_reverse_camera_location(location, locale)
	if(!loc_place)
		return null
	return "[loc_prefix] - [loc_place]"

/proc/lang_reverse_camera_location(location, locale)
	var/exact = lang_reverse_text_in(location, locale)
	if(exact != location)
		return exact
	var/static/list/directions = list(
		"Port Bow" = "左舷舰首",
		"Port Quarter" = "左舷舰尾",
		"Starboard Bow" = "右舷舰首",
		"Starboard Quarter" = "右舷舰尾",
		"Fore Central" = "前部中央",
		"Aft Central" = "后部中央",
		"Port" = "左舷",
		"Starboard" = "右舷",
		"Fore" = "前部",
		"Aft" = "后部",
		"Central" = "中央",
	)
	if(directions[location])
		return directions[location]
	var/static/list/places = list(
		"Foyer Entrance" = "门厅入口",
		"Hallway Airlock" = "走廊气闸",
		"Airlock Hallway" = "气闸走廊",
		"Corporate Offices" = "企业办公室",
		"Dressing Room" = "更衣室",
		"Night Club" = "夜店",
		"Antechamber" = "前厅",
		"Reception" = "接待处",
		"Entrance" = "入口",
		"External" = "外部",
		"Hallway" = "走廊",
		"Airlock" = "气闸",
		"Foyer" = "门厅",
		"Bar" = "酒吧",
	)
	if(places[location])
		return places[location]
	var/loc_len = length(location)
	for(var/dir_key in directions)
		var/suffix = " [dir_key]"
		var/slen = length(suffix)
		if(loc_len > slen && copytext(location, loc_len - slen + 1) == suffix)
			var/head = copytext(location, 1, loc_len - slen + 1)
			var/loc_head = places[head]
			if(!loc_head)
				var/rev_head = lang_reverse_text_in(head, locale)
				if(rev_head != head)
					loc_head = rev_head
			if(loc_head)
				if(head == "Hallway" || head == "External" || head == "Airlock")
					return "[directions[dir_key]][loc_head]"
				return "[loc_head][directions[dir_key]]"
	for(var/sub_key in places)
		var/sub_suffix = " [sub_key]"
		var/sub_len = length(sub_suffix)
		if(loc_len > sub_len && copytext(location, loc_len - sub_len + 1) == sub_suffix)
			var/sub_head = copytext(location, 1, loc_len - sub_len + 1)
			var/loc_sub_head = places[sub_head]
			if(!loc_sub_head)
				var/rev_sub = lang_reverse_text_in(sub_head, locale)
				if(rev_sub != sub_head)
					loc_sub_head = rev_sub
			if(loc_sub_head)
				return "[loc_sub_head][places[sub_key]]"
	return null

/// 高频动态数值/材料/统计 TGUI 显示模板（严格字面锚点，零散文误伤）：
///   ① AmmoWorkbench 弹药材料成本：`0.18 iron (0 to fill)`、`0.1 iron (1.7 to fill), 0.02 titanium (0.34 to fill)`；
///   ② OreSilo 材料增减日志：`-0.41 iron, -0.27 glass`；
///   ③ MODsuit / Mecha 电量比：`400 kJ of 400 kJ (100%)`、`223.60 kJ of 398.60 kJ`；
///   ④ Achievements 解锁人数与比例：`Unlocked by 50 players so far`、`1.22% compared to ...`；
///   ⑤ PlantAnalyzer / 植物检查试剂产量：`Nutriment production 4%`、`- Vitamin production 6% -`、`Fragile Carbon production 10%`。
/proc/lang_reverse_tgui_dynamic_stats(text, locale)
	if(!istext(text) || !length(text) || length(text) > 320 || locale == DEFAULT_UI_LOCALE || locale != GLOB.i18n_server_locale)
		return null
	// ① AmmoWorkbench 材料成本
	if(findtextEx(text, " to fill)"))
		var/static/regex/ammo_cost_re = regex(@"^([0-9]+(?:\.[0-9]+)?) ([a-z][a-z -]*?) \(([0-9]+(?:\.[0-9]+)?) to fill\)$")
		var/list/cost_parts = splittext(text, ", ")
		var/list/out_costs = list()
		for(var/part in cost_parts)
			if(!ammo_cost_re.Find(part))
				return null
			var/mat = ammo_cost_re.group[2]
			var/loc_mat = lang_material(mat)
			if(loc_mat == mat)
				loc_mat = lang_reverse_text_in(mat, locale)
			if(loc_mat == mat)
				return null
			out_costs += "[ammo_cost_re.group[1]] [loc_mat]（补满需 [ammo_cost_re.group[3]]）"
		return jointext(out_costs, "，")
	// ② OreSilo 材料增减列表
	var/first_ch = text2ascii(text, 1)
	if((first_ch == 43 || first_ch == 45) && length(text) >= 4)
		var/second_ch = text2ascii(text, 2)
		if(second_ch >= 48 && second_ch <= 57)
			var/static/regex/mat_delta_re = regex(@"^([+-][0-9]+(?:\.[0-9]+)?) ([a-z][a-z -]*)$")
			var/list/delta_parts = splittext(text, ", ")
			var/list/out_deltas = list()
			for(var/part in delta_parts)
				if(!mat_delta_re.Find(part))
					return null
				var/delta_mat = mat_delta_re.group[2]
				var/loc_delta_mat = lang_material(delta_mat)
				if(loc_delta_mat == delta_mat)
					return null
				out_deltas += "[mat_delta_re.group[1]] [loc_delta_mat]"
			return jointext(out_deltas, ", ")
	// ③ MODsuit / Mecha 电量比
	if(findtextEx(text, " kJ of "))
		var/static/regex/kj_ratio_re = regex(@"^([0-9]+(?:\.[0-9]+)?) kJ of ([0-9]+(?:\.[0-9]+)?) kJ(?: \(([0-9]+(?:\.[0-9]+)?)%\))?$")
		if(kj_ratio_re.Find(text))
			var/pct = kj_ratio_re.group[3]
			if(length(pct))
				return "[kj_ratio_re.group[1]] kJ / 共 [kj_ratio_re.group[2]] kJ ([pct]%)"
			return "[kj_ratio_re.group[1]] kJ / 共 [kj_ratio_re.group[2]] kJ"
	// ④ Achievements 解锁统计
	if(findtextEx(text, "Unlocked by ") == 1)
		var/static/regex/achieve_unlocked_re = regex(@"^Unlocked by ([0-9]+) players? so far$")
		if(achieve_unlocked_re.Find(text))
			return "目前已有 [achieve_unlocked_re.group[1]] 名玩家解锁"
	if(findtextEx(text, "% compared to the achievement unlocked by the most players: \""))
		var/static/regex/achieve_cmp_re = regex(@"^(Less than 0\.01|[0-9]+(?:\.[0-9]+)?)% compared to the achievement unlocked by the most players: \x22(.+?)\)?\x22$")
		if(achieve_cmp_re.Find(text))
			var/cmp_pct = achieve_cmp_re.group[1]
			var/top_name = achieve_cmp_re.group[2]
			var/loc_top = lang_reverse_text_in(top_name, locale)
			if(cmp_pct == "Less than 0.01")
				return "不足最多玩家解锁成就“" + loc_top + "”的 0.01%"
			return "为最多玩家解锁成就“" + loc_top + "”的 [cmp_pct]%"
	// ⑤ PlantAnalyzer / 植物检查试剂产量
	if(findtextEx(text, " production "))
		var/static/regex/prod_re = regex(@"^(- )?(Fragile )?([A-Za-z][A-Za-z0-9 '+-]*?) production ([0-9]+(?:\.[0-9]+)?%)( -)?$")
		if(prod_re.Find(text))
			var/reagent_name = prod_re.group[3]
			var/loc_reagent = lang_reverse_text_in(reagent_name, locale)
			if(loc_reagent == reagent_name)
				var/lower_reagent = LOWER_TEXT(reagent_name)
				if(lower_reagent != reagent_name)
					var/lower_hit = lang_reverse_text_in(lower_reagent, locale)
					if(lower_hit != lower_reagent)
						loc_reagent = lower_hit
			if(loc_reagent != reagent_name)
				var/lead_dash = prod_re.group[1] || ""
				var/fragile_zh = prod_re.group[2] ? "易逝" : ""
				var/tail_dash = prod_re.group[5] || ""
				return "[lead_dash][fragile_zh][loc_reagent]产量 [prod_re.group[4]][tail_dash]"
	return null
