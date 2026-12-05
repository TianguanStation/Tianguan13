# admin_vv_editor —— 变量面板(tgui)

给管理员用的变量查看/编辑器，TGUI 实现，与上游原版 View Variables（下称 VV）**并存**，不替换。

## 入口

1. 右键任意 datum →「查看变量(tgui)」
2. 原版 VV 窗口的下拉菜单 →「查看变量(tgui)」（跳到同一面板）

## 功能

- 变量按 **基础 / 外观 / 物理 / 物品 / 生物 / 机械 / 地形 / 区域 / 试剂 / 组件 / 特效 / 其它** 分组
- 每行：中文译名 +（下方）变量原名 + 类型徽标 + 编辑控件
- **译名分两层**：手写词条（232 条，带可选值与生效说明）+ 自动组合译名（20,883 条，按变量名拆词拼接，分 5 块存放、运行期合并）
- `?` 显示该变量的用途、当前值、类型；分组标题下另有「这类变量在哪一步生效」的说明
- 值控件按变量语义给候选：
  - `icon_state` → 该 dmi 的全部 state
  - `icon` / `base_icon_state` → `icons/` 下全部 `.dmi`
  - 名字含 `sound` / `audio` → `sound/` 下全部音频
  - 名字含 `color` → 常用色板
  - `dir` → 八方向
- **类型判定只看值本身**（数字永远是数字，不会因为值等于 0/1 就变成开关）；输入框**不预填**，当前值只做占位提示
- `null` 值可填数字 / `TRUE` `FALSE` / `/类型路径` / 文本（自动识别）
- 对象与列表值可点 `→` 在新面板内继续下钻（任意层级都停在本面板），列表以「位置 · 键 → 值」渲染
- 「新增键值」：列表直接加键；对象写入 `vars`（等价原版 VV 对 vars 的编辑）

## 权限模型（与原版「查看变量」同口径）

| 动作 | 要求 |
|---|---|
| 看到右键动词 / 打开面板 | **任意 admin（`client.holder` 非空）**，与 rank 权限位无关——和原版 `debug_variables` 一致 |
| 修改/新增变量 | 额外要求 `R_VAREDIT`（原版 VV 的 topic 也是这个门槛） |
| 普通玩家 | **完全没有入口**：admin 动词表只对 admin 构建（非 admin 调用会 `CRASH`），且 `ui_status` 对无 holder 者返回 `UI_CLOSE` |

## 文件

| 文件 | 作用 |
|---|---|
| `code/admin_vv_editor.dm` | 面板 datum、词条表、候选值、编辑逻辑、右键菜单动词 |
| `tools/vv_auto_docs.py` | 词条生成器（改完重跑即可） |
| `code/_vv_auto_docs.dm` | **自动生成**（勿手改）：`tianguan_vv_auto_docs_1..5` 五块 + `/proc/tianguan_vv_auto_chunks()`，变量名 → 组合译名 |
| `tgui/packages/tgui/interfaces/TianGuanVVEditor.tsx` | 前端界面 |

自动词条由 `%TEMP%\vv_auto_docs.py` 生成：扫描全仓 `.dm` 的 `var/xxx` 声明 → 按 `_` 拆词 → 查词元表拼接；**词元不全就跳过**（宁缺勿滥，避免半中半英的错译）。

## TG Proc/File Changes

| 文件 | 改动 | 标记 |
|---|---|---|
| `code/__DEFINES/vv.dm` | 新增 `#define VV_HK_TIANGUAN_VV "tianguan_vv"` | `// TIANGUAN EDIT ADD` |
| `code/datums/datumvars.dm` | `vv_get_dropdown()` 增加「查看变量(tgui)」下拉项；`vv_do_topic()` 处理该 href（上游点名的 datum 侧扩展点） | `// TIANGUAN EDIT ADD` |
| `code/modules/admin/view_variables/view_variables.dm` | VV 页面顶部 `Refresh` 旁注入常驻链接（**仅 datum 页面**渲染，列表页面不渲染以免点了没反应） | `// TIANGUAN EDIT ADD` |

**没有**改动 `code/modules/admin/view_variables/topic.dm`——该文件头明确写着“不要往这里加东西”，因此列表目标的跳转不做（列表仍可从对象的列表变量点 `→` 进入本面板）。

除上表外不触碰 core；`tgstation.dme` 仅新增 2 行 include。

## 已知限制

- 原版 VV 对**列表目标**用的是硬编码下拉列表，不含本入口；列表请从对象里的列表变量点 `→` 进入
- 自动组合译名可能不够准确（例如多词组合的语序），`?` 里会标注「自动组合译名」
- 未覆盖的变量显示英文原名，不影响编辑
