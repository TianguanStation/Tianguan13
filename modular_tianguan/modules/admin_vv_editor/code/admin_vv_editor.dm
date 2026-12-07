/// 天关管理员变量面板。读取和写入沿用原版 VV 的对象与字段保护。
/proc/tianguan_vv_docs()
	var/static/list/docs = list(
		// —— 基础 ——
		"name" = list("名称", "显示名称；玩家检视、手上提示、右键菜单里看到的文字", "基础"),
		"desc" = list("描述", "检视时显示的说明文字", "基础"),
		"gender" = list("性别", "NEUTER(0) / MALE(1) / FEMALE(2) / PLURAL(3)", "基础"),
		"real_name" = list("真实姓名", "人名的真实值，name 会被伪装覆盖时用这个", "基础"),
		"ckey" = list("Ckey", "玩家的规范账号名（小写、无标点）", "基础"),
		"key" = list("Key", "客户端原始账号名", "基础"),
		"client" = list("客户端", "玩家连接对象；null=没人控制", "基础"),
		"loc" = list("所在位置", "turf 或容器；null=不在世界里", "基础"),
		"contents" = list("内容物", "里面的东西（只读）", "基础"),
		"type" = list("类型路径", "对象的编译期类型，例如 /obj/item/gun", "基础"),
		"datum_flags" = list("Datum 标志", "DF_VAR_EDITED / DF_ISPROCESSING 等", "基础"),
		// —— 外观 ——
		"icon" = list("图标文件", "dmi 路径，例如 'icons/obj/items.dmi'；点击当前路径可选择图标文件", "外观"),
		"icon_state" = list("图标状态", "该 dmi 里的 state 名；下拉菜单会列出当前 dmi 的图态", "外观"),
		"icon_angle" = list("图标旋转", "顺时针旋转角度（度）；负数逆时针", "外观"),
		"base_icon_state" = list("基础图标状态", "update_icon 时拼状态名的前缀", "外观"),
		"dir" = list("朝向", "1=北 2=南 4=东 5=东北 6=东南 8=西 9=西北 10=西南", "外观"),
		"layer" = list("图层", "同 plane 内的绘制层，越大越靠前（见 GAME_PLANE 对应的 layer 常量）", "外观"),
		"plane" = list("平面", "FLOAT_PLANE(-32767) / GAME_PLANE(0) / ABOVE_GAME_PLANE 等", "外观"),
		"alpha" = list("透明度", "0 全透明 ~ 255 不透明", "外观"),
		"color" = list("着色", "颜色字符串 #RRGGBB / 颜色名 / 色彩矩阵", "外观"),
		"pixel_x" = list("像素偏移 X", "相对格子的像素偏移，正数向右", "外观"),
		"pixel_y" = list("像素偏移 Y", "正数向上", "外观"),
		"pixel_w" = list("副像素偏移 W", "斜向偏移用", "外观"),
		"pixel_z" = list("副像素偏移 Z", "斜向偏移用", "外观"),
		"transform" = list("变换矩阵", "matrix()：缩放/旋转/平移", "外观"),
		"invisibility" = list("隐形等级", "0=可见；INVISIBILITY_OBSERVER 等数值越高越不可见", "外观"),
		"mouse_opacity" = list("鼠标不透明度", "0=点不到 1=只见精灵处可点 2=整格可点", "外观"),
		"render_target" = list("渲染目标", "配合 render_source 做平面分离", "外观"),
		"render_source" = list("渲染来源", "标记名，把另一平面的内容画到自己身上", "外观"),
		"appearance_flags" = list("外观标志", "KEEP_TOGETHER / KEEP_APART / RESET_COLOR 等", "外观"),
		"blocks_emissive" = list("遮挡自发光", "TRUE 会挡住 emissive 覆盖层", "外观"),
		"overlays" = list("覆盖层", "叠在自己身上的图像（只读）", "外观"),
		"underlays" = list("底层", "画在下面的图像（只读）", "外观"),
		"filters" = list("滤镜", "模糊/描边/发光等滤镜列表（只读）", "外观"),
		"maptext" = list("地图文字", "直接显示在图上的文字（HTML）", "外观"),
		"maptext_width" = list("地图文字宽", "像素宽度", "外观"),
		"maptext_height" = list("地图文字高", "像素高度", "外观"),
		// —— 物理 / 交互 ——
		"density" = list("阻挡", "TRUE=挡人挡子弹；FALSE=可穿过", "物理"),
		"anchored" = list("锚定", "TRUE=推不动", "物理"),
		"opacity" = list("不透明", "TRUE=阻挡视线", "物理"),
		"explosion_resistance" = list("抗爆", "0~100，越高越抗炸", "物理"),
		"atom_flags" = list("原子标志", "挡光/挡风/可挂载等位标志", "物理"),
		"flags_1" = list("标志组 1", "INITIALIZED / PREVENT_CLOSE_CONTAINER / ON_BORDER 等", "物理"),
		"pass_flags" = list("通过标志", "PASSMOB / PASSGLASS / PASSGRILLE 等", "物理"),
		"movement_type" = list("移动类型", "GROUND / FLYING / FLOATING / VENTCRAWLING 等", "物理"),
		"throwforce" = list("投掷伤害", "被投掷时造成的伤害", "物理"),
		"throw_speed" = list("投掷速度", "1~10，越大飞得越快", "物理"),
		"throw_range" = list("投掷距离", "最大投掷格数", "物理"),
		"body_position" = list("体位", "STANDING / LYING / SITTING", "物理"),
		// —— 物品 ——
		"w_class" = list("体积", "1=TINY 2=SMALL 3=NORMAL 4=BULKY 5=HUGE（WEIGHT_CLASS_*）", "物品"),
		"slot_flags" = list("穿戴槽位", "ITEM_SLOT_HEAD/OCLOTHING/GLOVES/SHOES/BELT/BACK/... 位标志", "物品"),
		"worn_slot_flags" = list("持有时占用", "拿在手上/戴着时占用的槽位位标志", "物品"),
		"force" = list("近战伤害", "挥击伤害；0=无伤害", "物品"),
		"item_flags" = list("物品标志", "HANDSLOT_EQUIPPED / ABSTRACT / BEING_THROWN 等", "物品"),
		"obj_flags" = list("物品标志组", "USABLE / ONFLOOR_ICON / IS_ONTOP 等", "物品"),
		"equip_sound" = list("穿戴音效", "音频文件路径；「可填值」可列出 sound/ 下全部音效", "物品"),
		"hitsound" = list("命中音效", "打中时播放的音效文件", "物品"),
		"drop_sound" = list("掉落音效", "松手落地时的音效", "物品"),
		"pickup_sound" = list("捡起音效", "捡起时的音效", "物品"),
		"materials" = list("材料", "assoc：材料类型 → 数量", "物品"),
		"stock_parts" = list("零件", "assoc：零件类型 → 实例", "物品"),
		"armor" = list("护甲", "assoc：melee/bullet/laser/energy/bomb/bio/rad/fire/acid → 抗性", "物品"),
		"is_edible" = list("可食用", "TRUE=可以吃", "物品"),
		"attack_verb_continuous" = list("连击动词", "连续攻击时的动词列表（\"bashed\" 等）", "物品"),
		"attack_verb_simple" = list("单次动词", "单次攻击时的动词列表", "物品"),
		"sharpness" = list("锋利度", "SHARP_EDGED / SHARP_POINTY / SHARP_NONE", "物品"),
		"max_integrity" = list("最大耐久", "损坏条上限", "物品"),
		"obj_integrity" = list("当前耐久", "0 时触发破坏", "物品"),
		"resistance_flags" = list("抗性标志", "FIRE_PROOF / LAVA_PROOF / INDESTRUCTIBLE 等", "物品"),
		// —— 生物 ——
		"health" = list("生命值", "当前血量", "生物"),
		"maxHealth" = list("最大生命", "血量上限", "生物"),
		"stat" = list("状态", "CONSCIOUS(0) / UNCONSCIOUS(1) / DEAD(2) / HARD_CRIT / SOFT_CRIT", "生物"),
		"nutrition" = list("营养", "0~550；低于 NUTRITION_LEVEL_HUNGRY(150) 会饿", "生物"),
		"lying_angle" = list("躺下角度", "躺下时的旋转角度（度）", "生物"),
		"combat_mode" = list("战斗模式", "TRUE=处于战斗姿态", "生物"),
		"status_flags" = list("状态标志", "CANSTUN / CANKNOCKDOWN / GODMODE 等", "生物"),
		"mobility_flags" = list("行动能力", "MOVE / STAND / PICKUP / USE / UI / EQUIP 位标志", "生物"),
		"blood_volume" = list("血液量", "BLOOD_VOLUME_NORMAL(560) / BLOOD_VOLUME_OKAY / BLOOD_VOLUME_BAD 等", "生物"),
		"see_invisible" = list("可见隐形等级", "能看到多少隐形等级的东西", "生物"),
		"see_in_dark" = list("暗视", "黑暗中能看多远（0~8）", "生物"),
		"name_tag" = list("名字标签", "头顶显示的名字标签", "生物"),
		"usegun_icon" = list("持枪图标", "HUD 上的持枪图标状态", "生物"),
		"incapacitated" = list("失能", "TRUE=无法行动（只读）", "生物"),
		"resting" = list("休息中", "TRUE=躺/坐在地上", "生物"),
		"buckled" = list("被固定", "绑在床/椅子上的对象", "生物"),
		"handcuffed" = list("被铐", "戴手铐时的物品", "生物"),
		"legcuffed" = list("被绑腿", "脚镣物品", "生物"),
		"lying" = list("躺下", "TRUE=躺着", "生物"),
		"crawling" = list("爬行", "TRUE=爬行状态", "生物"),
		// —— 声音 / 特效 ——
		"attack_sound" = list("攻击音效", "攻击时播放的音频文件", "特效"),
		"fire_sound" = list("开火音效", "枪械开火音效文件", "特效"),
		"reload_sound" = list("装弹音效", "换弹音效文件", "特效"),
		"sound_override" = list("音效覆盖", "强制替换默认音效的路径", "特效"),
		"volume" = list("音量", "0~100", "特效"),
		"light_range" = list("光照半径", "格数；0=不发光", "特效"),
		"light_power" = list("光照强度", "0~1 常用，可更高", "特效"),
		"light_color" = list("光照颜色", "颜色字符串或 LIGHT_COLOR_* 常量", "特效"),
		"light_on" = list("光照开关", "TRUE=亮着", "特效"),
		"light_sound" = list("开关灯音效", "灯开关时的音效", "特效"),
		"vis_flags" = list("可见性标志", "VIS_INHERIT_ID / VIS_INHERIT_PLANE 等", "基础"),
		"vis_contents" = list("可见内容", "把别的对象显示在自己身上（只读）", "基础"),
		"screen_loc" = list("屏幕坐标", "HUD/屏幕对象的位置字符串", "基础"),
		"glide_size" = list("滑动步长", "每 tick 移动像素，影响移动平滑度", "基础"),
		"bound_x" = list("碰撞盒 X", "碰撞盒左边界偏移", "基础"),
		"bound_y" = list("碰撞盒 Y", "碰撞盒下边界偏移", "基础"),
		"bound_width" = list("碰撞盒宽", "碰撞盒宽度（像素）", "基础"),
		"bound_height" = list("碰撞盒高", "碰撞盒高度（像素）", "基础"),
		"step_x" = list("步进 X", "像素级移动偏移", "基础"),
		"step_y" = list("步进 Y", "像素级移动偏移", "基础"),
		"speed" = list("移动延迟", "每步的延迟；0=最快", "基础"),
		"inertia" = list("惯性", "被推动时的滑行惯性", "基础"),
		"throwing" = list("投掷中", "TRUE=正在被投掷", "基础"),
		"fingerprintslast" = list("最后指纹", "最近留下的指纹条目", "基础"),
		"suit_fibers" = list("纤维", "衣服纤维痕迹", "基础"),
		"blood_DNA" = list("血迹 DNA", "assoc：血型 → DNA", "基础"),
		"siemens_coefficient" = list("导电系数", "0=绝缘 1=正常 更高=更导电", "物品"),
		"heat_protection" = list("耐热", "0~1，抗高温", "物品"),
		"cold_protection" = list("耐寒", "0~1，抗低温", "物品"),
		"body_parts_covered" = list("覆盖部位", "HEAD/CHEST/LEGS/ARMS 位标志", "物品"),
		"clothing_flags" = list("服装标志", "THICKMATERIAL / VOICE_MODIFIED 等", "物品"),
		"flags_inv" = list("隐藏标志", "HIDEHAIR / HIDEFACE / HIDEEARS 等", "物品"),
		"strip_delay" = list("被扒耗", "被扒下所需时间（分秒）", "物品"),
		"equip_delay_self" = list("自己穿耗时", "分秒", "物品"),
		"armor_type" = list("护甲类型", "MELEE/BULLET/LASER/ENERGY/BOMB/BIO/RAD/FIRE/ACID", "物品"),
		"allowed" = list("可容纳", "可放进这个容器的类型路径列表", "物品"),
		"chambered" = list("膛内子弹", "枪膛里的弹药实例", "物品"),
		"magazine" = list("弹匣", "当前弹匣实例", "物品"),
		"internal_magazine" = list("内置弹匣", "内置弹匣实例或 null", "物品"),
		"fire_delay" = list("射速", "两次射击的间隔（分秒）", "物品"),
		"projectile_type" = list("弹丸类型", "发射的 /obj/projectile 类型路径", "物品"),
		"fire_modes" = list("射击模式", "assoc 或列表：SEMI/BURST/FULL_AUTO", "物品"),
		"can_suppress" = list("可装消音", "TRUE=可装消音器", "物品"),
		"suppressed" = list("已消音", "TRUE=已装消音器", "物品"),
		"trigger_guard" = list("扳机防护", "NONE / SECURITY / ARMED 等", "物品"),
		"weapon_weight" = list("武器重量", "WEAPON_LIGHT / MEDIUM / HEAVY", "物品"),
		"recoil" = list("后坐力", "0~1 的散布系数", "物品"),
		"use_power" = list("耗电模式", "IDLE_POWER_USE / ACTIVE_POWER_USE / NO_POWER_USE", "机械"),
		"idle_power_usage" = list("待机耗电", "瓦特", "机械"),
		"active_power_usage" = list("工作耗电", "瓦特", "机械"),
		"circuit" = list("电路板", "这台机器的电路板实例", "机械"),
		"panel_open" = list("面板打开", "TRUE=维护面板开着", "机械"),
		"locked" = list("锁定", "TRUE=面板锁着", "机械"),
		"operating" = list("运行中", "TRUE=正在工作", "机械"),
		"machine_stat" = list("机械状态", "BROKEN / NOPOWER / MAINT 位标志", "机械"),
		"reagents" = list("试剂容器", "体内/物品里的化学物质容器", "生物"),
		"internal_organs" = list("内脏", "器官实例列表（只读）", "生物"),
		"species" = list("物种", "/datum/species 实例", "生物"),
		"dna" = list("DNA", "DNA 条目", "生物"),
		"job" = list("职业", "当前职业名", "生物"),
		"mind" = list("意识", "意识实例；null=没有玩家意识", "生物"),
		"has_limbs" = list("有肢体", "TRUE=四肢健全", "生物"),
		"wear_id" = list("佩戴的 ID", "腰带上挂的 ID 卡", "生物"),
		"back" = list("背包位", "背上装备的物品", "生物"),
		"held_items" = list("手持物品", "assoc：手位 → 物品", "生物"),
		"overeatduration" = list("暴食计时", "连续进食累计值", "生物"),
		"drunkenness" = list("醉酒度", "0~100", "生物"),
		"fire_stacks" = list("着火层数", ">0 时在燃烧", "生物"),
		"emissive" = list("自发光", "TRUE=不受光照影响", "特效"),
		"light_flags" = list("光照标志", "LIGHT_ROTATE / LIGHT_PIXEL_ATTENUATION 等", "特效"),
		"light_angle" = list("光照角度", "扇形光的张角", "特效"),
		"filter_data" = list("滤镜数据", "滤镜参数（只读）", "特效"),
		"vars" = list("全部变量表", "这个对象所有变量的原始表（只读）", "基础"),
		"parent_type" = list("父类型", "上一级基类路径", "基础"),
		"tag" = list("标签", "BYOND 的 tag，可被 find 按名字找到", "基础"),
		"weak_reference" = list("弱引用", "指向这个对象的弱引用", "基础"),
		"icon_file" = list("图标文件名", "部分对象缓存图标文件路径", "外观"),
		"smoothing_flags" = list("平滑标志", "SMOOTH_BORDER / SMOOTH_CORNERS 等", "外观"),
		"smoothing_groups" = list("平滑分组", "同类贴图之间自动拼边", "外观"),
		"canSmoothWith" = list("可拼边类型", "能和自己拼边的类型列表", "外观"),
		"no_gravity" = list("无重力", "TRUE=不受重力影响", "物理"),
		"can_be_hit" = list("可被击中", "TRUE=能被弹丸命中", "物理"),
		"can_hold" = list("可持物", "能装什么东西的列表", "物品"),
		"max_heat_protection_temperature" = list("耐温上限", "超过会受伤", "物品"),
		"occupant" = list("占用者", "机器里关着的对象", "机械"),
		"max_mob_size" = list("最大容纳", "能装进去的最大体积", "机械"),
		"paralyzed" = list("麻痹时长", "剩余麻痹时间（分秒）", "生物"),
		"stunned" = list("眩晕时长", "剩余眩晕时间（分秒）", "生物"),
		"knocked_down" = list("倒地时长", "剩余倒地时间（分秒）", "生物"),
		"light_height" = list("光照高度", "高度偏移", "特效"),
		"mob_light" = list("随身光", "跟着 mob 走的光源", "特效"),
		"particles" = list("粒子", "粒子效果数据", "特效"),
		"suffix" = list("后缀", "显示在名字后面的文字（如“（已改装）”）", "外观"),
		"unique_reskin" = list("可改装外观", "TRUE=能用改皮工具改外观", "外观"),
		"current_skin" = list("当前外观", "改皮后的外观名", "外观"),
		"worn_icon" = list("穿戴图标", "穿在身上时用的 dmi", "外观"),
		"worn_icon_state" = list("穿戴图标状态", "穿在身上时的 state", "外观"),
		"inhand_icon_state" = list("手持图标状态", "拿在手上时的 state", "外观"),
		"lefthand_file" = list("左手 dmi", "左手手持图集", "外观"),
		"righthand_file" = list("右手 dmi", "右手手持图集", "外观"),
		"mob_overlay_icon" = list("穿戴覆盖层", "穿在身上时叠加的图集", "外观"),
		"bloody_icon" = list("血迹图标", "沾血时叠加的 state", "物品"),
		"zone_selected" = list("当前目标部位", "瞄准的身体部位（head/chest/…）", "生物"),
		"canmove" = list("可移动", "TRUE=当前允许移动", "生物"),
		"hud_used" = list("HUD", "当前使用的 HUD 定义", "生物"),
		"bodyparts" = list("肢体", "assoc：部位 → 肢体对象", "生物"),
		"organs" = list("器官", "assoc：槽位 → 器官", "生物"),
		"hand_bodyparts" = list("手部肢体", "assoc：手位 → 手部对象", "生物"),
		"metabolism_efficiency" = list("代谢效率", "化学代谢速度倍率", "生物"),
		"last_mind" = list("上一个意识", "死亡/转移后保留的意识", "生物"),
		"hal_living_icon" = list("HA 图标", "Human Appearance 兼容层图标", "生物"),
		"climbable" = list("可攀爬", "TRUE=能翻越", "物理"),
		"damage_deflection" = list("偏转阈值", "低于此伤害直接无效", "物理"),
		"can_buckle" = list("可固定", "TRUE=能绑人", "物理"),
		"buckle_lying" = list("绑定后躺下", "TRUE=绑上就是躺姿", "物理"),
		"baseturfs" = list("基础地形", "被破坏后回落的地形类型", "地形"),
		"turf_flags" = list("地形标志", "NOJAUNT / UNUSED_TRANSIT_TURF 等", "地形"),
		"initial_gas_mix" = list("初始气体", "例如 \"o2=22;n2=82\" 这样的气体配比字符串", "地形"),
		"explosion_block" = list("抗爆阻挡", "0~N，挡爆炸强度", "地形"),
		"broken" = list("已破坏", "TRUE=地形被打坏", "地形"),
		"burnt" = list("已烧毁", "TRUE=地形被烧过", "地形"),
		"atmos_adjacent_turfs" = list("相邻地形", "用于大气扩散（只读）", "地形"),
		"area_flags" = list("区域标志", "VALID_TERRITORY / NO_TELEPORT 等", "区域"),
		"requires_power" = list("需要供电", "TRUE=这个区域会耗电", "区域"),
		"power_equip" = list("设备供电", "TRUE=设备用电走本区域", "区域"),
		"power_light" = list("照明供电", "TRUE=灯光用电走本区域", "区域"),
		"power_environ" = list("环境供电", "TRUE=大气用电走本区域", "区域"),
		"ambience" = list("环境音", "区域背景音列表", "区域"),
		"metabolization_rate" = list("代谢速率", "每 tick 代谢多少单位", "试剂"),
		"overdose_threshold" = list("过量阈值", "超过会开始过量反应", "试剂"),
		"addiction_threshold" = list("成瘾阈值", "超过会上瘾", "试剂"),
		"taste_description" = list("味道", "喝下去/吃下去时的味觉描述", "试剂"),
		"taste_mult" = list("味觉强度", "1 为正常，0.5 更淡", "试剂"),
		"dupe_mode" = list("重复模式", "COMPONENT_DUPE_* 组合", "组件"),
		"dupe_type" = list("去重类型", "同类型即视为重复", "组件"),
		"component_flags" = list("组件标志", "COMPONENT_INCOMPATIBLE 等", "组件"),
		"in_use" = list("使用中", "TRUE=正被某个流程占用", "物理"),
		"turned_on" = list("已开启", "TRUE=开关在开的位置", "物理"),
		"turned_off" = list("已关闭", "TRUE=开关在关的位置", "物理"),
		"icon_on" = list("开启图标", "通电/开启时用的 state", "外观"),
		"icon_off" = list("关闭图标", "断电/关闭时用的 state", "外观"),
		"on_cooldown" = list("冷却中", "TRUE=还在冷却，不能再用", "机械"),
		"on_fail" = list("失败回调", "失败时执行的 proc 路径", "机械"),
		"l_hand" = list("左手物品", "左手拿的东西", "生物"),
		"r_hand" = list("右手物品", "右手拿的东西", "生物"),
		"thrown_by" = list("投掷者", "把它扔出去的对象", "基础"),
	)
	return docs

