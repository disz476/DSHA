# 架构说明

## 1. 分层

```
Main (Node, scenes/main.tscn)
├── WorldLayer (Node2D)
│   └── World (Node2D)                 世界胶水层：地图/战斗/交互/掉落/重生
│       ├── CanvasModulate             按小时与天气调色（2.5D 光照氛围）
│       ├── ChunkManager               区块流式加载、瓦片图集、固定地图渲染
│       ├── Player (Actor)             玩家
│       ├── Enemy / NPCActor           敌人与 NPC
│       ├── WorldObject                采集点、宝箱、门、祭坛、家具
│       └── FX / FloatingText / ZoneEffect
├── HUD (CanvasLayer, layer=10)        全部界面，程序化构建
└── TitleLayer (CanvasLayer, layer=5)  标题与建角
```

Autoload 顺序（有依赖，不可随意调换）：

`EventBus → GameData → WorldClock → GameState → SaveManager → WorldSim`

- **EventBus**：全局信号（`notification`、`item_gained`、`inventory_changed`、`clock_tick`、`combat_event` 等）。系统之间只通过信号与显式调用通信，不互相持有引用。
- **GameData**：只读数据中心。启动时扫描 `data/**` 建立索引：`pathways`、`sequence_index`、`ability_index`、`items`、`recipes`、`lore`、`regions`、`factions`、`npcs`、`quests`、`world_events`、`fixed_maps`、`enemies`。提供 `pathway()/sequence()/sequence_abilities_upto()/adjacent_pathways()/item()/enemy()/region()` 等访问器。
- **WorldClock**：世界时间（分钟为最小单位），派生小时/日/季节/天气，`total_minutes` 是存档与模拟的时间基准。
- **GameState**：玩家与国际状态（属性、背包、装备、途径/序列/消化、金钱、声望、任务、标记、已知配方/文献、flags）。
- **SaveManager**：5 槽位 JSON 存档，`SAVE_VERSION` + 迁移钩子。
- **WorldSim**：地区/势力/事件的抽象模拟，玩家不在场也推进。

## 2. 数据驱动

### 2.1 途径
`data/pathways/<short>.json`：

```json
{
  "id": "pathway_fool",
  "name": "愚者",
  "short": "fool",
  "group": "secrets",
  "group_name": "诡秘之主",
  "source": "源堡",
  "adjacent": ["pathway_door", "pathway_error"],
  "sefirah": "源堡",
  "uniqueness": {"id": "item_unique_fool", "name": "愚者途径的唯一性", "desc": "…"},
  "sequences": [
    {
      "seq": 9, "name": "占卜家", "tier": "low",
      "effects": "…",
      "abilities": [
        {"id": "fool_s9_00_…", "name": "占卜", "kind": "divination",
         "type": "active", "desc": "…", "cooldown": 8, "cost": 6,
         "params": {"mode": "direction"}, "tags": ["divination"]}
      ],
      "acting": {"rules": [{"tag": "divination", "desc": "…", "weight": 1.2}],
                 "daily_cap": 14, "note": "…"},
      "ritual": null,
      "loss_of_control": "…",
      "recipe": {"main": ["…"], "aux": ["…"], "condition": "…"}
    }
  ]
}
```

序列 5 及以上的 `ritual` 为 `{name, desc, requirements:[…]}`。
`recipe.main/aux` 是中文材料名，`build_data.py` 会同步生成对应的 `item` 与 `recipe` 条目，保证「文本设定」与「可玩数据」一一对应、不脱节。

### 2.2 能力协议
`AbilityEngine.flatten()` 把 `params` 展平到顶层，之后按 `kind` 分派：

| 类别 | kind |
| --- | --- |
| 伤害 | damage, dot, drain, mark |
| 恢复/防护 | heal, shield, revive, dispel |
| 增益/减益 | buff, debuff, curse, aura |
| 控制 | control, mind, dream, puppeteer |
| 位移/空间 | teleport, movement, stealth, clone |
| 召唤 | summon, summon_minion |
| 信息/仪式 | divination, ritual, resource, terrain, luck, utility, craft, steal, transform |
| 被动 | passive（装载时由 `apply_passives()` 折算进属性） |

