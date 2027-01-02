// NovaSector 全量汉化 (i18n) —— 运行期漏翻采集器（miss logger）。
//
// 目的：把「汉化不完靠玩家截图上报」变成「日志自动收割」。全服 locale≠en 且 config
// I18N_LOG_MISSES 开启时，在两个输出边界记录**经过所有翻译层后仍是英文**的多词串：
//   1. lang_fallback_apply 出口（browse/状态栏/公告/maptext/聊天兜底）——模板引擎 + AC
//      替换后残留的连续拉丁词 run；
//   2. lang_reverse_phrase_tgui 的 miss 分支——整串反查 + 模板引擎都没命中的 TGUI 负载值。
// 产出 [log_directory]/i18n_misses.log，去重计数（首次、首次看到新调用点、10/100/1000 次时写入）。
// 离线聚合与归类（在目录=路径没接通 / 不在目录=没进抽取）见 tools/i18n/miss-scan.mjs。
//
// **可以常开在生产服**：落地缓存照常工作，不为采集绕开。一句话第一次算出来带漏翻时，把它的漏翻
// 片段记进 i18n_miss_runs（按缓存键）；之后缓存命中同一句时按表补记次数（命中点内联查 i18n_miss_runs），
// 频次照样准确，命中路径只多一次关联表查找。只有带漏翻的句子进表，量级与 i18n_miss_counts 相同。
//
// 噪音控制：run 需 ≥3 个拉丁词（或 2 词且含小写开头词——放行 "toggle safety" 类短语、
// 挡掉 "John Smith" 类人名）；单条 ≤240 字符；唯一串数量封顶防内存膨胀。玩家自己输入的
// 聊天本就不过 fallback 层（skip_i18n_fallback / i18n_player_chat_types），不会被记录。

/// 是否启用漏翻采集（默认关）。config I18N_LOG_MISSES 控制（见 config_entries.dm）。
GLOBAL_VAR_INIT(i18n_log_misses, FALSE)

/// 已记录串 -> 出现次数。运行期只增，round 结束随进程回收。
GLOBAL_LIST_EMPTY(i18n_miss_counts)
/// 累计漏翻计数事件总数（用于 HTML 落地缓存确认该 HTML 片段未触发任何 miss 记录）。
GLOBAL_VAR_INIT(i18n_miss_total_events, 0)
/// Active capture buffer during an uncached lang_fallback_apply_html() call for O(1) miss replay on HTML cache hits.
GLOBAL_VAR(i18n_miss_capture_buf)

/// 按文本保存已记录的调用点。频次按文本计数，调用点独立去重。
GLOBAL_LIST_EMPTY(i18n_miss_sites)
GLOBAL_VAR_INIT(i18n_miss_site_count, 0)

/// 来源 -> (句子键 -> 该句的漏翻 run 列表)。**只存有漏翻的句子**：缓存命中时一次查表就知道要不要补记，
/// 没有漏翻的绝大多数命中查到 null 即返回。扫过且干净的句子记在 i18n_miss_clean。见 lang_log_miss_scan。
GLOBAL_LIST_EMPTY(i18n_miss_runs)
/// 来源 -> (句子键 -> TRUE)：扫过且没有漏翻的句子，只在扫描路径上查。
GLOBAL_LIST_EMPTY(i18n_miss_clean)

// 唯一串数量**不设上限**：截断带来的唯一后果是「条数不再增长」—— 而那与「真的采干净了」表现
// 完全一样，是一种会让后续所有分析静默失真的假象。去重后的量级等于「场上出现过多少条不同的英文」，
// 单测一轮几百到几千条，生产服一局同一量级（玩家自己打的字不经这些层）；随 world 重启回收。
/// 单条记录最大长度：更长的多为玩家书写/超长拼接，截断意义不大，直接跳过。
#define I18N_MISS_MAX_LENGTH 240
/// 首次记录时附带的「整行上下文」最大长度。
#define I18N_MISS_CONTEXT_LENGTH 200
/// 每个来源最多记住多少个扫描过的句子（见 lang_log_miss_scan）。
#define I18N_MISS_SCAN_MEMO_MAX 16384
/// 超过这个长度的句子在备忘表里用 md5 作键。
#define I18N_MISS_KEY_MAX_LENGTH 512
/// 仅限制额外定位信息，超过上限时文本和频次仍照常记录。
#define I18N_MISS_SITES_PER_VALUE 8
#define I18N_MISS_SITE_MAX 32768
// token 分类（lang_i18n_token_kind 返回值）
#define I18N_TOKEN_WORD 1
#define I18N_TOKEN_NEUTRAL 2
#define I18N_TOKEN_BREAK 3