/// 全部自动词条的合并表（分块存放，运行期合并一次并缓存）
/proc/tianguan_vv_auto_lookup()
	var/static/list/merged
	if(!merged)
		merged = list()
		for(var/list/chunk in tianguan_vv_auto_chunks())
			merged += chunk
	return merged

/// 这个变量的值类型（只看值本身，稳定：数字就是数字，不会因为等于 1 变成开关）
/datum/tianguan_vv_editor/proc/value_kind(value)
	if(isnull(value))
		return "null"
	if(isnum(value))
		return "num"
	if(istext(value))
		return "text"
	if(islist(value))
		return "list"
	if(ispath(value))
		return "path"
	if(isicon(value))
		return "icon"
	if(isfile(value))
		return "file"
	if(isdatum(value))
		return "datum"
	return "text"

/// 仅通过游戏资源目录挑选图标或音频文件。
/proc/tianguan_vv_resource_paths(root, list/extensions)
	var/static/list/cache = list()
	if(cache[root])
		return cache[root]

	var/list/found = list()
	var/list/directories = list(root)
	for(var/position = 1, position <= length(directories), position++)
		var/directory = directories[position]
		for(var/entry in flist(directory))
			if(copytext(entry, -1) == "/")
				directories += directory + entry
				continue
			var/lowered = lowertext(entry)
			for(var/extension in extensions)
				if(copytext(lowered, -length(extension)) == extension)
					found += directory + entry
					break
	cache[root] = sort_list(found)
	return cache[root]

