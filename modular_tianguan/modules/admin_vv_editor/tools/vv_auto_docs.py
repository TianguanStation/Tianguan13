"""从 .dm 的类型级 var 声明生成「变量名 → 中文译名」表，供变量面板兜底。

用法（任意目录）：
    python modular_tianguan/modules/admin_vv_editor/tools/vv_auto_docs.py

产出：modular_tianguan/modules/admin_vv_editor/code/_vv_auto_docs.dm（分块 GLOBAL_LIST_INIT，勿手改）
继续扩词元：在 TOK 里加 `"英文词元": "中文",`，或往 OVERRIDES 里加整名修正，重跑本脚本。
"""
import collections
import re
from pathlib import Path

REPO = Path(__file__).resolve().parents[4]   # .../tg13-new
OUT = Path(__file__).resolve().parents[1] / "code/_vv_auto_docs.dm"

# —— 词元表：按出现频次挑选的高频词元 + 常见领域词 ——
TOK = {
    # 人称 / 对象
    "target": "目标", "targets": "目标", "user": "使用者", "owner": "拥有者", "holder": "持有者",
    "victim": "受害者", "wearer": "穿戴者", "player": "玩家", "client": "客户端", "mob": "生物",
    "human": "人类", "carbon": "碳基", "living": "活体", "pawn": "棋子", "master": "主人",
    "our": "自身", "my": "自身", "self": "自身", "other": "其它", "someone": "某人",
    "atom": "原子", "datum": "数据", "item": "物品", "obj": "物体", "movable": "可动",
    "area": "区域", "areas": "区域", "turf": "地形", "turfs": "地形", "tile": "地砖",
    "obj": "物体", "structure": "结构", "machine": "机械", "computer": "电脑",
    "component": "组件", "element": "元素", "organ": "器官", "limb": "肢体", "brain": "大脑",
    "body": "身体", "bodypart": "部位", "hand": "手", "head": "头", "eye": "眼", "eyes": "眼",
    "heart": "心脏", "lung": "肺", "liver": "肝", "kidney": "肾", "stomach": "胃",
    "species": "物种", "job": "职业", "role": "角色", "antag": "敌对", "traitor": "叛徒",
    "objective": "目标", "contract": "合同", "team": "队伍", "faction": "阵营",
    # 数据 / 结构
    "data": "数据", "type": "类型", "types": "类型", "path": "路径", "list": "列表",
    "key": "键", "keys": "键", "value": "值", "values": "值", "entry": "条目", "entries": "条目",
    "index": "下标", "count": "数量", "length": "长度", "size": "大小", "total": "总数",
    "num": "数量", "number": "数字", "amount": "数量", "amounts": "数量", "sum": "合计",
    "result": "结果", "output": "输出", "input": "输入", "info": "信息", "options": "选项",
    "option": "选项", "choice": "选择", "picked": "已选", "chosen": "已选", "selected": "已选",
    "possible": "可能", "valid": "有效", "required": "必需", "allowed": "允许", "invalid": "无效",
    "default": "默认", "custom": "自定义", "final": "最终", "temp": "临时", "cached": "缓存",
    "cache": "缓存", "found": "已找到", "ref": "引用", "string": "字符串", "text": "文本",
    "query": "查询", "message": "消息", "msg": "消息", "alert": "警报", "log": "日志",
    "label": "标签", "title": "标题", "desc": "描述", "description": "描述",
    "color": "颜色", "colour": "颜色", "category": "分类", "group": "分组",
    # 时间 / 数值
    "time": "时间", "times": "次数", "timer": "计时器", "duration": "时长", "delay": "延迟",
    "cooldown": "冷却", "interval": "间隔", "rate": "速率", "speed": "速度", "range": "范围",
    "distance": "距离", "offset": "偏移", "level": "等级", "tier": "层级", "stage": "阶段",
    "max": "最大", "min": "最小", "base": "基础", "current": "当前", "last": "上次",
    "next": "下次", "first": "首个", "second": "第二", "old": "旧", "new": "新",
    "start": "开始", "end": "结束", "begin": "开始", "done": "完成", "finished": "已完成",
    "progress": "进度", "percent": "百分比", "ratio": "比例", "multiplier": "倍率",
    "modifier": "修正", "bonus": "加成", "mod": "修正", "threshold": "阈值",
    "chance": "概率", "probability": "概率", "random": "随机", "per": "每",
    # 动作 / 状态
    "is": "是否", "has": "有", "can": "可", "should": "应", "will": "将", "was": "曾",
    "active": "激活", "enabled": "启用", "disabled": "禁用", "on": "开", "off": "关",
    "open": "打开", "closed": "关闭", "opened": "已打开", "locked": "锁定", "unlocked": "解锁",
    "update": "更新", "updated": "已更新", "refresh": "刷新", "check": "检查", "checking": "检查中",
    "use": "使用", "used": "已使用", "using": "使用中", "add": "添加", "added": "已添加",
    "remove": "移除", "removed": "已移除", "drop": "掉落", "dropped": "已掉落",
    "move": "移动", "moved": "已移动", "moving": "移动中", "spawn": "生成", "spawned": "已生成",
    "create": "创建", "created": "已创建", "delete": "删除", "deleted": "已删除",
    "hit": "命中", "hits": "命中", "attack": "攻击", "attacking": "攻击中", "block": "格挡",
    "heal": "治疗", "healing": "治疗中", "damage": "伤害", "hurt": "受伤",
    "active": "激活", "idle": "待机", "busy": "忙碌", "ready": "就绪", "waiting": "等待",
    "selected": "已选", "holding": "持有", "held": "持有", "carried": "携带",
    # 外观
    "icon": "图标", "icons": "图标", "state": "状态", "states": "状态", "image": "图像",
    "images": "图像", "overlay": "覆盖层", "overlays": "覆盖层", "underlay": "底层",
    "layer": "图层", "plane": "平面", "alpha": "透明度", "dir": "朝向", "file": "文件",
    "filter": "滤镜", "filters": "滤镜", "offset_x": "X偏移", "pixel": "像素",
    "visible": "可见", "hidden": "隐藏", "invisible": "隐形", "sprite": "精灵",
    "appearance": "外观", "suffix": "后缀", "prefix": "前缀", "tag": "标签",
    # 物理 / 机械
    "power": "电力", "energy": "能量", "charge": "电量", "cell": "电池", "battery": "电池",
    "voltage": "电压", "wire": "电线", "wires": "电线", "cable": "电缆", "grid": "电网",
    "heat": "热量", "cold": "寒冷", "temperature": "温度", "pressure": "压力", "gas": "气体",
    "moles": "摩尔", "air": "空气", "atmos": "大气", "fire": "火", "burn": "燃烧",
    "weight": "重量", "mass": "质量", "force": "力", "momentum": "动量",
    "density": "阻挡", "anchored": "锚定", "opacity": "不透明", "volume": "体积",
    "access": "权限", "id": "ID", "card": "卡", "lock": "锁", "key": "钥匙",
    "door": "门", "airlock": "气闸", "window": "窗", "wall": "墙", "floor": "地板",
    # 生物 / 状态
    "health": "生命", "hp": "生命", "blood": "血液", "nutrition": "营养", "hunger": "饥饿",
    "stamina": "耐力", "stun": "眩晕", "stunned": "眩晕", "knockdown": "倒地",
    "paralyze": "麻痹", "paralyzed": "麻痹", "sleep": "睡眠", "sleeping": "睡眠中",
    "dead": "死亡", "death": "死亡", "alive": "存活", "life": "生命", "living": "活体",
    "status": "状态", "mode": "模式", "flags": "标志", "flag": "标志",
    "effect": "效果", "effects": "效果", "trait": "特质", "traits": "特质",
    "addiction": "成瘾", "overdose": "过量", "reagent": "试剂", "reagents": "试剂",
    "chem": "化学物", "chemical": "化学物", "metabolism": "代谢", "taste": "味道",
    "medicine": "药物", "drug": "药物", "toxin": "毒素", "virus": "病毒", "disease": "疾病",
    # 声音 / 特效
    "sound": "音效", "sounds": "音效", "audio": "音频", "music": "音乐", "volume": "音量",
    "light": "光照", "lights": "灯光", "glow": "发光", "emissive": "自发光",
    "particle": "粒子", "particles": "粒子", "spark": "火花", "sparks": "火花",
    "smoke": "烟雾", "explosion": "爆炸", "beam": "光束", "projectile": "弹丸",
    # 网络 / 位置
    "loc": "位置", "location": "位置", "position": "位置", "turf": "地形",
    "x": "X", "y": "Y", "z": "Z", "coord": "坐标", "coords": "坐标",
    "source": "来源", "dest": "目标", "destination": "目的地", "origin": "起点",
    "from": "来源", "to": "至", "by": "由", "of": "的", "in": "在", "on": "在",
    "connection": "连接", "connections": "连接", "node": "节点", "port": "端口",
    "network": "网络", "signal": "信号", "channel": "频道", "frequency": "频率",
    # 杂项
    "hud": "HUD", "screen": "屏幕", "ui": "界面", "interface": "界面", "window": "窗口",
    "admin": "管理员", "player": "玩家", "server": "服务端", "world": "世界",
    "loadout": "配装", "outfit": "套装", "uniform": "制服", "suit": "套装",
    "hat": "帽子", "gloves": "手套", "shoes": "鞋子", "mask": "面罩", "belt": "腰带",
    "backpack": "背包", "pocket": "口袋", "slot": "槽位", "slots": "槽位",
    "inventory": "库存", "storage": "存储", "container": "容器", "contents": "内容物",
    "food": "食物", "drink": "饮料", "water": "水", "seed": "种子", "plant": "植物",
    "fish": "鱼", "animal": "动物", "pet": "宠物", "corpse": "尸体",
    "camera": "相机", "monitor": "监控", "alarm": "警报", "sensor": "传感器",
    "shuttle": "穿梭机", "station": "空间站", "map": "地图", "mapping": "测绘",
    "cost": "花费", "price": "价格", "budget": "预算", "money": "钱", "credit": "信用点",
    "cargo": "货运", "supply": "补给", "order": "订单", "crate": "板条箱",
    "research": "研究", "tech": "科技", "science": "科学", "experiment": "实验",
    "permits": "许可", "permit": "许可", "law": "法律", "lawful": "合法",
    "spell": "法术", "magic": "魔法", "mana": "魔力", "ritual": "仪式",
    "ghost": "幽灵", "spirit": "灵魂", "soul": "灵魂", "cult": "邪教",
    "blood_cult": "血教", "clock": "发条", "heretic": "异端", "wizard": "法师",
}


