# 联机完善说明（ATLAS 2026-12-31）

## 本轮改动
- Net 新增 WebSocket(TCP) 传输，与原 ENet(UDP) 并存，联机大厅可切换；双方必须一致。
- 加入连接 12 秒超时与明确失败提示（原版连错 IP 会一直卡「正在连接」）。
- 记住上次 IP/端口/传输方式（user://net_settings.cfg），大厅自动回填。
- 「复制我的房主地址」一键复制；异地联机步骤与排错写进大厅提示。
- 修重复开房/加入时信号重复连接报错（_wire_signals 只连一次）。
- 新增双实例实测脚本 tests/net_dual_test.gd。

## 实测
- WebSocket 双实例（本机 127.0.0.1:7777）：加入、位置同步（双向）、聊天均通。
- ENet 本机未测通：ATLAS 沙盒禁止 UDP bind（Python 验证 Operation not permitted），是环境限制不是游戏 bug；真机同 Wi-Fi 仍可用 ENet。
- 全量回归 612 通过 / 0 失败 / 0 SCRIPT ERROR。未真机验证。

## 异地联机（朋友约 10km，免费）
推荐虚拟局域网，两台手机都装同一款（蒲公英 / ZeroTier / Tailscale 免费版），
登录同一账号或加入同一网络 → 房主看虚拟 IP → 游戏联机大厅选 WebSocket →
创建房间 → 复制房主地址发朋友 → 朋友填虚拟 IP、选 WebSocket 加入。
Altare 免费服务器不适合做中继：免费端口池仅 1 个且被 SSH 占用，无公网 UDP/TCP 入口；
临时隧道不稳定，不作为正式方案。ServerBridge/server_reference 适合以后做账号/云存档，
需有公网入口时再部署。