/datum/tianguan_vv_editor
	var/datum/target
	/// A non-null field selects a list belonging to the target. Route entries index nested lists.
	var/list_field
	var/list/list_route
	/// Values in the last list payload. Do not apply delayed actions to a replacement list or row.
	var/list/displayed_list
	var/list/displayed_rows
	var/list/changed = list()

/datum/tianguan_vv_editor/New(datum/target, list_field, list/list_route)
	src.target = target
	src.list_field = list_field
	src.list_route = list_route || list()

/datum/tianguan_vv_editor/Destroy()
	target = null
	list_route = null
	displayed_list = null
	displayed_rows = null
	return ..()

/datum/tianguan_vv_editor/ui_status(mob/user, datum/ui_state/state)
	if(!user?.client?.holder || QDELETED(target))
		return UI_CLOSE
	return UI_INTERACTIVE

/datum/tianguan_vv_editor/ui_state(mob/user)
	return ADMIN_STATE(R_NONE)

/datum/tianguan_vv_editor/ui_close()
	qdel(src)

/datum/tianguan_vv_editor/ui_interact(mob/user, datum/tgui/ui)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "TianGuanVVEditor")
		ui.set_autoupdate(FALSE)
		ui.open()

/datum/tianguan_vv_editor/proc/can_read_field(field)
	if(QDELETED(target) || !istext(field) || !(field in target.vars))
		return FALSE
	if(field in list("vars", "type", "parent_type", "tag") || findtext(field, "__") == 1)
		return FALSE
	return target.can_vv_get(field)