TOK.update({
    "name": "名称", "names": "名称", "parent": "父级", "items": "物品", "item": "物品",
    "action": "动作", "actions": "动作", "left": "左", "right": "右", "all": "全部",
    "part": "部分", "parts": "部分", "stack": "堆叠", "display": "显示", "extra": "额外",
    "stored": "已存", "override": "覆盖", "controller": "控制器", "need": "需要",
    "capacity": "容量", "ckey": "ckey", "zone": "部位", "event": "事件", "colors": "颜色",
    "object": "对象", "potential": "潜在", "direction": "方向", "mobs": "生物",
    "angle": "角度", "test": "测试", "height": "高度", "mult": "倍率", "throw": "投掷",
    "worn": "穿戴", "thing": "对象", "ai": "AI", "wound": "伤口", "wounds": "伤口",
    "linked": "已连接", "initial": "初始", "material": "材料", "materials": "材料",
    "radio": "无线电", "config": "配置", "delta": "差值", "link": "连接",
    "candidates": "候选", "candidate": "候选", "original": "原始", "callback": "回调",
    "account": "账户", "loot": "战利品", "tool": "工具", "recipe": "配方",
    "dist": "距离", "existing": "现有", "choices": "选项", "real": "真实",
    "gun": "枪", "paper": "纸张", "rank": "军衔", "mind": "意识", "starting": "起始",
    "line": "行", "department": "部门", "components": "组件", "style": "样式",
    "set": "设置", "affected": "受影响", "points": "点数", "response": "响应",
    "table": "表", "core": "核心", "dummy": "占位", "minimum": "最小",
    "inside": "内部", "available": "可用", "template": "模板", "quirk": "特质",
    "radial": "环形菜单", "attached": "已附着", "verb": "动词", "connected": "已连接",
    "armor": "护甲", "alt": "备选", "transfer": "传递", "internal": "内部",
    "reskin": "改外观", "messages": "消息", "priority": "优先级", "step": "步进",
    "design": "设计", "record": "记录", "queue": "队列", "loop": "循环",
    "maximum": "最大", "modifiers": "修正", "button": "按钮", "loaded": "已装填",
    "special": "特殊", "brute": "钝击", "return": "返回", "report": "报告",
    "limit": "上限", "width": "宽度", "arm": "手臂", "frame": "帧", "bot": "机器人",
    "tick": "tick", "warning": "警告", "mix": "混合", "code": "代码", "local": "本地",
    "teleport": "传送", "view": "视图", "emote": "表情动作", "ability": "能力",
    "copy": "副本", "uses": "使用", "previous": "上一个", "pos": "位置", "no": "无",
    "saved": "已保存", "allow": "允许", "knowledge": "知识", "mat": "材料",
    "module": "模块", "reaction": "反应", "up": "上", "main": "主", "pack": "包",
    "amt": "数量", "scan": "扫描", "or": "或", "hair": "头发", "hair_style": "发型",
    "radius": "半径", "command": "指令", "control": "控制", "with": "带",
    "organs": "器官", "patient": "病人", "for": "用于", "success": "成功",
    "click": "点击", "raw": "原始", "trim": "印记", "eye": "眼", "ears": "耳",
    "mouth": "嘴", "face": "脸", "skin": "皮肤", "tone": "音调", "voice": "语音",
    "lang": "语言", "language": "语言", "languages": "语言", "accent": "口音",
    "spell": "法术", "spells": "法术", "cooldown": "冷却", "charges": "充能",
    "ammo": "弹药", "bullet": "子弹", "shell": "弹壳", "mag": "弹匣",
    "safety": "保险", "trigger": "扳机", "bolt": "枪栓", "scope": "瞄具",
    "wall": "墙", "walls": "墙", "floor": "地板", "floors": "地板",
    "door": "门", "doors": "门", "apc": "配电箱", "cable": "电缆",
    "wires": "电线", "wire": "电线", "powernet": "电网", "grid": "电网",
    "tank": "罐", "pipe": "管道", "pipes": "管道", "vent": "通风口",
    "scrubber": "净化器", "pump": "泵", "valve": "阀门", "meter": "仪表",
    "sensor": "传感器", "sensors": "传感器", "camera": "相机", "cameras": "相机",
})

