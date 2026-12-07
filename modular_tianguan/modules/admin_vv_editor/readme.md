# 变量面板（TGUI）

管理员可以从右键菜单或原版 VV 打开「查看变量(tgui)」。面板提供中文分组、变量用途、当前值和类型，并可查看对象及列表的下级内容。

- 任意管理员可以查看、刷新和下钻。服务端沿用对象的可见性限制。
- 写入要求 R_VAREDIT 及原版 VV 的字段权限。对象仍可拒绝写入。成功的写入会记录在管理日志。
- 图标和音效字段可从游戏资源中选择文件，图标状态按当前图集显示候选。空值可填数字、布尔值、类型路径或文本。
- 对象字段必须已经声明。普通列表可以修改项或添加关联键值，写入时由所属对象校验。特殊列表可查看。原版 VV 按钮在列表视图打开所属对象。

自动词条由模块的 tools/vv_auto_docs.py 生成到 code/_vv_auto_docs.dm。手写译名和用途说明在 code/admin_vv_editor.dm，自动组合译名会在说明中标明。

## 上游文件接线

- code/__DEFINES/vv.dm 定义原版 VV 的跳转动作。
- code/datums/datumvars.dm 和 code/modules/admin/view_variables/view_variables.dm 添加原版 VV 入口。
- code/modules/admin/view_variables/topic.dm 在校验管理令牌后处理只读入口。
- code/modules/admin/view_variables/modify_variables.dm 让 VV 字段锁检查使用 TGUI 操作者。
- tgstation.dme 加载模块及生成词条。