/datum/tianguan_vv_editor/proc/can_write_field(client/actor, field)
	return check_rights_for(actor, R_VAREDIT) && can_read_field(field) && vv_varname_lockcheck(field, actor)

/datum/tianguan_vv_editor/proc/options_for(field, kind)
	switch(field)
		if("dir")
			if(kind == "num")
				return list(
					list("value" = "1", "label" = "北"), list("value" = "2", "label" = "南"),
					list("value" = "4", "label" = "东"), list("value" = "5", "label" = "东北"),
					list("value" = "6", "label" = "东南"), list("value" = "8", "label" = "西"),
					list("value" = "9", "label" = "西北"), list("value" = "10", "label" = "西南"),
				)
		if("icon_state")
			if((kind == "text" || kind == "null") && can_read_field("icon") && target.vars["icon"])
				return icon_states(target.vars["icon"])
	if((kind == "text" || kind == "null") && (findtext(field, "color") || findtext(field, "colour")))
		return list("#FFFFFF", "#000000", "#FF0000", "#00FF00", "#0000FF",
			"#FFFF00", "#FF00FF", "#00FFFF", "#FF7F00", "#7F00FF",
			"#808080", "#C0C0C0", "#8B4513", "#2F4F4F", "#FFC0CB")
	return null

/datum/tianguan_vv_editor/proc/resource_directory(field, kind)
	if(field == "icon" && (kind in list("icon", "file", "null")))
		return "icons/"
	if((kind == "file" || kind == "null") && (findtext(field, "sound") || findtext(field, "audio")))
		return "sound/"
	return null