/// 首次出现、到达频次档位、首次发现新调用点时，各记录一行。
/proc/lang_log_miss(text, source, context, origin, slot, field)
	if(!istext(text) || length(text) > I18N_MISS_MAX_LENGTH)
		return
	var/n = GLOB.i18n_miss_counts[text] + 1
	GLOB.i18n_miss_counts[text] = n
	GLOB.i18n_miss_total_events = (GLOB.i18n_miss_total_events || 0) + 1
	if(islist(GLOB.i18n_miss_capture_buf))
		GLOB.i18n_miss_capture_buf += list(list(text, source, origin, slot, field))
	var/new_site = origin && lang_miss_register_site(text, source, origin, slot, field)
	if(!new_site && n != 1 && n != 10 && n != 100 && n != 1000)
		return
	var/list/event = list("n" = n, "source" = source, "text" = text)
	if(new_site)
		event["origin"] = origin
		if(!isnull(slot))
			event["slot"] = slot
		if(field)
			event["field"] = field
	if(n == 1 && context)
		event["context"] = context
	// JSON 保留正文中的换行和分隔符。旧格式由离线工具继续读取。
	WRITE_LOG("[GLOB.log_directory]/i18n_misses.log", "i18n-miss-v2 [json_encode(event)]")

/// 顶层字段名只接受简短 schema 标识符，数组及自定义键使用占位标记。
/proc/lang_miss_payload_field(section, field)
	if(!istext(field))
		return "[section]\[\]"
	var/static/list/field_cache = list()
	var/list/by_section = field_cache[section]
	if(!islist(by_section))
		by_section = alist()
		field_cache[section] = by_section
	var/cached = by_section[field]
	if(!isnull(cached))
		return cached
	var/static/regex/schema_key = regex(@"^[A-Za-z_][A-Za-z0-9_]{0,47}$")
	var/result = schema_key.Find(field) ? "[section].[field]" : "[section]\[\]"
	if(length(by_section) >= 2048)
		by_section = alist()
		field_cache[section] = by_section
	by_section[field] = result
	return result

/proc/lang_miss_register_site(text, source, origin, slot, field)
	if(GLOB.i18n_miss_site_count >= I18N_MISS_SITE_MAX)
		return FALSE
	var/list/sites = GLOB.i18n_miss_sites[text]
	if(length(sites) >= I18N_MISS_SITES_PER_VALUE)
		return FALSE
	var/site = "[source]|[origin]|[slot]|[field]"
	if(sites?[site])
		return FALSE
	if(!sites)
		sites = list()
		GLOB.i18n_miss_sites[text] = sites
	sites[site] = TRUE
	GLOB.i18n_miss_site_count++
	return TRUE

/// 剥 HTML 标签/实体用（fallback 层文本常是 HTML 片段）。
GLOBAL_VAR_INIT(i18n_miss_tag_regex, regex(@"<[^>]*>|&[#A-Za-z0-9]+;", "g"))

/// 从一段（可能含 HTML/中英混排的）文本提取「连续拉丁词 run」列表。纯函数，单测覆盖。
/// run 判定：≥3 个拉丁词，或恰 2 词且至少一词以小写字母开头；纯数字/标点 token 允许
/// 出现在 run 内部（不计词数、不留边缘）；含 CJK 或其它非拉丁字符的 token 打断 run。
/proc/lang_i18n_extract_runs(text)
	var/list/runs = list()
	if(!istext(text) || !length(text))
		return runs
	var/regex/tag_re = GLOB.i18n_miss_tag_regex
	text = tag_re.Replace(text, " ")
	text = replacetext(replacetext(text, "\n", " "), "\t", " ")
	var/list/tokens = splittext(text, " ")
	// 当前 run 的累积状态
	var/list/run_tokens = list()
	var/word_count = 0
	var/last_word_index = 0 // run_tokens 里最后一个「词」的位置（用于去掉尾部数字/标点）
	var/has_lower_start = FALSE
	for(var/token in tokens)
		var/kind = lang_i18n_token_kind(token)
		if(kind == I18N_TOKEN_WORD)
			run_tokens += token
			word_count++
			last_word_index = length(run_tokens)
			if(text2ascii(token) >= 97 && text2ascii(token) <= 122)
				has_lower_start = TRUE
			continue
		if(kind == I18N_TOKEN_NEUTRAL && word_count) // run 内部的数字/标点，边缘不收
			run_tokens += token
			continue
		// 断点（CJK/空 token/run 未开始的 neutral）：结算当前 run
		lang_i18n_flush_run(runs, run_tokens, word_count, last_word_index, has_lower_start)
		run_tokens = list()
		word_count = 0
		last_word_index = 0
		has_lower_start = FALSE
	lang_i18n_flush_run(runs, run_tokens, word_count, last_word_index, has_lower_start)
	return runs

