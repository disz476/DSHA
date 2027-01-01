# 灰雾之下（v1.2.7）服务器接口规范 — ServerBridge API

本文档面向**负责给本游戏对接服务器的人或 AI**。客户端已经内置完整的 `ServerBridge` Autoload 和一套可直接运行的参考权威服务器（`server_reference/server.py`）。你可以直接启动参考服务器联调，也可以完全用其他语言/框架（Go / Node.js / Python FastAPI / C#）重写服务端——只要遵守本文档的 HTTP 契约即可。

---

## 1. 客户端组件与位置

| 组件 | 路径 / 名称 | 作用 |
|---|---|---|
| `ServerBridge`（Autoload 单例） | `scripts/core/server_bridge.gd` | 全部云端 HTTP 请求、令牌持久化、云端存档校验、心跳、排行榜 |
| `MetaProgress` | `scripts/core/meta_progress.gd` | 专属口令裁决入口 `try_cheat_server` / `authenticate_authority`，已改为优先调用 `ServerBridge.verify_authority` |
| 参考服务器 | `server_reference/server.py` | Python 3 纯标准库（`http.server` + `sqlite3`），无需 pip 安装任何包 |
| 局域网多人（独立模块） | `scripts/systems/net_manager.gd`（Autoload 名 `Net`） | 基于 ENet 的局域网联机（`host`/`join`/同步位置与聊天），**与 `ServerBridge` 互不冲突** |

服务器地址优先级：
1. `ServerBridge.base_url`（运行时 `ServerBridge.set_server_url("https://...")` 会持久化到 `user://server_bridge.cfg`）；
2. `data/meta/meta.json` 中的 `authority_server_url`（`ServerBridge` 启动时会自动读取它作为初始 `base_url`）。

开发联调地址示例：`http://127.0.0.1:8787`。
> 注意：安卓真机上 `127.0.0.1` 指手机自己，联调局域网上的电脑请用电脑局域网 IP（如 `http://192.168.1.10:8787`）；正式环境请使用 HTTPS 并在服务器或网关配置证书。

---

## 2. 通用协议约定

- 编码：UTF-8，请求与响应均为 `application/json`。
- 客户端自动附加请求头：
  - `Content-Type: application/json`
  - `X-Device-Id: <持久化随机设备ID>`
  - `X-Client-Version: 1.2.7`
  - `Authorization: Bearer <token>`（已登录且 `use_auth=true` 时）
- 所有响应均为 JSON 对象（Dictionary），公共字段：
  - `ok`（bool）：业务是否成功。4xx/5xx 时客户端也会把缺失的 `ok` 补为 `false`。
  - `message`（String）：可直接展示给玩家的提示（不泄露敏感信息）。
  - 客户端额外附加 `http_status`（int）；401 时附加 `auth_expired: true`。
- 失败 `code` 常见值：`network_error`、`timeout`、`bad_json`、`offline`（未配置服务器）、`bad_username`、`weak_password`、`username_taken`、`bad_credentials`、`unauthorized`、`rate_limited`、`sha256_mismatch`、`bad_payload`、`revision_conflict`、`save_not_found`、`in_transit`。

---

## 3. 接口清单

### 3.1 探活与元信息
- `GET /healthz`（无需鉴权）→ `{ok, service, version, time}`
- `GET /api/v1/info`（无需鉴权）→ `{ok, version, auth, authority_endpoint, save_concurrency, endpoints[]}`

### 3.2 账号认证
- `POST /api/v1/auth/register` `{username, password, nickname, device_id, client_version}`
  - 约束：`username` 2~32 位中英文/数字/`_`/`-`；`password` ≥ 6 位。用户名重复返回 **409** `username_taken`。