/datum/tianguan_vv_editor/proc/display_value(value, kind)
	switch(kind)
		if("null")
			return "null"
		if("list")
			return "list([length(value)])"
		if("datum")
			var/datum/as_datum = value
			return "[as_datum.type]  [REF(as_datum)]"
	return "[value]"

/// Resolve each list again through the owner's visible field before accessing the final list.
/datum/tianguan_vv_editor/proc/list_layers()
	if(!can_read_field(list_field))
		return null
	var/list/current = target.vars[list_field]
	if(!islist(current))
		return null
	var/list/layers = list(current)
	for(var/index in list_route)
		if(!isalist(current) && isnum(index) && index > length(current))
			return null
		current = current[index]
		if(!islist(current))
			return null
		layers += list(current)
	return layers

/datum/tianguan_vv_editor/proc/can_write_list(client/actor, list/layers)
	if(!length(layers) || !can_write_field(actor, list_field))
		return FALSE
	for(var/list/layer as anything in layers)
		if(!IS_NORMAL_LIST(layer) || isalist(layer))
			return FALSE
	return TRUE

/datum/tianguan_vv_editor/ui_static_data(mob/user)
	if(list_field || QDELETED(target))
		return null

	var/list/sections = list(
		"基础" = list(), "外观" = list(), "物理" = list(), "物品" = list(),
		"生物" = list(), "机械" = list(), "地形" = list(), "区域" = list(),
		"试剂" = list(), "组件" = list(), "特效" = list(), "其它" = list(),
	)
	var/list/docs = tianguan_vv_docs()
	var/list/auto_docs = tianguan_vv_auto_lookup()
	for(var/field in target.vars)
		if(!can_read_field(field))
			continue
		var/list/doc = docs[field]
		var/label = doc ? doc[1] : auto_docs[field]
		var/group = doc ? doc[3] : "其它"
		var/hint = doc ? doc[2] : (label ? "自动组合译名（由变量名拆词拼接，可能不够准确）" : "")
		sections[group] += list(list(
			"name" = field,
			"label" = label || "",
			"hint" = hint,
			"known" = !!label,
		))

	var/list/groups = list()
	for(var/group in sections)
		if(length(sections[group]))
			groups += list(list("name" = group, "vars" = sections[group]))
	return list("groups" = groups)