TOK.update({"one": "一", "json": "JSON", "simple": "简单", "occupant": "占用者", "skill": "技能", "slapcraft": "手工制作", "robot": "机器人", "titles": "头衔", "game": "游戏", "src": "来源", "continuous": "连续", "cast": "施法", "innate": "先天", "examine": "检视", "locale": "语言区", "exposed": "暴露", "uplink": "上行链路", "pregen": "预生成", "room": "房间", "request": "请求", "pref": "偏好", "prefs": "偏好", "change": "变更", "bottom": "底部", "trauma": "创伤", "play": "播放", "transport": "运输", "cortical": "皮层", "actual": "实际", "sign": "标志", "basic": "基础", "shock": "电击", "checked": "已检查", "build": "构建", "static": "静态", "blacklisted": "已拉黑", "thrown": "已投掷", "center": "中心", "preview": "预览", "commands": "指令", "command": "指令", "error": "错误", "players": "玩家", "feature": "特性", "stock": "库存", "dna": "DNA", "cover": "覆盖", "theme": "主题", "process": "处理", "recharge": "充能", "loss": "损失", "apply": "应用", "transform": "变换", "host": "宿主", "healed": "已治疗", "adjacent": "相邻", "secondary": "次要", "slime": "史莱姆", "bucket": "桶", "edit": "编辑", "top": "顶部", "system": "系统", "instance": "实例", "point": "点位", "announcement": "公告", "ignore": "忽略", "mood": "心情", "send": "发送", "closest": "最近", "equipped": "已装备", "growth": "成长", "lungs": "肺", "tongue": "舌", "leg": "腿", "generated": "已生成", "gauze": "纱布", "insert": "插入", "mutant": "变异", "greyscale": "灰度", "movement": "移动", "high": "高", "shift": "位移", "spine": "脊柱", "ore": "矿石", "round": "回合", "split": "分裂", "async": "异步", "cur": "当前", "impact": "冲击", "sheet": "薄片", "protection": "防护", "back": "背部", "rune": "符文", "dept": "部门", "bank": "银行", "highest": "最高", "safe": "安全", "silicon": "硅基", "locs": "位置", "shot": "射击", "specific": "特定", "disk": "磁盘", "circuit": "电路", "give": "给予", "fill": "填充", "zap": "电击", "rods": "杆件", "chest": "胸部", "passed": "已通过", "preference": "偏好", "preferences": "偏好", "ranged": "远程", "carrier": "载体", "repacked": "已重装", "usage": "用量", "run": "运行", "seconds": "秒", "fail": "失败", "drift": "漂移", "task": "任务", "speech": "语音", "fluid": "流体", "scale": "缩放", "clothing": "服装", "tracked": "已追踪", "summon": "召唤", "dealt": "造成", "behaviors": "行为", "taur": "半人马", "synth": "合成人", "photo": "照片", "cycle": "循环", "search": "搜索", "glass": "玻璃", "page": "页面", "ctf": "夺旗", "drain": "排水", "released": "已释放", "xeno": "异形", "init": "初始化", "product": "产物", "dimensions": "尺寸", "song": "歌曲", "customer": "顾客", "show": "显示", "tray": "托盘", "ingredient": "配料", "track": "追踪", "nearby": "附近", "wanted": "通缉", "landing": "着陆", "buffer": "缓冲", "recipient": "接收者", "fishing": "钓鱼", "var": "变量", "val": "值", "db": "数据库", "blacklist": "黑名单", "space": "太空", "asset": "资源", "ticket": "票据", "panel": "面板", "tram": "有轨电车", "flavor": "风味", "len": "长度", "female": "女性", "scanned": "已扫描", "pad": "垫", "efficiency": "效率", "interior": "内部", "stamp": "印章", "box": "盒子", "puzzle": "谜题", "resolved": "已解决", "ip": "IP", "iter": "迭代", "returnable": "可回收", "remaining": "剩余", "gasmix": "气体混合", "pass": "通过", "visual": "视觉", "mineral": "矿物", "combat": "战斗", "draw": "绘制", "comp": "组件", "tail": "尾部", "def": "定义", "marked": "已标记", "req": "需求", "breakout": "越狱", "proximity": "接近", "escape": "逃脱", "exterior": "外部", "editor": "编辑器", "oxygen": "氧气", "cut": "切割", "marking": "标记", "fired": "已发射", "character": "角色", "processing": "处理中", "wait": "等待", "forced": "强制", "stacks": "层数", "buckled": "已固定", "ids": "ID", "accessory": "饰品", "aquarium": "水族箱", "chat": "聊天", "formatted": "已格式化", "shield": "护盾", "mats": "材料", "unique": "唯一", "modified": "已修改", "symptoms": "症状", "wildcard": "通配", "ban": "封禁", "returned": "已返回", "blip": "雷达点", "hovering": "悬停", "typechecks": "类型检查", "trend": "趋势", "mech": "机甲", "remote": "远程", "soft": "软", "fuel": "燃料", "malf": "失控AI", "content": "内容", "inject": "注入", "out": "外", "turned": "已转向", "program": "程序", "coat": "外套", "grown": "已生长", "guardian": "守卫", "assigned": "已分配", "applied": "已应用", "find": "查找", "exit": "出口", "zones": "区域", "matrix": "矩阵", "signals": "信号", "consumed": "已消耗", "suppress": "抑制", "needs": "需要", "gravity": "重力", "male": "男性", "unarmed": "徒手", "melee": "近战", "medical": "医疗", "surgery": "手术", "surgical": "手术", "wound_type": "伤口类型", "bleed": "流血"})

