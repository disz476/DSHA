# 参考权威服务器（server_reference）

- 运行时要求：Python 3.10+（无任何 pip 依赖，全部使用标准库）。
- 启动：
  ```bash
  python3 server.py --host 0.0.0.0 --port 8787
  ```
- 常用参数 / 环境变量：
  - `--port` / `GRAYFOG_PORT`：监听端口（默认 8787）
  - `--host` / `GRAYFOG_HOST`：监听地址（默认 `127.0.0.1`，真机联调请用 `0.0.0.0`）
  - `--db` / `GRAYFOG_DB`：SQLite 数据库文件路径（默认 `./data/grayfog.db`）
  - `GRAYFOG_AUTHORITY_SHA256` 或 `--authority-hash`：覆盖默认的口令加盐 SHA256（默认自动读取项目 `data/meta/meta.json`）
  - `GRAYFOG_HTTP_LOG=1`：打开 HTTP 访问日志（默认关闭以免日志堆积）
- 服务器公告：在数据库文件同目录创建 `server_notice.txt`，写入文字保存，玩家下次心跳（≤60 秒）即收到。
- 表结构：`users` / `tokens` / `saves`（带 revision 与 sha256） / `scores`，可直接用 SQLite 工具查看。
- 生产部署建议：前置 Caddy / Nginx 提供 HTTPS 并转发到本进程；如做多进程负载均衡，请把 `_rate` 内存限流与 `_authority_tokens` 迁到 Redis。