- `POST /api/v1/auth/login` `{username, password, device_id}` → 成功返回 `token` 与 `player`；失败 **401** `bad_credentials`。
- `POST /api/v1/auth/guest` `{nickname, device_id, client_version}` → 免注册快速游客号（`is_guest=true`），返回 `token` 与 `player`。适合移动端一键进入，之后可引导绑定正式账号（可在参考服务器上扩展 `POST /api/v1/auth/bind`）。
- 成功响应统一格式：
  ```json
  {"ok": true, "token": "tok_...", "message": "...", "player": {"player_id": "p_...", "username": "...", "nickname": "...", "is_guest": false, "created_at": 1760000000.0}}
  ```
- `POST /api/v1/auth/logout`（Bearer）→ 服务端吊销当前 token；客户端无论成败都会清空本地 token。
- `GET /api/v1/auth/me`（Bearer）→ `{ok, player}`。

### 3.3 专属口令服务端校验
- `POST /authority/verify`（兼容旧端点）与 `POST /api/v1/authority/verify`（等价别名），均**无需账号登录**。
- 请求体：`{"phrase": "<已去除空格/全角空格/换行的口令>", "device_id": "...", "client_version": "1.2.7"}`。
- 服务端计算：`sha256_hex(authority_salt + normalize_phrase(phrase))` 与 `authority_phrase_sha256` 做常数时间比较（`hmac.compare_digest`）。
  - 参考服务器自动从 `data/meta/meta.json` 读取 `authority_salt` 与 `authority_phrase_sha256`（也可用环境变量 `GRAYFOG_AUTHORITY_SHA256` 覆盖）。**真口令原文从不写入任何文件或代码**。
- 成功（HTTP 200）：
  ```json
  {"ok": true, "message": "灰雾认出了你。专属权柄已开启。", "authority_token": "auth_...", "expires_at": 1760003600.0}
  ```
- 失败（HTTP 200 或 429）：
  - 口令错误：`{"ok": false, "message": "灰雾没有回应。"}`（绝不提示长度或接近程度）
  - 触发限流：HTTP 429 `{"ok": false, "code": "rate_limited", "message": "..."}`（参考实现：同 IP+设备 60 秒内最多 15 次）
- 客户端处理：验证成功后保存 `authority_token` 和 `expires_at`，调用 `MetaProgress._grant_authority()` 解锁权限，返回给 UI `{ok, message, authority_token, expires_at}`。

### 3.4 云端多槽存档（revision 乐观锁 + SHA256 字节级校验）
客户端上传的负载结构（与本地 `SaveManager` 存档完全同构）：
```json
{
  "version": 1,
  "meta": {"name": "角色名", "sequence": "途径·序列名", "date": "...", "playtime": 123.0, "zone": "...", "saved_at": "..."},
  "state": { "…GameState.to_dict()…": true },
  "world": { "…WorldSim.export_state()…": true }
}
```
为消除不同语言 JSON 键排序/转义差异造成的哈希不一致，协议直接传**字符串原文 `payload_json`**：

- `GET /api/v1/saves`（Bearer）→ `{ok, saves: [{slot, revision, sha256, meta, bytes, updated_at}]}`
- `GET /api/v1/saves/{slot}`（Bearer）→ `{ok, slot, revision, sha256, size_bytes, payload_json, meta, updated_at}`；无存档返回 **404** `save_not_found`。
- `POST /api/v1/saves/{slot}` 或 `PUT /api/v1/saves/{slot}`（Bearer）：
  ```json
  {
    "slot": 1, "base_revision": 0, "sha256": "<sha256(payload_json UTF-8 字节)>",
    "size_bytes": 12345, "payload_json": "<完整存档 JSON 字符串>", "meta": { "...": "..." }
  }
  ```
  - 校验规则：
    1. `sha256` 若提供，必须等于 `SHA256(payload_json 的 UTF-8 字节)`，否则 **400** `sha256_mismatch`；
    2. `base_revision == -1` 表示**强制覆盖**（忽略当前版本号）；
    3. 否则要求 `base_revision` 等于服务器当前 `revision`（服务器无此槽时视为 `0`）；不等则返回 **409**：
       `{"ok": false, "code": "revision_conflict", "server_revision": 当前版本号, "message": "..."}`。
  - 成功写入：`revision` 变为 `cur_rev + 1`，返回 `{ok, slot, revision, sha256, updated_at, message}`。