TOK.update({"beaker": "烧杯", "vore": "吞食", "thermal": "热", "console": "控制台", "tree": "树", "interaction": "交互", "oxy": "氧", "atoms": "原子", "get": "获取", "skip": "跳过", "stat": "状态", "channels": "频道", "animation": "动画", "integrity": "耐久", "field": "场", "covered": "被覆盖", "requested": "已请求", "model": "模型", "clothes": "衣物", "listener": "监听者", "vote": "投票", "instrument": "仪器", "generate": "生成", "vending": "自动售货", "regen": "再生", "penalty": "惩罚", "scar": "疤痕", "logging": "日志", "granted": "已授予", "rack": "架", "protean": "变形体", "app": "应用", "place": "放置", "flat": "平整", "any": "任意", "attacked": "被攻击", "upper": "上部", "facial": "面部", "datatype": "数据类型", "markings": "花纹", "immmutable": "不可变", "inherent": "固有", "typecache": "类型缓存", "acc": "精度", "ports": "端口", "eggs": "蛋", "region": "区域", "complete": "完成", "girder": "钢梁", "levels": "等级", "spawner": "生成器", "creation": "创建", "factor": "系数", "turn": "回合", "child": "子级", "web": "网", "antimagic": "反魔法", "cloud": "云", "mods": "模组", "nodes": "节点", "below": "下方", "feed": "投喂", "print": "打印", "whitelist": "白名单", "boost": "增益", "guy": "家伙", "clicking": "点击", "revive": "复活", "casing": "弹壳", "snap": "折断", "side": "侧面", "pulled": "被拖拽", "gases": "气体", "siemens": "西门子", "bomb": "炸弹", "objectives": "目标", "caster": "施法者", "mover": "移动体", "diff": "差异", "recursive": "递归", "diag": "诊断", "heavy": "重型", "close": "关闭", "pre": "预", "free": "空闲", "render": "渲染", "upgrade": "升级", "socks": "袜子", "cooling": "冷却", "above": "上方", "fax": "传真", "params": "参数", "clicked": "已点击", "fake": "伪造", "mark": "标记", "save": "保存", "meat": "肉", "dam": "坝", "expected": "期望", "breath": "呼吸", "pitch": "音高", "modes": "模式", "localized": "本地化", "queued": "已排队", "exp": "经验", "cap": "上限", "lowest": "最低", "full": "满", "nuke": "核弹", "purchase": "购买", "hearing": "听觉", "blips": "雷达点", "ninja": "忍者", "quirks": "特质", "pick": "拾取", "only": "仅", "deploy": "部署", "paying": "付费", "indicator": "指示器", "baseturfs": "基础地形", "unlock": "解锁", "venue": "场所", "mutation": "突变", "resulting": "结果", "footstep": "脚步", "crusher": "压碎器", "extract": "提取", "boss": "首领", "injection": "注射", "gen": "生成", "modify": "修改", "coeff": "系数", "needed": "所需", "neon": "霓虹", "break": "破坏", "cam": "相机", "menu": "菜单", "breathed": "呼出", "tgui": "TGUI", "det": "爆炸物", "restricted": "受限", "crit": "重伤", "bra": "胸罩", "header": "头部", "gib": "碎尸", "filtered": "已过滤", "tele": "传送", "slice": "切片", "transfered": "已转移", "accepted": "已接受", "bee": "蜜蜂", "relative": "相对", "emotes": "表情动作", "corgi": "柯基", "enc": "编码", "selectable": "可选", "condo": "公寓", "gauntlets": "护手", "travel": "旅行", "bad": "坏", "swap": "交换", "fade": "淡出", "converted": "已转换", "offsets": "偏移", "printed": "已打印", "speak": "说话", "taken": "已占用", "preset": "预设", "sender": "发送者", "falloff": "衰减", "hiding": "隐藏", "matched": "已匹配", "announce": "公告", "anchor": "锚点", "vendor": "售货机", "bubble": "气泡"})

TOK.update({"payload": "载荷", "preload": "预加载", "diseases": "疾病", "records": "记录", "started": "已开始", "spent": "已花费", "strategy": "策略", "best": "最佳", "cursed": "诅咒", "rod": "杆", "toggle": "开关", "handler": "处理器", "ray": "射线", "freq": "频率", "helmet": "头盔", "reason": "原因", "letter": "字母", "locations": "位置", "ling": "语言", "destinations": "目的地", "palette": "调色板", "inverse": "反向", "class": "类别", "running": "运行中", "rtn": "返回值", "iteration": "迭代", "counts": "计数", "initialized": "已初始化", "ticks": "tick", "policy": "策略", "lines": "行", "banned": "已封禁", "edits": "编辑", "parsed": "已解析", "achievements": "成就", "usr": "触发者", "goal": "目标", "lad": "家伙", "clear": "清空", "uid": "UID", "mutations": "突变", "threat": "威胁", "succeeded": "已成功", "sealed": "已封闭", "columns": "列", "chunks": "块", "chunk": "块", "obscured": "被遮挡", "sequence": "序列", "timeout": "超时", "arguments": "参数", "rows": "行", "prototype": "原型", "epicenter": "爆心", "drivers": "驱动", "severity": "严重度", "details": "详情", "trash": "垃圾", "root": "根", "typepath": "类型路径", "filename": "文件名", "date": "日期", "spawnloc": "生成位置", "medium": "中等", "low": "低", "where": "位置", "bounds": "边界", "secret": "秘密", "answer": "答案", "winner": "获胜者", "timeleft": "剩余时间", "targetturf": "目标地形", "properties": "属性", "requirements": "需求", "stats": "属性数值", "empty": "空", "arrow": "箭头", "version": "版本", "intensity": "强度", "protected": "受保护", "emergency": "紧急", "overlap": "重叠", "keyword": "关键字", "replacement": "替换", "cards": "卡", "thrower": "投掷者", "dx": "dx", "dy": "dy", "blocked": "被阻挡", "adm": "管理员", "lit": "点亮", "hash": "哈希", "headers": "头部", "identifier": "标识", "scrubbed": "已清洗", "expression": "表达式", "sanity": "理智", "listeners": "监听者", "meta": "元数据", "winners": "获胜者", "ruleset": "规则集", "ship": "船", "nukie": "核弹特工", "toolbox": "工具箱", "worm": "蠕虫", "cultist": "邪教徒", "lifetime": "存活时间", "home": "家乡", "domain": "领域", "messenger": "信使", "partner": "伙伴", "cash": "现金", "bottle": "瓶子", "chip": "芯片", "personality": "人格", "balance": "平衡", "aug": "义体", "announcer": "播报员", "sources": "来源", "animate": "动画", "segment": "片段", "settings": "设置", "setting": "设置", "paths": "路径", "question": "问题", "prefixes": "前缀", "idx": "下标", "blank": "空白", "lookup": "查找表", "shrapnel": "破片", "hologram": "全息", "olddir": "旧朝向", "url": "URL", "reservation": "预订", "shuttles": "穿梭机", "moodlet": "心情效果", "glasses": "眼镜", "t": "t"})