/// token 分类：拉丁词（可含数字/'/-/尾随标点）/ 中性（纯数字标点）/ 断点（CJK、其它字符、空）。
/proc/lang_i18n_token_kind(token)
	var/len = length(token)
	if(!len)
		return I18N_TOKEN_BREAK
	var/has_alpha = FALSE
	for(var/i in 1 to len)
		var/ch = text2ascii(token, i)
		if(ch > 127) // 非 ASCII（CJK/重音等）一律断
			return I18N_TOKEN_BREAK
		if((ch >= 65 && ch <= 90) || (ch >= 97 && ch <= 122))
			has_alpha = TRUE
			continue
		if(ch >= 48 && ch <= 57)
			continue
		switch(ch)
			// 词内/句尾常见符号：' - . , ! ? ; : " ( ) %
			if(39, 45, 46, 44, 33, 63, 59, 58, 34, 40, 41, 37)
				continue
			else
				return I18N_TOKEN_BREAK
	return has_alpha ? I18N_TOKEN_WORD : I18N_TOKEN_NEUTRAL

/// 结算一个 run：去尾部中性 token，按词数门槛决定是否收进 runs。
/proc/lang_i18n_flush_run(list/runs, list/run_tokens, word_count, last_word_index, has_lower_start)
	if(!word_count || !last_word_index)
		return
	if(word_count < 3 && !(word_count == 2 && has_lower_start))
		return
	var/list/trimmed = run_tokens.Copy(1, last_word_index + 1)
	var/joined = jointext(trimmed, " ")
	if(length(joined) > I18N_MISS_MAX_LENGTH)
		joined = lang_miss_clip_words(joined, 220)
	runs += joined

/// 在词边界处将超长纯 ASCII 英文片段裁剪到 `<= max_bytes` 字节并附加省略号（结果恒 ≤ I18N_MISS_MAX_LENGTH）。
/proc/lang_miss_clip_words(text, max_bytes = 220)
	var/limit = min(max_bytes, I18N_MISS_MAX_LENGTH - 3)
	var/clipped = copytext(text, 1, limit + 2)
	var/space = findlasttext(clipped, " ")
	if(space > 1)
		clipped = copytext(clipped, 1, space)
	else
		clipped = copytext(text, 1, limit + 1)
	return "[trim(clipped)]…"

/// 超长游戏内静态文本（纸张/书籍正文等）的漏翻采集：剥标签并压平空白后截取可读预览，
/// 附带原长与短 md5 保证不超过 I18N_MISS_MAX_LENGTH（240 字节）而不被 lang_log_miss 静默丢弃。
/proc/lang_log_miss_long(text, source, origin)
	if(!GLOB.i18n_log_misses || !lang_runtime_is_ready() || !istext(text) || !length(text))
		return
	if(lang_contains_cjk(text))
		return
	var/static/regex/ascii_letter_re = regex(@"[A-Za-z]")
	if(!ascii_letter_re.Find(text))
		return
	var/regex/tag_re = GLOB.i18n_miss_tag_regex
	var/clean = tag_re.Replace(text, " ")
	var/static/regex/ws_re = regex(@"\s+", "g")
	clean = trim(ws_re.Replace(clean, " "))
	if(!length(clean) || !ascii_letter_re.Find(clean))
		return
	var/preview = clean
	if(length(clean) > 180)
		var/suffix = "… \[len=[length(text)], md5=[copytext(md5(text), 1, 9)]\]"
		var/max_bytes = I18N_MISS_MAX_LENGTH - length(suffix)
		var/clipped = copytext_char(clean, 1, 181)
		while(length(clipped) > max_bytes && length_char(clipped) > 1)
			clipped = copytext_char(clipped, 1, length_char(clipped))
		preview = "[clipped][suffix]"
	lang_log_miss(preview, source, null, origin, null, null)

/// 玩家自由输入长文本字段名：超长时视为玩家书写内容，不进 lang_log_miss_value 截断采集。
GLOBAL_LIST_INIT(i18n_miss_freetext_fields, list(
	"raw_text" = TRUE,
	"body" = TRUE,
	"comment" = TRUE,
	"note" = TRUE,
	"message" = TRUE,
	"flavor_text" = TRUE,
	"flavour_text" = TRUE,
))

