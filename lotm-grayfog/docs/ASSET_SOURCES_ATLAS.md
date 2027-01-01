# ATLAS 素材来源（2026-12-31 轮）

## Blender 自建模渲染（本轮新增 12 件）
工具：Blender 4.0.2（Ubuntu apt 免费安装），脚本 `tools/atlas_blender_props.py`，
Cycles CPU 渲染 256×256 透明 PNG，正交 3/4 视角。全部为 ATLAS 原创建模，
无第三方素材、无版权问题，可自由使用/修改/再分发。

| 文件 | 内容 | 接入位置 |
|---|---|---|
| assets/art/props/atlas_gas_lamp.png | 维多利亚煤气路灯 | 街道散布 |
| assets/art/props/atlas_crystal_cluster.png | 紫/青/红水晶簇 | 药剂店/遗迹/灵性残响本体 |
| assets/art/props/atlas_candle_altar.png | 蜡烛祭坛 | 教堂旁/扮演锚点本体 |
| assets/art/props/atlas_coffin.png | 木棺（金十字） | 墓地 |
| assets/art/props/atlas_bookshelf.png | 彩色书架 | 书店 |
| assets/art/props/atlas_cauldron.png | 魔药坩埚 | 酒馆/药剂店 |
| assets/art/props/atlas_tarot_table.png | 塔罗占卜桌 | 剧院 |
| assets/art/props/atlas_gargoyle.png | 石像鬼（红眼） | 教堂/遗迹 |
| assets/art/props/atlas_fog_lantern.png | 灰雾提灯 | 街道散布 |
| assets/art/props/atlas_steam_valve.png | 蒸汽阀门 | 工厂 |
| assets/art/props/atlas_gravestone.png | 墓碑+烛 | 墓地 |
| assets/art/props/atlas_pocket_watch.png | 怀表座钟 | 商店/钟楼 |

## 外部素材库尝试（未成功，诚实记录）
- Kenney（CC0）官网直链、OpenGameArt、GitHub 镜像：本机网络代理返回 403/404，
  未能下载。未使用任何来源不明素材，未用 SVG 冒充。
- 后续若网络放行，优先 Kenney CC0 / OpenGameArt CC0，并在此登记许可证。

## 本轮特效与玩法
- 特效：FX 新增 intuition（灵视之眼）/ echo_pulse（卜杖脉冲）/ anchor（锚点烛环）；
  spawn_effect 增加 CPUParticles2D 粒子爆发层（暴击/仪式/治疗/复活/锚点/直觉/残响/召唤/领域，
  精简档粒子减半，同屏上限沿用原有 40/96 限制）。
- 玩法：scripts/systems/atlas_mysteries.gd 三机制——灵性直觉危险预感、
  卜杖寻物·灵性残响、扮演锚点（每日一次静立祭坛）。
  原著依据：扮演法/锚/失控、灵性直觉、卜杖法（本轮已联网查证）。
  状态存 GameState.flags/stats_counters 带默认值，旧存档兼容。
- 验证：全量回归 628 通过/0 失败（含新增 16 项）；WebSocket 双实例复测通；
  截图 docs/screens/atlas_props_fx.png。未真机验证。