/datum/tianguan_vv_editor/ui_data(mob/user)
	if(QDELETED(target))
		return
	var/client/actor = user?.client
	if(list_field)
		return list_data(actor)

	var/list/data = list(
		"target" = list("name" = "[target]", "type" = "[target.type]", "ref" = REF(target)),
		"can_edit" = check_rights_for(actor, R_VAREDIT),
	)
	if(isatom(target))
		var/icon/flat = getFlatIcon(target)
		if(flat)
			data["preview"] = icon2base64(flat)

	var/list/values = list()
	for(var/field in target.vars)
		if(!can_read_field(field))
			continue
		var/value = target.vars[field]
		var/kind = value_kind(value)
		var/editable = can_write_field(actor, field)
		values[field] = list(
			"kind" = kind,
			"value" = display_value(value, kind),
			"editable" = editable && !(kind in list("list", "datum", "icon", "file")),
			"pick_resource" = editable && !!resource_directory(field, kind),
			"changed" = !!changed[field],
			"openable" = (kind == "datum" || kind == "list"),
			"options" = options_for(field, kind),
		)
	data["values"] = values
	return data

/datum/tianguan_vv_editor/proc/list_data(client/actor)
	var/list/layers = list_layers()
	var/can_edit = can_write_list(actor, layers)
	var/list/rows = list()
	var/list/values = list()
	var/list/entries = list()
	displayed_list = length(layers) ? layers[length(layers)] : null
	if(isalist(displayed_list))
		for(var/key, value in displayed_list)
			rows += list(list("index" = key, "value" = value, "label" = "[key]"))
	else
		for(var/position in 1 to length(displayed_list))
			var/key = displayed_list[position]
			var/value
			if(IS_NORMAL_LIST(displayed_list) && !isnull(key) && IS_VALID_ASSOC_KEY(key))
				value = displayed_list[key]
			var/has_value = !isnull(value)
			rows += list(list(
				"index" = has_value ? key : position,
				"value" = has_value ? value : key,
				"label" = has_value ? "[position] · [key]" : "#[position]",
			))
	for(var/number in 1 to length(rows))
		var/list/row = rows[number]
		var/value = row["value"]
		var/kind = value_kind(value)
		values["[number]"] = list(
			"kind" = kind,
			"value" = display_value(value, kind),
			"editable" = can_edit && !(kind in list("list", "datum", "icon", "file")),
			"openable" = (kind == "datum" || kind == "list"),
		)
		entries += list(list("name" = "[number]", "label" = row["label"], "known" = TRUE))

	displayed_rows = rows
	return list(
		"target" = list("name" = "[target] · [list_field]", "type" = "/list", "ref" = displayed_list ? REF(displayed_list) : null),
		"groups" = list(list("name" = "列表", "vars" = entries)),
		"values" = values,
		"can_edit" = can_edit,
		"can_add" = can_edit,
		"list_unavailable" = isnull(displayed_list),
	)