/proc/lang_miss_is_freetext_field(field)
	if(!istext(field) || !length(field))
		return FALSE
	var/dot = findlasttext(field, ".")
	var/leaf = dot ? copytext(field, dot + 1) : field
	return !!GLOB.i18n_miss_freetext_fields[leaf]

/// **定点边界**的漏翻采集：与 lang_log_miss_scan 相对。
///
/// 两者的区别是「传进来的是什么」，因此闸门完全不同：
///   · `lang_log_miss_scan` 收的是**整行渲染文本**（聊天/浏览器/公告），里面混着已译中文、玩家
///     自己打的字、人名、数字，所以必须先抽「连续拉丁词 run」再按多词门槛过滤 —— 否则日志会被
///     人名和界面碎片淹掉。代价是**单词漏翻整类看不见**。
///   · 这个收的是**一个语义单元的完整值**（一个 name、一个 LANG 实参、一个模板捕获值）。调用点
///     已经确定了「这就是一段该被翻译的显示文本」，所以不抽 run、不设多词门槛 —— 而现在剩下的
///     主要缺口恰恰是单词名（显示边界的 `wrench`/`beaker`、LANG 实参里的状态词），旧采集器结构
///     性地看不到它们，于是「采集结果很干净」是假象。
///
/// 闸门只挡**形态上不可能是文案**的值：标识符（含 `_` 或 `/`、全大写常量）、无字母串、含 CJK
/// （已经译了）、超长（玩家书写）。单词小写名一律放行 —— 那正是要看的那一类。
/// `origin` 是调用点能提供的最强线索（显示边界给 `src.type`），直接决定该往哪张表补。
///
/// 调用很频繁（聊天里每个人名实参都会走到），所以判定结果要记住：记过的值只计数，判为「不是文案」
/// 的值进一张有上限的表，下次直接跳过，不再逐字符检查。
/proc/lang_log_miss_value(text, source, origin, slot, field)
	if(!GLOB.i18n_log_misses || !lang_runtime_is_ready() || !istext(text))
		return
	var/length_of_text = length(text)
	if(length_of_text < 2)
		return
	var/logged_text = text
	if(length_of_text > I18N_MISS_MAX_LENGTH)
		if(lang_miss_is_freetext_field(field))
			return
		for(var/i in 1 to length_of_text)
			if(text2ascii(text, i) > 127)
				return
		var/prefix = copytext(text, 1, 221)
		if(!lang_miss_value_candidate(prefix))
			return
		logged_text = "[copytext(text, 1, 216)]…"
	if(!isnull(GLOB.i18n_miss_counts[logged_text]))
		lang_log_miss(logged_text, source, null, origin, slot, field)
		return
	var/static/list/rejected = alist()
	if(rejected[logged_text])
		return
	if(logged_text == text && !lang_miss_value_candidate(text))
		if(length(rejected) < I18N_MISS_SCAN_MEMO_MAX)
			rejected[text] = TRUE
		return
	lang_log_miss(logged_text, source, null, origin, slot, field)

/// 「这个值有没有可能是玩家可见文案」的形态判据。见 lang_log_miss_value。
/proc/lang_miss_value_candidate(text)
	var/has_alpha = FALSE
	var/has_lower = FALSE
	var/length_of_text = length(text)
	for(var/i in 1 to length_of_text)
		var/ch = text2ascii(text, i)
		if(ch > 127) // 非 ASCII：含 CJK/重音 → 要么已经译了，要么不是英文文案
			return FALSE
		if(ch >= 97 && ch <= 122)
			has_alpha = TRUE
			has_lower = TRUE
			continue
		if(ch >= 65 && ch <= 90)
			has_alpha = TRUE
			continue
		switch(ch)
			// 标识符特征：下划线、斜杠（类型路径）、`#`（ref）、`=`（属性串）
			if(95, 47, 35, 61)
				return FALSE
			else
				continue
	if(!has_alpha)
		return FALSE
	// 全大写且无空格：`SOUTH`/`CENTCOM`/`BB_EMOTE_SAY` 展开后那类常量。多词全大写标题
	// （"CRYSTAL DELAMINATION IMMINENT"）含空格，仍然收。
	if(!has_lower && !findtext(text, " "))
		return FALSE
	// 非文案协议/快捷键短 token：货币单位 "cr"、"null"、无线电频道前缀 ":h"、组合键 "ShiftF"
	if(text == "cr" || text == "null")
		return FALSE
	var/static/regex/protocol_token = regex(@"^(?::[a-z]{1,3}|(?:Shift|Ctrl|Alt)[A-Z0-9])$")
	if(protocol_token.Find(text))
		return FALSE
	// 纯数值+SI/游戏计量单位读数（如 `101.34 kPa`、`747.416 MeV`、`570 kW`、`0.00 moles`、`0.50 x`、`50 cr`）
	var/static/regex/si_unit_re = regex(@"^\s*(?:(?:\{0\})?[-+]?[0-9]+(?:\.[0-9]+)?|\{0\})\s*(?:kPa|Pa|MPa|K|mol|moles|MeV|keV|GeV|eV|kW|MW|GW|W|mJ|kJ|MJ|GJ|J|Hz|kHz|MHz|RPM|GQ|TB|GB|MB|KB|B|m|cm|mm|kg|g|u|cl|mL|L|cm3|s|ms|cr|x)\s*$")
	if(si_unit_re.Find(text))
		return FALSE
	// 倍率读数（`x2.5`）与密码盘/定时掩码（`CODE: *----`、`TIME: 180--`）
	var/static/regex/multiplier_or_keypad_re = regex(@"^\s*(?:x[0-9]+(?:\.[0-9]+)?|(?:CODE|TIME):\s*[0-9*-]+)\s*$")
	if(multiplier_or_keypad_re.Find(text))
		return FALSE
	return TRUE

