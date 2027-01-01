# 本轮新系统对接速查（供服务器/联机 AI 参考）

## Autoload 新增
- `EconomicLife` (`scripts/systems/economic_life_system.gd`)：货币换算 `fmt(pence)`、银行定期 `deposit_fixed/withdraw_fixed`、贷款 `borrow_loan/repay_loan`、股票走势 `price_series` 与分红 `pay_dividends`、赛马 `create_race/step_race`、刮刮乐 `new_lottery_ticket/mark_lottery_cells/settle_lottery`、塔罗 `start_fortune/flip_fortune_card/interpret_fortune`、押镖 `accept_escort/on_enemy_killed/complete_escort`。
- `DetectiveSystem` (`scripts/systems/detective_system.gd`)：委托板 `make_board`、接案 `accept_case`、取证 `collect_clue`、抱宠物 `pickup_target`、交付 `settle_case`、指认 `deduce`、放弃 `abandon_case`、通缉 `accept_wanted/wanted_list/abandon_wanted`；地图就绪钩子 `on_world_ready(world)`、帧钩子 `tick_world(world, delta)`、击杀钩子 `on_enemy_killed(e)`。
- `LootRollSystem` (`scripts/systems/loot_roll_system.gd`)：信号 `queue_changed`、`roll_finished`；`offer_items(entries, source_name)`、`choose("need"|"greed"|"pass")`、`next_item()`、`pickup_ground_items(obj, world)`；联机 RPC 由 `Net` 转发至 `on_net_loot_offer` / `on_host_net_choice` / `on_net_loot_result`。
- 静态类 `SovereignCheats`：所有静态接口首行校验 `MetaProgress.cheat_active()`，未授权一律拒绝。

## Net 新增 RPC 与信号
- 信号：`switch_map_requested(map_id)`（房主地图同步）。
- RPC：`_rpc_room_info(map_id, host_name)`、`net_offer_loot(uid, item_id, count, source_name)`、`rpc_request_loot_offer(json_items, source_name)`、`rpc_submit_loot_choice(uid, mode)`、`net_loot_result(uid, item_id, count, winner_peer, winner_name, detail)`。掉落分配 `loot_uid` 去重记录在 `GameState.flags["roll_awarded_uids"]`。

## 存档隔离
- 联机专用文件：`user://saves/coop_session.json`；进入联机前单机快照：`user://saves/pre_coop_snapshot.json`。
- `Net.active == true` 时 `SaveManager.save_game` 自动重定向到联机文件；`Net.leave_coop_and_restore(world)` 退出联机并还原单机快照。