/datum/tianguan_vv_editor/proc/selected_list_row(list/current, name)
	if(!istext(name) || current != displayed_list)
		return null
	var/position = text2num(name)
	if(!isnum(position) || position != round(position) || position < 1 || position > length(displayed_rows))
		return null
	var/list/row = displayed_rows[position]
	var/index = row["index"]
	if((!isalist(current) && isnum(index) && index > length(current)) || current[index] != row["value"])
		return null
	return row

/// Replace the changed list through the original field setter. Copying also keeps failed edits atomic.
/datum/tianguan_vv_editor/proc/write_list(client/actor, list/layers, index, value)
	if(!can_write_list(actor, layers))
		return FALSE
	var/list/current = layers[length(layers)]
	var/list/replacement = current.Copy()
	replacement[index] = value
	for(var/depth in length(list_route) to 1 step -1)
		var/list/ancestor = layers[depth]
		var/list/copy = ancestor.Copy()
		copy[list_route[depth]] = replacement
		replacement = copy
	return write_field(actor, list_field, replacement, index)

/datum/tianguan_vv_editor/proc/write_field(client/actor, field, value, index)
	if(!can_write_field(actor, field))
		return FALSE
	var/old_text = index == null ? display_value(target.vars[field], value_kind(target.vars[field])) : null
	if(target.vv_edit_var(field, value) == FALSE)
		return FALSE

	changed[field] = TRUE
	var/description
	if(!isnull(index))
		description = "修改了 [target] 的 [field] 列表项 [index]"
	else
		var/current = target.vars[field]
		description = "将 [target] 的 [field] 从 [old_text] 改为 [display_value(current, value_kind(current))]"
	log_world("### VarEdit by [key_name(actor)]: [description]")
	log_admin("[key_name(actor)] [html_encode(description)]")
	var/admin_message = "[key_name_admin(actor)] [html_encode(description)]"
	message_admins(admin_message)
	admin_ticket_log(target, admin_message)
	SEND_GLOBAL_SIGNAL(COMSIG_GLOB_VAR_EDIT, list(target, field, TRUE))
	return TRUE