TOK.update({"implants": "植入物", "undershirt": "内衣", "shape": "形状", "browser": "浏览器", "grille": "格栅", "mirror": "镜面", "separator": "分隔符", "throwtarget": "投掷目标", "chair": "椅子", "reference": "引用", "author": "作者", "deets": "详情", "assets": "资源", "score": "得分", "results": "结果", "viewers": "观察者", "bitfield": "位域", "environment": "环境", "suicider": "自杀者", "charging": "充能中", "enraged": "暴怒", "startloc": "起始位置", "counter": "计数器", "difference": "差值", "children": "子对象", "ch": "频道", "burst": "连发", "shots": "射击", "targeting": "瞄准", "friends": "友方", "hydro": "水培", "prey": "猎物", "priorities": "优先级", "beacon": "信标", "rider": "骑乘者", "attacker": "攻击者", "hunted": "被猎", "damaged": "已损坏", "roll": "掷骰", "fraction": "比例", "attending": "参与中", "portal": "传送门", "laws": "法则", "lawtype": "法则类型", "hacked": "被入侵", "throwing": "投掷中", "subject": "对象", "inebriation": "醉酒", "dates": "日期", "files": "文件", "playing": "播放中", "weapon": "武器", "fishes": "鱼", "broken": "已损坏", "beauty": "美观度", "removable": "可移除", "overmind": "主脑", "rendered": "已渲染", "equipment": "装备", "selection": "选择", "powered": "已通电", "oldcolor": "旧颜色", "timerid": "计时器ID", "steps": "步骤", "belly": "腹部", "confirm": "确认", "dart": "飞镖", "votes": "投票", "crayon": "蜡笔", "pen": "笔", "tox": "毒素", "echolocator": "回声定位器", "egg": "卵", "layers": "层级", "evolution": "进化", "fishie": "小鱼", "discovered": "已发现", "shooter": "射手", "tracking": "追踪中", "happiness": "幸福度", "percentage": "百分比", "perspective": "视角", "viewer": "观察者", "filling": "填充中", "trail": "轨迹", "silent": "静默", "healthpercent": "生命百分比", "speaker": "扬声器", "spans": "跨度", "contact": "接触", "proj": "弹丸", "shrink": "缩小", "person": "人", "tracker": "追踪器", "directional": "方向性", "cone": "锥形", "scanning": "扫描中", "sharpness": "锋利度", "driver": "驱动", "puzzgrid": "谜题网格", "groups": "分组", "sect": "宗派", "strength": "强度", "fool": "愚者", "jaunt": "瞬移", "decal": "贴花", "span": "跨度", "cig": "香烟", "sample": "采样", "shard": "碎片", "embed": "嵌入", "blocker": "阻挡物", "toggled": "已切换", "assembly": "装置", "x1": "x1", "y1": "y1", "x2": "x2", "y2": "y2", "x0": "x0", "y0": "y0"})

# —— 第三轮扩充：去掉纯功能词（in/of/on/by 等，出现则不翻译整个名字） ——
for _k in ("of", "in", "on", "off", "by", "at", "it", "be", "this", "the",
           "as", "their", "your", "what", "en", "r", "t", "l", "p", "w",
           "for", "to", "with"):
    TOK.pop(_k, None)

# 修正会产出半中半英的纯拉丁词元
TOK.update({
    "tick": "帧", "ticks": "帧", "ckey": "玩家标识", "acc": "账户",
    "dx": "X偏移", "dy": "Y偏移",
    "dx": "X偏移", "dy": "Y偏移",
})

