// THIS IS A TIANGUAN UI FILE - 天关模块 GuideBrowser 的偏好条目
//
// 对应 modular_tianguan/modules/guide_browser/code/guide_prefs.dm 里的
// /datum/preference/toggle/tianguan_guide_button（savefile_key = tianguan_guide_hud_visible）。
import { CheckboxInput, type FeatureToggle } from '../base';

export const tianguan_guide_hud_visible: FeatureToggle = {
  name: '在左上角显示指南按钮',
  category: 'UI',
  description:
    '默认开启。取消勾选后左上角 HUD 的「指南浏览器」快捷按钮立即隐藏；隐藏时仍可通过 OOC 栏「指南浏览器」打开目录。',
  component: CheckboxInput,
};