新增机制只需在 `ability_engine.gd` 增加一个 `_xxx()` 处理器并在分派表登记，不需要改任何途径数据。

## 3. 地图与渲染

- 不使用物理引擎。`Actor` 是 `Node2D`，移动由 `World` 按瓦片做轴分离碰撞（3×3 采样点 `is_walkable`），保证确定性与低开销，也让无头测试可以直接驱动。
- `ChunkManager` 启动时用 `Image` 逐像素绘制 18 格瓦片图集（草/路/水/树/岩/地板/墙/沙/雪/沼/瓦砾/祭坛/栅栏/房屋/门/集市/楼梯/窗），构造 `TileSetAtlasSource → TileSet → TileMapLayer`。overworld 每个区块一个 `TileMapLayer`，按玩家位置流式加载/卸载；固定地图与 Roguelike 共用 `setup_grid` 单层渲染。
- 区块卸载时把玩家造成的覆盖（采集、开箱、击杀精英）存进 `overrides`，再次进入时回放，实现「离开再回来，世界记得你做过什么」。
- 光照：`CanvasModulate` 按小时与天气整体调色，玩家挂 `PointLight2D`（运行时生成 256×256 径向渐变），夜间能量提高；标题界面必须把 `canvas_mod.visible` 关掉，否则会把标题一起压暗。
- **Camera2D 注意**：世界里的相机只作用于默认画布。任何界面（标题、HUD）都必须放进 `CanvasLayer`，否则会被相机一起平移出屏幕。

## 4. 时间与模拟

```
WorldClock.total_minutes
   ├─ 每帧累计 → 分钟变化 → EventBus.clock_tick
   ├─ 每 5 分钟：WorldSim.tick_minute()   地区/势力/事件演化
   ├─ 每小时：NPC 日程刷新、商店补货、价格系数更新
   └─ 每天：扮演消化上限重置、WorldSim 编年史落笔
```

`WorldSim` 只做「抽象态」计算（繁荣、治安、紧张、动荡、影响力、事件池），不依赖任何节点是否加载；因此玩家在 Roguelike 里待一整天，地表世界照样变化，回到地面能看到新的世界事件与价格。

## 5. 存档

- 路径 `user://saves/slot_<n>.json`，`SAVE_VERSION = 1`。
- 写入：`GameState.to_dict()` + `WorldClock` + `WorldSim.export_state()` + 当前地图与玩家坐标 + `ChunkManager` 覆盖层。
- 读取：校验版本 → 迁移 → 恢复 autoload 状态 → `World` 重新 `enter_fixed/enter_overworld` → `Player.sync_from_state()`。
- 自动存档点：进入新区域、晋升成功、退出 Roguelike。

## 6. 测试

`tests/tests.gd`（`class_name Tests`）以 103 条断言覆盖：数据完整性（22×10、每序列配方）、地形确定性、区块 16×16、战斗数学（护甲/元素/护盾）、技能引擎 6 类机制与「所有 kind 都有实现」、背包堆叠与序列化、晋升全链路、任务三阶段推进、Roguelike 可复现、世界模拟推进、真实世界运行（移动/攻击命中/对话/区块滚动/Roguelike 进出）、12 个面板可打开、存档往返。

运行：`godot --headless --path . -- --test`，退出码 0 = 全绿。

材料链路同样有断言：未鉴定材料禁止熬制、鉴定成功后放行、同途径替代材料可被找到、序列 3 的晋升在缺少唯一性时被拦截、8→7 的完整晋升链路（药水→判定→设置序列→消化重置）。

## 7. 扩展检查清单

1. 新数据先跑 `python3 tools/build_data.py`，再跑自检，确认 `GameData` 计数与配方数量同步。
2. 新脚本遵守：不在 `static func` 里直接依赖场景树；跨系统交互走 `EventBus` 或显式参数。
3. 新面板：在 `HUD.PANELS` 注册 → 写 `_build_xxx()` → 在 `main._unhandled_input` 绑定按键。
4. 每次改动后至少跑一次 `--headless -- --test` 与一次 `--shots`，确认没有脚本错误、面板不是空的。
