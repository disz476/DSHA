# 给下一个 AI 的服务器对接指南（请优先阅读本文 + `docs/SERVER_API.md`）

你拿到的压缩包是 **Godot 4.6** 项目《诡秘之主：灰雾之下》，版本号严格锁定 **1.2.7**（不要擅自改 `project.godot` / `export_presets.cfg` 的版本号）。
作者代号：FS；内部工具名：灰雾织机 GreyLoom。

## 快速开始

1. **导入工程**：Godot 4.6 直接导入根目录 `project.godot`（源码包根级就是 `project.godot`）。
2. **启动参考权威服务器（本机联调）**：
   ```bash
   cd server_reference
   python3 server.py --host 0.0.0.0 --port 8787
   ```
   - 零第三方依赖（只用 Python 标准库），数据库默认建在 `server_reference/data/grayfog.db`。
   - 默认自动读取 `../data/meta/meta.json` 的口令盐与加盐 SHA256 摘要（原文不在仓库中）。
   - 安卓真机联调时，服务器 URL 填电脑局域网地址（如 `http://192.168.1.10:8787`），并在手机与电脑同一局域网、防火墙放行 8787 端口。
3. **客户端连服务器**（三种方式任选）：
   - 游戏内「设置」面板如已暴露服务器地址输入框可直接填；或
   - 运行时在控制台/代码调用：
     ```gdscript
     ServerBridge.set_server_url("http://192.168.1.10:8787")
     ```
   - 或修改 `data/meta/meta.json` 的 `authority_server_url` 为默认服务器地址（注意：`ServerBridge` 只会在自身 `base_url` 为空时读取它作为初始值，若玩家之前保存过 `user://server_bridge.cfg` 则以保存值为准；可用 `set_server_url` 强制更新）。

## `ServerBridge` 速查（Autoload 已注册，直接全局访问）

所有异步接口最后一个参数都是回调 `func(res: Dictionary) -> void`，`res["ok"]` 判成败：

```gdscript
# 账号
ServerBridge.register_account("username", "password6+", "昵称", cb)
ServerBridge.login("username", "password6+", cb)
ServerBridge.guest_login("昵称", cb)      # 移动端一键游客登录
ServerBridge.fetch_me(cb)
ServerBridge.logout(cb)

# 专属口令（已由 MetaProgress.authenticate_authority 自动走 ServerBridge）
ServerBridge.verify_authority(phrase, cb)  # cb 收到 {ok, message, authority_token, expires_at}

# 云端多槽存档（不碰本地 user://saves 文件，只存服务器）
ServerBridge.cloud_upload(1, cb)                 # 乐观锁上传；409 时 res.code == "revision_conflict", res.server_revision
ServerBridge.cloud_upload(1, cb, true)           # 强制覆盖（base_revision = -1）
ServerBridge.cloud_download(1, cb, true)         # 校验 sha256 后自动应用到 GameState/WorldSim；第三个参数 false 则只返回数据不覆盖当前角色
ServerBridge.cloud_list(cb)

# 心跳/公告/排行榜
ServerBridge.send_heartbeat(cb)
ServerBridge.leaderboard("sequence", 20, cb)
ServerBridge.submit_score("sequence", 7.0, {"name": GameState.player_name}, cb)

# 探活与状态
ServerBridge.probe_server(cb)
print(ServerBridge.status_info())   # {base_url, online, logged_in, last_rtt_ms, ...}

# 自定义接口（你做交易行/邮件等扩展时直接用底层请求，自动带 Bearer token 与超时处理）
ServerBridge.call_api("/api/v1/market/orders", HTTPClient.METHOD_GET, {}, true, cb)
```

重要信号（可 `connect` 驱动 UI）：
- `request_completed(endpoint: String, ok: bool, status_code: int, data: Dictionary)`
- `account_changed(logged_in: bool, player_id: String, username: String)`
- `cloud_save_completed(slot: int, direction: String, ok: bool, message: String)`（direction 为 `"upload"` 或 `"download"`）
- `server_notice(text: String)` —— 心跳拿到新公告时触发；公告内容来自服务器数据库同目录的 `server_notice.txt`。
- `connection_changed(online: bool, base_url: String)`

## 导出 APK 与签名覆盖安装（重要）

- 压缩包里已带 `export/release.keystore`，且 `export_presets.cfg` 的 `keystore/release` 已写成项目相对路径 `export/release.keystore`（不需要在你机器上改绝对路径）。
- 一键导出：`GODOT_BIN=/path/to/Godot_v4.6 ./tools/export_android.sh`（或 Godot 编辑器里直接「项目 → 导出 → Android → 导出发布版」）。
- 打出来的 APK 与交付给你的原版 **签名相同**（alias `grayfog`），玩家可以**直接覆盖安装**而不报签名冲突、不丢存档。请勿随意换成另一个 keystore。
- 切勿把 `export/release.keystore` 提交到公开仓库或放进 APK（Godot 的 `all_resources` 不会把 `.keystore` 打进资源包，`server_reference/` 也已加入导出排除）。

## 注意事项与坑

- **不要删除 `ServerBridge` autoload 或改它的方法名/参数顺序**，UI 与 `MetaProgress` 已接入。
- 客户端所有请求都是非阻塞异步的，且有超时与队列，**不要用同步循环 `while` 等 `request_completed`**。
- 用户专属口令**绝不能写进任何脚本、测试、JSON 或日志**。本工程的自动化测试只用一次性假摘要（环境变量 `GRAYFOG_AUTHORITY_SHA256`）验证服务端校验链路。
- 局域网 ENet 联机在 `scripts/systems/net_manager.gd`（单例名 `Net`），与公网权威服务器分工独立；如果要把局域网联机升级为公网联机，请保留 `Net` 的同步协议，由你的服务器提供房间分配或中继。
- 代码规范坑：本工程把 GDScript 警告视为错误——JSON/字典取出的值先 `var x: String = str(...)` 或 `var x: Dictionary = ...`，不要写 `var x := dict["k"]`（Variant 推断报错）；`str(x).substr(0, n)` 而非 `str(x)[:n]`。