/// 输出边界的漏翻采集：对（已过全部翻译层的）文本提取残留英文 run 并记录。
///
/// **每个不同的句子最多扫一次**：扫描结果（含「没有漏翻」）按 `key` 记进 i18n_miss_runs，同一句再出现
/// 时只查表计数。落地缓存放不下的输入（超长页面、缓存已满后的新句子）每次都会
/// 重算翻译，若每次也重扫，采集就成了热路径上的固定开销。超长 key 存 md5，不存原文。备忘表满了就不再
/// 扫新句子：宁可少采，也不拖慢。
/proc/lang_log_miss_scan(text, source, key, origin, field)
	// 目录尚未完成预热（bootstrap 或初始化中断）时不记录，避免把已译词条误记为漏翻风暴。
	if(!lang_runtime_is_ready())
		return
	// 有效 run 至少有两个词；无任何分隔符时避免 regex.Replace + splittext 分配。
	if(!istext(text) || (!findtext(text, " ") && !findtext(text, "\t") && !findtext(text, "\n")))
		return
	var/list/by_key = lang_miss_table(GLOB.i18n_miss_runs, source)
	var/list/clean = lang_miss_table(GLOB.i18n_miss_clean, source)
	key = lang_miss_key(istext(key) ? key : text)
	if(clean[key])
		return
	var/list/known_runs = by_key[key]
	if(known_runs)
		lang_log_miss_runs(known_runs, source, origin, field)
		return
	if(length(by_key) + length(clean) >= I18N_MISS_SCAN_MEMO_MAX)
		return
	// 整行做上下文：剥掉标签与多余空白，截断到可读长度（日志一行装得下、又足够认出是哪句话）。
	var/regex/tag_regex = GLOB.i18n_miss_tag_regex
	var/context = trim(tag_regex.Replace(text, " "))
	if(length_char(context) > I18N_MISS_CONTEXT_LENGTH)
		context = copytext_char(context, 1, I18N_MISS_CONTEXT_LENGTH + 1) + "…"
	var/list/runs = lang_i18n_extract_runs(text)
	for(var/run in runs)
		lang_log_miss(run, source, context, origin, null, field)
	if(length(runs))
		by_key[key] = runs
	else
		clean[key] = TRUE

/proc/lang_log_miss_runs(list/runs, source, origin, field)
	for(var/run in runs)
		lang_log_miss(run, source, null, origin, null, field)

/proc/lang_miss_table(list/root, source)
	var/list/by_key = root[source]
	if(!islist(by_key))
		by_key = alist()
		root[source] = by_key
	return by_key

/// 备忘表的键：短句用原文（与落地缓存同键），长文本用 md5。
/proc/lang_miss_key(text)
	return length(text) > I18N_MISS_KEY_MAX_LENGTH ? md5(text) : text

#undef I18N_TOKEN_WORD
#undef I18N_TOKEN_NEUTRAL
#undef I18N_TOKEN_BREAK
#undef I18N_MISS_MAX_LENGTH
#undef I18N_MISS_CONTEXT_LENGTH
#undef I18N_MISS_SCAN_MEMO_MAX
#undef I18N_MISS_KEY_MAX_LENGTH
#undef I18N_MISS_SITES_PER_VALUE
#undef I18N_MISS_SITE_MAX