TOK.update({
    # 对象 / 生物
    "cyborg": "赛博格", "borg": "机器人", "borgy": "机器人", "borgo": "机器人",
    "changeling": "变形怪", "bloodsuckerdatum": "吸血魔数据", "humie": "人类",
    "carbies": "碳基", "creature": "生物", "entity": "实体", "blob": "团块",
    "imp": "小恶魔", "monster": "怪物", "ghouldatum": "食尸鬼数据", "jedi": "绝地",
    "hound": "猎犬", "cat": "猫", "drone": "无人机", "mecha": "机甲",
    "workmech": "工程机甲", "robo": "机器人", "guardians": "守护者",
    "summoner": "召唤者", "syndicate": "辛迪加", "tider": "潮汐客",
    "humie": "人类", "humanoid": "人形", "lab_rat": "实验鼠", "noggin": "脑袋",
    "myhead": "自身头部", "heads": "头部", "hands": "手", "legs": "腿",
    "wings": "翅膀", "collar": "项圈", "hood": "兜帽", "jumpsuit": "连体服",
    "shirt": "衬衫", "victims": "受害者", "owners": "拥有者", "members": "成员",
    "leader": "领袖", "trader": "商人", "middleman": "中间人", "offerer": "提供者",
    "toucher": "触碰者", "firer": "射击者", "watcher": "观察者",
    "observer": "观察者", "returner": "返回者", "hearers": "听者",
    "equipper": "装备器",
    # 常见名词
    "affecting": "影响", "dat": "数据", "currentrun": "当前运行",
    "soundloop": "音效循环", "board": "电路板", "features": "特征",
    "pda": "PDA", "pod": "舱", "newname": "新名称", "popup": "弹窗",
    "poll": "投票", "things": "对象", "char": "字符", "coil": "线圈",
    "countdown": "倒计时", "reward": "奖励", "api": "API", "hardness": "硬度",
    "ret": "返回值", "timestamp": "时间戳", "backup": "备份", "bag": "袋子",
    "categories": "分类", "rule": "规则", "variable": "变量", "avatar": "头像",
    "lift": "升降机", "case": "情况", "closet": "储物柜", "designs": "设计",
    "img": "图像", "implant": "植入物", "selector": "选择器", "cube": "立方体",
    "skillchip": "技能芯片", "air1": "空气1", "air2": "空气2", "here": "此处",
    "metadata": "元数据", "nanites": "纳米机器", "pair": "对", "pot": "罐",
    "quality": "品质", "rating": "评分", "readout": "读数", "row": "行",
    "trans": "转换", "words": "词语", "word": "词语", "blade": "刀刃",
    "cb": "回调", "device": "设备", "directions": "方向", "dirs": "方向",
    "flash": "闪光", "flexibility": "柔韧性", "foam": "泡沫",
    "generator": "发电机", "grenade": "手榴弹", "myseed": "自身种子",
    "neighbor": "相邻", "potency": "效力", "recipes": "配方",
    "refcount": "引用计数", "reverse": "反向", "sheets": "薄片",
    "sigreturn": "信号返回", "turret": "炮塔", "age": "年龄",
    "assignment": "分配", "cannon": "加农炮", "chassis": "底盘",
    "confirmation": "确认", "electronics": "电子元件", "html": "HTML",
    "idcard": "身份卡", "lastkey": "上次按键", "missiondesc": "任务描述",
    "oldloc": "旧位置", "adjust": "调整", "configs": "配置", "buttons": "按钮",
    "casingtype": "弹壳类型", "cuffs": "手铐", "depth": "深度",
    "difficulty": "难度", "droploc": "掉落位置", "edible": "可食用",
    "fields": "字段", "infected": "感染", "infection": "感染", "inner": "内部",
    "mmi": "MMI", "modpc": "模块化电脑", "net": "网络", "ooze": "软泥",
    "paint": "油漆", "cid": "客户端ID", "pool": "池", "quantity": "数量",
    "receiving": "接收", "rift": "裂隙", "rock": "岩石", "rotation": "旋转",
    "spritesheet": "精灵表", "store": "商店", "testbed": "测试台",
    "texture": "纹理", "there": "彼处", "working": "工作中", "blue": "蓝",
    "green": "绿", "red": "红", "contained": "已容纳", "credits": "信用点",
    "cursor": "光标", "dealer_deck": "牌堆", "errors": "错误",
    "ethereal": "虚体", "events": "事件", "hairstyle": "发型",
    "lentext": "文本长度", "operation": "操作", "parcel": "包裹",
    "machinery": "机械", "perks": "增益", "perpname": "罪犯名称",
    "picture": "图片", "pill": "药丸", "playtime": "游戏时长",
    "poof": "消失", "printer": "打印机", "products": "产物",
    "projectiletype": "弹丸类型", "prompt": "提示", "spot": "斑点",
    "stone": "石头", "sword": "剑", "syringe": "注射器", "tertiary": "第三",
    "timing": "时机", "treatment": "治疗", "txt": "文本", "units": "单位",
    "advisory": "通告", "altar": "祭坛", "areatemp": "区域温度", "ask": "询问",
    "auth": "认证", "auto_loader": "自动装填器", "baton": "警棍", "bit": "位",
    "bz": "BZ", "cables": "电缆", "callsign": "呼号", "breed": "繁殖",
    "coefficient": "系数", "complexity": "复杂度", "critical": "致命",
    "package": "包", "denied": "被拒绝", "electromaster": "电磁大师",
    "env": "环境", "funny": "滑稽", "gain": "增益", "history": "历史",
    "hotspot": "热点", "hsl": "HSL", "injected": "已注射", "jammed": "已卡壳",
    "keycard": "钥匙卡", "laser": "激光", "lifespan": "寿命",
    "minimap": "小地图", "newcolor": "新颜色", "newloc": "新位置",
    "notes": "备注", "operations": "操作", "persistence": "持久化",
    "deflect": "偏转", "purity": "纯度", "rankings": "排名",
    "realtool": "真实工具", "recharging": "充能中", "replace": "替换",
    "retaliate": "反击", "select": "选择", "single": "单个",
    "size32x32": "尺寸32x32", "slowdown": "减速", "steal": "偷窃",
    "stripped": "已剥离", "subtypes": "子类型", "surplus": "盈余",
    "toucher": "触碰者", "upgraded": "已升级", "vine": "藤蔓",
    "abilities": "能力", "abstract": "抽象", "restrictions": "限制",
    "advanced": "高级", "affix": "词缀", "airs": "空气", "manager": "管理器",
    "alterer": "修改器", "armour": "护甲", "ascended": "已升华",
    "ascii": "ASCII", "attempts": "尝试", "await": "等待", "balloon": "气泡",
    "archive": "存档", "chems": "化学物", "column": "列",
    "communicator": "通讯器", "conductivity": "导电性", "context": "上下文",
    "contraband": "违禁品", "corners": "角落", "cosmic": "宇宙",
    "crimes": "罪行", "crowbar": "撬棍", "curse": "诅咒", "sustained": "持续",
    "day": "天", "debris": "残骸", "deployed": "已部署", "deploying": "部署中",
    "disguise": "伪装", "drip": "滴落", "edibles": "食物",
    "vulnerability": "易损性", "enter": "进入", "evolver": "进化器",
    "explanation": "说明", "exposure": "暴露", "ext": "扩展名",
    "filled": "已填充", "fitness": "健身", "foodtypes": "食物类型",
    "forbidden": "禁止", "forward": "转发", "fracture": "骨折", "gear": "装备",
    "ground": "地面", "hallucinated": "幻觉", "hallucination": "幻觉",
    "hearflags": "听觉标志", "bar": "条", "injector": "注射器",
    "instability": "不稳定度", "inverted": "已反转", "hallucinating": "幻觉中",
    "keep": "保留", "kill": "击杀", "knife": "刀", "knows": "知晓",
    "labels": "标签", "share": "共享", "lattice": "格栅", "legacy": "旧版",
    "techweb": "科技网", "lobby": "大厅", "logs": "日志", "mappings": "映射",
    "matches": "匹配", "meth": "冰毒", "miasma": "瘴气", "mixcolor": "混合颜色",
    "mixture": "混合物", "mobloc": "生物位置", "modules": "模块",
    "styles": "样式", "newparts": "新部件", "newtype": "新类型",
    "notice": "通知", "ipod": "iPod", "outcome": "结果", "outputs": "输出",
    "pai": "个人AI", "parameters": "参数", "partial": "部分",
    "payments": "付款", "pizza": "披萨", "playstyle": "游玩风格",
    "px": "像素", "py": "像素", "rarity": "稀有度", "reactants": "反应物",
    "recycler": "回收机", "regions": "区域", "relay": "中继",
    "replacer": "替换器", "responses": "响应", "reusable": "可重复使用",
    "scalpel": "手术刀", "seat": "座位", "secure": "安全",
    "sent_message": "已发送消息", "sentence": "句子", "servers": "服务端",
    "shop": "商店", "skub": "斯库布", "spacesuit_hud": "太空服HUD",
    "splash": "溅射", "spread": "扩散", "ssqlname": "SQL名称",
    "stealth": "潜行", "tablet": "平板", "transforms": "变换",
    "trimmed": "已修剪", "tritium": "氚", "underbarrel": "枪管下挂",
    "underlying": "底层", "variants": "变体", "vedits": "变量编辑",
    "vents": "通风口", "vol": "体积", "watch": "观察", "welded": "已焊接",
    "welder": "焊接器", "yield": "产出", "zlevel": "层级", "sm": "超物质",
    "pp": "分压", "em": "电磁", "humi": "湿度",
    # 状态 / 动作补全
    "transferred": "已转移", "activated": "已激活", "flipped": "已翻转",
    "changed": "已变更", "completed": "已完成", "decoded": "已解码",
    "failed": "失败", "inserted": "已插入", "seen": "已见", "sorted": "已排序",
    "swapped": "已交换", "synced": "已同步", "translated": "已翻译",
    "emagged": "已电磁破解", "armed": "已武装", "boosted": "已增强",
    "caught": "已捕获", "given": "已给予", "mock": "模拟",
    "are_you_sure": "确定吗", "buildstackamount": "建造堆叠数量",
    "led": "已点亮",
})

TOK.update({
    "plasma": "等离子", "projectilesound": "弹丸音效", "tempr": "温度",
    "bci": "BCI", "nif": "NIF", "clone": "克隆", "jobs": "职业",
    "str": "字符串", "regex": "正则", "passive": "被动", "emp": "EMP",
    "texts": "文本", "roles": "角色", "stance": "姿态", "smith": "锻造",
    "pairs": "对", "two": "二", "pile": "堆", "perk": "增益",
    "descriptions": "描述", "transforming": "变形中", "us": "使用者",
    "installed": "已安装",
})