/datum/tianguan_vv_editor/ui_act(action, list/params, datum/tgui/ui, datum/ui_state/state)
	. = ..()
	if(.)
		return
	var/mob/user = ui.user
	var/client/actor = user?.client
	if(!actor?.holder || QDELETED(target))
		return FALSE

	if(action == "refresh")
		ui.send_full_update()
		return FALSE
	if(action == "open_vv")
		actor.debug_variables(target)
		return FALSE

	var/field = params["name"]
	var/list/layers
	var/list/current_list
	var/list/row
	var/current
	if(list_field)
		layers = list_layers()
		if(!length(layers))
			return TRUE
		current_list = layers[length(layers)]
		if(current_list != displayed_list)
			to_chat(user, span_warning("列表已变化，请刷新后再试。"))
			return TRUE
		if(action != "add_var")
			row = selected_list_row(current_list, field)
			if(!row)
				to_chat(user, span_warning("列表已变化，请刷新后再试。"))
				return TRUE
			current = row["value"]
	else if(can_read_field(field))
		current = target.vars[field]
	else
		return FALSE

	if(action == "open_value")
		var/datum/tianguan_vv_editor/nested
		if(islist(current))
			if(list_field)
				nested = new(target, list_field, list_route + list(row["index"]))
			else
				nested = new(target, field)
		else if(isdatum(current))
			var/datum/inspected = current
			if(!QDELETED(inspected))
				nested = new(inspected)
		if(nested)
			nested.ui_interact(user)
		return FALSE

	if(list_field ? !can_write_list(actor, layers) : !can_write_field(actor, field))
		return FALSE

	var/succeeded = FALSE
	switch(action)
		if("set_var")
			var/list/parsed = tianguan_vv_parse(params["value"], value_kind(current))
			if(parsed)
				succeeded = list_field ? write_list(actor, layers, row["index"], parsed["value"]) : write_field(actor, field, parsed["value"])
		if("add_var")
			if(!list_field || !istext(params["key"]))
				return FALSE
			var/new_key = trim(params["key"])
			var/list/parsed = tianguan_vv_parse(params["value"], "null")
			if(new_key && parsed)
				succeeded = write_list(actor, layers, new_key, parsed["value"])
		if("pick_resource")
			if(list_field)
				return FALSE
			var/kind = value_kind(current)
			var/directory = resource_directory(field, kind)
			if(!directory)
				return FALSE
			var/list/candidates = tianguan_vv_resource_paths(directory, directory == "icons/" ? list(".dmi") : list(".ogg", ".wav", ".mp3"))
			var/selection = tgui_input_list(actor, "选择资源文件", "变量面板", candidates)
			if(!selection || QDELETED(src) || QDELETED(ui) || !can_write_field(actor, field) || target.vars[field] != current)
				return FALSE
			if(selection in candidates)
				var/resource = fcopy_rsc(file(selection))
				if(resource)
					succeeded = write_field(actor, field, kind == "icon" ? icon(resource) : resource)
		else
			return FALSE

	if(succeeded)
		to_chat(user, span_notice("变量已更新。"))
	else
		to_chat(user, span_warning("未能更新变量，请检查值的类型或字段权限。"))
	return TRUE

/// 把面板送来的文本按 kind 解析成真实值：返回 list("value" = v)，失败返回 null。
/// null 类型按内容自动识别（数字 / TRUE / 类型路径 / 文本），否则 null 就永远填不进东西。
/proc/tianguan_vv_parse(raw, kind)
	if(!istext(raw))
		return null
	var/text_raw = trim(raw)
	if(kind == "null")
		if(lowertext(text_raw) == "null" || text_raw == "")
			return list("value" = null)
		var/num_value = text2num(text_raw)
		if(!isnull(num_value))
			return list("value" = num_value)
		var/low_raw = lowertext(text_raw)
		if(low_raw == "true")
			return list("value" = 1)
		if(low_raw == "false")
			return list("value" = 0)
		if(copytext(text_raw, 1, 2) == "/")
			var/path_value = text2path(text_raw)
			if(ispath(path_value))
				return list("value" = path_value)
		return list("value" = text_raw)

	switch(kind)
		if("num")
			var/num = text2num(text_raw)
			if(!isnull(num))
				return list("value" = num)
			var/low = lowertext(text_raw)
			if(low == "true")
				return list("value" = 1)
			if(low == "false")
				return list("value" = 0)
			return null
		if("path")
			var/path = text2path(text_raw)
			if(!ispath(path))
				return null
			return list("value" = path)
		if("icon", "file", "list", "datum")
			return null
		else
			return list("value" = raw)

/// 右键菜单入口和原版 VV 的只读跳转共用此入口。
/client/proc/open_tianguan_vv(datum/thing)
	if(!holder || QDELETED(thing) || !mob)
		return
	var/datum/tianguan_vv_editor/editor = new(thing)
	editor.ui_interact(mob)

ADMIN_VERB_ONLY_CONTEXT_MENU(tianguan_vv_editor, R_NONE, "查看变量(tgui)", /datum)
	VERB_ARG_TYPED(thing, VERB_ARG_TYPE_DATUM, VERB_ARG_SOURCE_WORLD, /datum)
	user.open_tianguan_vv(thing)