- 客户端下载时**先重新计算 `sha256(payload_json)` 与响应中的 `sha256` 比对**，一致后才 `JSON.parse_string` 并应用到 `GameState` 与 `WorldSim`；校验失败拒绝读取并回调 `code="sha256_mismatch"`。
- 槽位范围：0~20（游戏本地手动槽位 1~4、自动存档槽 0；1~4 与本地对齐）。车厢旅途中（`in_transit`）客户端阻止上传。

### 3.5 心跳与服务器公告
- `POST /api/v1/heartbeat`（登录后客户端每 60 秒自动发送一次，可关 `ServerBridge.heartbeat_enabled = false`）：
  - body：`{device_id, client_version, player_name, sequence, sequence_rank, zone, playtime}`
  - 响应：`{ok, server_time, notice, message}`。若 `notice` 非空且与上次不同，客户端发出 `server_notice` 信号（UI 可监听后弹公告或跑马灯）。
  - 参考服务器公告读取自 `<数据库目录>/server_notice.txt` 文件内容（改文件即生效，无需重启）。

### 3.6 排行榜
- `POST /api/v1/leaderboard`（Bearer）`{category, score, sequence, extra}` → 服务端按 `(user_id, category)` 保留玩家历史最高分，返回 `{ok, category, best_score, rank}`。
- `GET /api/v1/leaderboard?category=sequence&limit=20`（无需登录）→ `{ok, category, entries: [{rank, nickname, sequence, score, updated_at}]}`。
- 推荐 `category`：`sequence`（序列进度，可用 `10 - sequence`）、`wealth`（财富便士）、`divinity`（神性/弑神积分）、`boss_kills`。接口本身接受任意 ≤32 位字母数字下划线 category，方便后续扩展。

---

## 4. 扩展预留建议（给下一个 AI）

参考服务器只实现了核心闭环（认证/口令/云存档/心跳/排行榜），**预留但尚未实现的玩法后端**建议你在参考服务器基础上增加同名前缀路由，并在 `ServerBridge` 里用现成的 `call_api(...)` 一行接入：

- 交易行/拍卖行寄售：`GET/POST /api/v1/market/orders`、`POST /api/v1/market/orders/{id}/buy`（建议服务端校验物品 ID 存在于 `data/items/items.json`、货币与库存原子扣减，防复制）。
- 邮件/附件：`GET /api/v1/mail`、`POST /api/v1/mail/{id}/claim`。
- 组织/教会跨服榜、定期源质争夺赛季结算：复用 `scores` 表加 `season` 列。
- 局域网 `Net` 与公网服务器结合：公网服务器可做房间大厅/邀请码签发（如 `POST /api/v1/rooms` 返回 `{room_code, relay_addr, token}`），内层实时战斗同步仍走 `Net` 的 ENet 协议。

安全清单（上线前必读）：
1. 必须 HTTPS（可在服务器前加 Nginx / Caddy 终结 TLS）；局域网裸 IP 仅限测试。
2. 把 `data/meta/meta.json` 的 `authority_server_url` 指向正式域名后，调用 `MetaProgress.set_offline_authority_enabled(false)` 关闭客户端本地摘要回退，并在正式发行版本中删除客户端 `data/meta/meta.json` 里的 `authority_phrase_sha256`（客户端摘要字段不再参与服务端模式验证）。
3. 不要信任客户端直接上报的「得分/物品/金币」数值用于交易；排行榜得分可加签名校验与异常阈值审核。
4. 参考服务器的口令限流在单机内存中，多进程/多实例部署时请换 Redis 共享限流。