TOK.update({
    # 第四轮：中频通用词
    "load": "装载", "lower": "下部", "weather": "天气", "reset": "重置",
    "prob": "概率", "prev": "上一个", "additional": "额外", "desired": "期望",
    "normal": "普通", "shown": "已显示", "bounty": "悬赏", "gender": "性别",
    "grab": "抓取", "missing": "缺失", "anim": "动画", "args": "参数",
    "book": "书", "bait": "诱饵", "primary": "主要", "inhand": "手持",
    "note": "备注", "activation": "激活", "objects": "对象",
    "weakref": "弱引用", "copied": "已复制", "monkey": "猴子", "post": "后置",
    "harvest": "收获", "pulse": "脉冲", "spawns": "生成", "reactions": "反应",
    "feedback": "反馈", "equip": "装备", "tts": "TTS", "built": "已构建",
    "unit": "单位", "launch": "发射", "crew": "船员", "corner": "角落",
    "scanner": "扫描器", "holo": "全息", "security": "安保", "failure": "失败",
    "effective": "有效", "strings": "字符串", "mail": "邮件",
    "holiday": "节日", "combo": "连击", "call": "呼叫", "match": "匹配",
    "relevant": "相关", "attempt": "尝试", "always": "总是", "make": "制作",
    "say": "说话", "after": "之后", "mouse": "鼠标", "mining": "采矿",
    "danger": "危险", "completion": "完成", "repair": "修理", "limbs": "肢体",
    "ghoul": "食尸鬼", "consumption": "消耗", "average": "平均",
    "firing": "射击", "pop": "弹出", "true": "真实", "memory": "记忆",
    "phrase": "短语", "received": "已接收", "down": "下", "fallback": "后备",
    "lighting": "光照", "clean": "清洁", "targeted": "被瞄准",
    "spawning": "生成中", "engine": "引擎", "clown": "小丑",
    "programs": "程序", "debug": "调试", "verbs": "动词", "refs": "引用",
    "overflow": "溢出", "maps": "地图", "cells": "电池", "anomaly": "异常",
    "vary": "变化", "sight": "视觉", "lost": "已失去", "made": "已制作",
    "ingredients": "材料", "spin": "旋转", "summoned": "已召唤", "bite": "咬",
    "decay": "衰减", "release": "释放", "eject": "弹出", "export": "导出",
    "ranks": "等级", "soulcatcher": "灵魂捕捉器", "nifsoft": "软件",
    "processed": "已处理", "currently": "当前", "already": "已",
    "admins": "管理员", "not": "不", "do": "执行", "auto": "自动",
    "non": "非", "between": "之间", "external": "外部", "stop": "停止",
    "before": "之前", "roundstart": "回合开始", "require": "需要",
    "when": "当", "did": "已", "and": "与",
})

TOK.update({
    # 第五轮：长尾通用词
    "pillow": "枕头", "varsvars": "变量集", "switch": "开关", "cutoff": "阈值",
    "consume": "消耗", "degradation": "劣化", "tickets": "工单",
    "positions": "位置", "destroy": "摧毁", "assoc": "关联", "combined": "合并",
    "known": "已知", "visor": "面罩", "pull": "拉扯", "boulder": "巨石",
    "emag": "电磁破解", "poster": "海报", "read": "读取", "clients": "客户端",
    "manifest": "清单", "tmp": "临时", "machines": "机械", "tiles": "地砖",
    "cd": "冷却", "tags": "标签", "art": "美术", "canvas": "画布",
    "gradient": "渐变", "ending": "结局", "sent": "已发送", "weighted": "加权",
    "placement": "放置", "dash": "冲刺", "alien": "外星", "friend": "朋友",
    "bound": "边界", "registered": "已注册", "adjusted": "已调整",
    "enemy": "敌人", "grant": "授予", "generation": "生成", "respawn": "重生",
    "overrides": "覆盖", "edge": "边缘", "lore": "背景设定", "digi": "数码",
    "interact": "交互", "defib": "除颤器", "modsuit": "模块服", "ex": "爆炸",
    "site": "地点", "vars": "变量", "subsystem": "子系统", "border": "边界",
    "arg": "参数", "sql": "SQL", "experience": "经验", "transit": "运输",
    "sort": "排序", "lists": "列表", "caller": "调用者", "falling": "下落中",
    "fall": "下落", "weights": "权重", "tip": "提示", "underwear": "内衣",
    "background": "背景", "disable": "禁用", "wave": "波", "curr": "当前",
    "acid": "酸", "produced": "已产出", "mine": "矿", "subtype": "子类型",
    "hide": "隐藏", "form": "形态", "co2": "二氧化碳", "requirement": "需求",
    "stagger": "踉跄", "frozen": "冻结", "thunder": "雷电", "coin": "硬币",
    "sec": "安保", "gene": "基因", "platform": "平台", "parallax": "视差",
    "magazine": "弹匣", "recovery": "恢复", "take": "取", "token": "令牌",
    "common": "普通", "fluff": "附加文本", "templates": "模板", "planes": "平面",
    "away": "离开", "reserved": "预留", "global": "全局", "tally": "计数",
    "painting": "绘画", "poi": "兴趣点", "del": "删除",
})

TOK.update({
    "shake": "震动", "former": "原", "flame": "火焰", "dock": "停靠",
    "accessories": "配件", "preferred": "偏好", "antags": "敌对角色",
    "param": "参数", "over": "超过", "reduction": "缩减", "dish": "菜肴",
    "chameleon": "变色龙", "ph": "pH", "invoke": "调用", "trophy": "战利品",
    "extended": "扩展", "behavior": "行为", "associated": "关联",
    "aggro": "仇恨", "spoken": "口述", "fixed": "固定", "generic": "通用",
    "butcher": "屠宰", "vomit": "呕吐", "successful": "成功",
    "bodyparts": "身体部位", "ignored": "已忽略", "grav": "重力",
    "stuff": "物品", "eat": "进食", "chamber": "腔室", "present": "存在",
    "ghosts": "幽灵", "cure": "治愈", "conversion": "转化",
    "resistance": "抗性", "buckle": "系扣", "bleeding": "流血",
    "biotype": "生物类型", "flora": "植物群", "carp": "鲤鱼", "help": "帮助",
    "oil": "油", "sanitized": "已清洗", "aura": "光环", "iron": "铁",
    "capped": "已封顶", "probe": "探针", "dispense": "分配", "jump": "跳跃",
    "gained": "已获得", "long": "长", "rcd": "RCD", "requires": "需要",
    "format": "格式", "lid": "盖子", "liquid": "液体", "convert": "转换",
    "soup": "汤", "join": "加入", "experiments": "实验", "zombie": "僵尸",
    "ooc": "OOC", "col": "列", "resist": "抵抗", "delivery": "配送",
    "information": "信息", "setup": "设置", "joined": "已加入", "vis": "视觉",
    "member": "成员", "accesses": "权限", "discount": "折扣",
    "elements": "元素", "rot": "旋转", "band": "频段", "focus": "专注",
    "exists": "存在", "changes": "变更", "calculated": "已计算",
    "viewing": "观察", "condition": "条件", "flip": "翻转",
    "blocking": "格挡", "dog": "狗", "interactions": "交互", "husk": "干尸",
    "telegraph": "预警", "entered": "已进入", "chain": "连锁",
    "radiation": "辐射", "weak": "弱", "front": "前部", "sticker": "贴纸",
    "clumsy": "笨拙", "crystal": "水晶", "production": "生产",
    "receiver": "接收器", "shared": "共享",
    "to_x": "目标X", "to_y": "目标Y", "to_z": "目标Z", "to_turf": "目标地形",
    "payments_acc": "付款账户", "x_off": "X偏移", "y_off": "Y偏移",
    # X_to_Y 组合式整名（“to” 在中段时单独翻译会读不通，这里给出整名）
    "sound_to_play": "待播放音效", "dir_to_target": "朝向目标方向",
    "icon_state_to_use": "待使用图标状态", "message_to_send": "待发送消息",
    "type_to_check": "待检查类型", "attached_to": "已附着至",
    "damage_to_apply": "待应用伤害", "name_to_use": "待使用名称",
    "reagents_to_add": "待添加试剂", "traits_to_add": "待添加特质",
    "turfs_to_check": "待检查地形", "amount_to_give": "待给予数量",
    "diseases_to_add": "待添加疾病", "distance_to_target": "到目标距离",
    "loot_to_spawn": "待生成战利品",
})

TOK.update({
    "mid": "中部", "english": "英文", "construct": "构造", "forge": "锻造",
    "velocity": "速度", "notify": "通知", "callbacks": "回调", "act": "动作",
    "byond": "BYOND", "positive": "正面", "checks": "检查",
    "explosive": "爆炸", "half": "一半", "vehicle": "载具", "warned": "已警告",
    "symptom": "症状", "rest": "休息", "same": "相同", "dry": "干燥",
    "rust": "锈蚀", "scream": "尖叫", "gold": "金币", "hot": "热",
    "dump": "倾倒", "pickup": "拾取", "hijack": "劫持", "follow": "跟随",
    "transformation": "转化", "augment": "强化", "drained": "已抽干",
    "weed": "杂草", "expand": "扩展", "invocation": "咏唱", "fusion": "聚变",
    "vox": "沃克斯", "bloodsucker": "吸血魔", "datums": "数据",
    "visibility": "可见性", "temporary": "临时", "ruins": "遗迹",
    "ruin": "遗迹", "market": "市场", "polling": "轮询", "work": "工作",
})


# —— 人工修正表（验收代理抽查出的错译，优先于词元拼接；值为 None 表示直接跳过）——
OVERRIDES = {
    "bite_size": "咬合大小",
    "has_attacked": "已攻击",
    "was_equipped": "曾装备",
    "should_log": "应记录",
    "can_color_clothing": "可为服装上色",
    "can_color_mobs": "可为生物上色",
    "can_color_organs": "可为器官上色",
    "set_up": "已设置",
    "entry_vent": "入口通风口",
    "required_temperature_min": "最低温度要求",
    "new_ears": "新耳朵",
    "old_eye": "旧眼睛",
    "user_tongue": "使用者舌头",
    "delta_time": "时间增量",
    "valid_zones": "有效部位",
    "thrown_by": None,
    "created_by": None,
    "list_of_turfs": None,
    "spawned_spawner": "生成器",
    "dam_types": "伤害类型",
    "first_use": "首次使用",
    "dam_type": "伤害类型",
}

# 拉丁字母之间的空格 / 中文里不该粘的拉丁词
_LATIN = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"


def _merge(tokens_zh):
    """把若干词元译名拼起来：去掉相邻重复/包含，并在拉丁-拉丁之间补空格"""
    out = ""
    for zh in tokens_zh:
        if not zh:
            continue
        if not out:
            out = zh
            continue
        # 完全相同
        if out == zh:
            continue
        # 左包含右 / 右包含左（覆盖 + 覆盖层）
        if out.endswith(zh):
            continue
        if zh.startswith(out):
            out = zh
            continue
        # 拉丁接拉丁先补空格（TGUI + ID -> TGUI ID），不要走重叠合并
        if zh[0] in _LATIN and out[-1] in _LATIN:
            out += " " + zh
            continue
        # 尾部与头部重叠（已生成 + 生成器 -> 已生成器）
        overlap = 0
        for k in range(min(len(out), len(zh)), 0, -1):
            if out[-k:] == zh[:k]:
                overlap = k
                break
        if overlap:
            out += zh[overlap:]
            continue
        out += zh
    return out


PREFIX_RULES = [
    ("is_", "是否"), ("can_", "可"), ("has_", "有"), ("should_", "应"),
    ("max_", "最大"), ("min_", "最小"), ("base_", "基础"), ("current_", "当前"),
    ("last_", "上次"), ("next_", "下次"), ("old_", "旧"), ("new_", "新"),
    ("our_", "自身"), ("my_", "自身"), ("total_", "总"), ("per_", "每"),
    ("to_", "待"), ("any_", "任意"), ("all_", "全部"), ("no_", "无"),
    ("auto_", "自动"), ("non_", "非"), ("pre_", "预"), ("sub_", "子"),
]

pat = re.compile(r'^\tvar\s*(?:/[A-Za-z_0-9]+)*(?:/list)?\s*/([a-z][a-z_0-9]*)\s*(?:=|$|,)')
names = collections.Counter()
for f in REPO.rglob("*.dm"):
    if ".git" in f.parts:
        continue
    try:
        txt = f.read_text(encoding="utf-8", errors="ignore")
    except Exception:
        continue
    for line in txt.split("\n"):
        m = pat.match(line)
        if m:
            names[m.group(1)] += 1


POST_BY_SUFFIXES = ("_by",)


def translate(name):
    """返回中文译名；有任何词元不认识就返回 None（宁缺勿滥）"""
    if name.endswith("_by") and len(name) > 3:
        rest = translate_tokens(name[:-3])
        if rest:
            if rest.startswith("已"):
                rest = rest[1:]
            return rest + "者"
    if name in TOK:
        return TOK[name]
    best = None
    for prefix, zh in PREFIX_RULES:
        if name.startswith(prefix) and len(name) > len(prefix):
            rest = translate_tokens(name[len(prefix):])
            if rest:
                best = _merge([zh, rest])
                break
    if best:
        return best
    return translate_tokens(name)


def translate_tokens(text):
    parts = text.split("_")
    out = []
    for p in parts:
        if p == "":
            continue
        if p in TOK and TOK[p]:
            out.append(TOK[p])
        else:
            return None
    return _merge(out)


curated = set(re.findall(r'^\t\t"([a-z_0-9]+)" = list\(',
                         (REPO / "modular_tianguan/modules/admin_vv_editor/code/admin_vv_editor.dm")
                         .read_text(encoding="utf-8"), re.M))

rows = []
for name, count in names.items():
    if name in curated or count < 1:
        continue
    if name in OVERRIDES:
        if OVERRIDES[name] is None:
            continue
        rows.append((name, OVERRIDES[name], count))
        continue
    zh = translate(name)
    if not zh or zh == name:
        continue
    rows.append((name, zh, count))

rows.sort(key=lambda r: (-r[2], r[0]))
print(f"变量名总数 {len(names)}；已手写 {len(curated)}；自动生成 {len(rows)}")

CHUNK = 5000
chunks = [rows[i:i + CHUNK] for i in range(0, len(rows), CHUNK)]

out_lines = [
    "// 自动生成，不要手改。依据 .dm 的类型级 var 声明生成，分块存放（DM 单个初始化 proc 有过大上限）。",
]
for idx, chunk in enumerate(chunks, 1):
    out_lines.append("GLOBAL_LIST_INIT(tianguan_vv_auto_docs_%d, list(" % idx)
    for name, zh, _c in chunk:
        out_lines.append('\t' + '"' + name + '" = "' + zh + '",')
    out_lines.append("))")
    out_lines.append("")

out_lines.append("/// 运行期取全部自动词条块（避免单个初始化 proc 过大）")
out_lines.append("/proc/tianguan_vv_auto_chunks()")
out_lines.append('\treturn list(' + ", ".join("GLOB.tianguan_vv_auto_docs_%d" % i for i in range(1, len(chunks) + 1)) + ")")

OUT.write_text(chr(10).join(out_lines) + chr(10), encoding="utf-8", newline=chr(10))
print("分 %d 块写出: %s %.0f KB, %d 条" % (len(chunks), OUT, OUT.stat().st_size/1024, len(rows)))
