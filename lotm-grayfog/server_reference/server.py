#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
诡秘之主：灰雾之下 v1.2.7 —— 参考权威服务器（零第三方依赖）
运行：python3 server.py --host 127.0.0.1 --port 8787
数据存储：SQLite（标准库 sqlite3），HTTP 服务为标准库 http.server.ThreadingHTTPServer。

可直接作为生产服务器的参考实现或交给另一个 AI 在此基础上扩展（加反向代理 / HTTPS / PostgreSQL / Redis 限流）。
"""
import argparse
import hashlib
import hmac
import json
import os
import re
import secrets
import sqlite3
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs

VERSION = "1.2.7"
SALT_DEFAULT = "GreyLoom.FS.Sovereign.v1:"
USERNAME_RE = re.compile(r"^[A-Za-z0-9_\-一-鿿]{2,32}$")
SLOT_MIN, SLOT_MAX = 0, 20
TOKEN_TTL_SEC = 30 * 86400
AUTHORITY_TOKEN_TTL_SEC = 3600
AUTHORITY_RATE_LIMIT = 15   # 同一 IP+设备 每 60 秒最多尝试次数
AUTHORITY_RATE_WINDOW = 60.0


def sha256_hex(text: str) -> str:
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def norm_phrase(p: str) -> str:
    return (p or "").replace(" ", "").replace("　", "").replace("\t", "").replace("\n", "").strip()


def pbkdf2(pw: str, salt_hex: str) -> str:
    return hashlib.pbkdf2_hmac("sha256", pw.encode("utf-8"), bytes.fromhex(salt_hex), 60000).hex()


class Store:
    def __init__(self, db_path: str, authority_hash: str = "", authority_salt: str = SALT_DEFAULT, notice_file: str = ""):
        os.makedirs(os.path.dirname(os.path.abspath(db_path)), exist_ok=True)
        self.db_path = db_path
        self.lock = threading.RLock()
        self.authority_salt = authority_salt
        self.authority_hash = (authority_hash or "").lower()
        self.notice_file = notice_file or os.path.join(os.path.dirname(os.path.abspath(db_path)), "server_notice.txt")
        self._rate = {}
        self._authority_tokens = {}
        self._init_db()

    def _conn(self):
        c = sqlite3.connect(self.db_path, timeout=10)
        c.row_factory = sqlite3.Row
        return c

    def _init_db(self):
        with self.lock, self._conn() as c:
            c.executescript("""
            CREATE TABLE IF NOT EXISTS users(
                user_id TEXT PRIMARY KEY, username TEXT UNIQUE, pass_hash TEXT, salt TEXT,
                nickname TEXT, is_guest INTEGER DEFAULT 0, created_at REAL, last_seen REAL
            );
            CREATE TABLE IF NOT EXISTS tokens(
                token TEXT PRIMARY KEY, user_id TEXT, created_at REAL, expires_at REAL
            );
            CREATE TABLE IF NOT EXISTS saves(
                user_id TEXT, slot INTEGER, revision INTEGER, sha256 TEXT,
                payload_json TEXT, meta_json TEXT, updated_at REAL,
                PRIMARY KEY(user_id, slot)
            );
            CREATE TABLE IF NOT EXISTS scores(
                user_id TEXT, category TEXT, score REAL, sequence TEXT, extra_json TEXT,
                updated_at REAL, PRIMARY KEY(user_id, category)
            );
            """)

    # ---------------- 用户与令牌 ----------------
    def _user_dict(self, row):
        return {
            "player_id": row["user_id"], "username": row["username"],
            "nickname": row["nickname"], "is_guest": bool(row["is_guest"]),
            "created_at": row["created_at"],
        }

    def _issue_token(self, c, user_id: str) -> str:
        # 必须在调用方已持有的同一个 sqlite 连接 c 内插入，避免两个连接互相等写锁死锁
        tok = "tok_" + secrets.token_urlsafe(32)
        now = time.time()
        c.execute("INSERT INTO tokens(token,user_id,created_at,expires_at) VALUES(?,?,?,?)",
                  (tok, user_id, now, now + TOKEN_TTL_SEC))
        return tok

    def register(self, username: str, password: str, nickname: str):
        if not USERNAME_RE.match(username or ""):
            return 400, {"ok": False, "code": "bad_username", "message": "用户名需为 2~32 位中英文、数字或下划线。"}
        if len(password or "") < 6:
            return 400, {"ok": False, "code": "weak_password", "message": "密码至少需要 6 位。"}
        with self.lock, self._conn() as c:
            if c.execute("SELECT 1 FROM users WHERE username=?", (username,)).fetchone():
                return 409, {"ok": False, "code": "username_taken", "message": "该用户名已被占用。"}
            uid = "p_" + secrets.token_hex(8)
            salt = secrets.token_hex(16)
            now = time.time()
            nick = (nickname or username)[:24]
            c.execute("INSERT INTO users VALUES(?,?,?,?,?,?,?,?)",
                      (uid, username, pbkdf2(password, salt), salt, nick, 0, now, now))
            tok = self._issue_token(c, uid)
            row = c.execute("SELECT * FROM users WHERE user_id=?", (uid,)).fetchone()
        return 200, {"ok": True, "token": tok, "player": self._user_dict(row), "message": "档案已登记。"}

    def login(self, username: str, password: str):
        with self.lock, self._conn() as c:
            row = c.execute("SELECT * FROM users WHERE username=?", (username,)).fetchone()
            if not row or row["pass_hash"] != pbkdf2(password, row["salt"]):
                return 401, {"ok": False, "code": "bad_credentials", "message": "用户名或密码不正确。"}
            c.execute("UPDATE users SET last_seen=? WHERE user_id=?", (time.time(), row["user_id"]))
            tok = self._issue_token(c, row["user_id"])
        return 200, {"ok": True, "token": tok, "player": self._user_dict(row), "message": "欢迎回到灰雾之下。"}

    def guest(self, nickname: str, device_id: str):
        nick = (nickname or "").strip()[:24] or ("旅人" + secrets.token_hex(2))
        username = "guest_" + secrets.token_hex(5)
        uid = "p_" + secrets.token_hex(8)
        now = time.time()
        with self.lock, self._conn() as c:
            c.execute("INSERT INTO users VALUES(?,?,?,?,?,?,?,?)",
                      (uid, username, "", "", nick, 1, now, now))
            row = c.execute("SELECT * FROM users WHERE user_id=?", (uid,)).fetchone()
            tok = self._issue_token(c, uid)
        return 200, {"ok": True, "token": tok, "player": self._user_dict(row), "message": "游客身份已进入灰雾。"}

    def user_by_token(self, headers):
        auth = headers.get("Authorization", "")
        if not auth.startswith("Bearer "):
            return None
        tok = auth[7:].strip()
        now = time.time()
        with self.lock, self._conn() as c:
            t = c.execute("SELECT * FROM tokens WHERE token=?", (tok,)).fetchone()
            if not t or float(t["expires_at"]) < now:
                return None
            row = c.execute("SELECT * FROM users WHERE user_id=?", (t["user_id"],)).fetchone()
        return (row, tok) if row else None

    def logout(self, headers):
        info = self.user_by_token(headers)
        if info:
            with self.lock, self._conn() as c:
                c.execute("DELETE FROM tokens WHERE token=?", (info[1],))
        return {"ok": True, "message": "已登出。"}

    # ---------------- 专属口令 ----------------
    def verify_authority(self, phrase: str, ip: str, device_id: str):
        key = f"{ip}|{device_id[:32]}"
        now = time.time()
        with self.lock:
            arr = [t for t in self._rate.get(key, []) if now - t < AUTHORITY_RATE_WINDOW]
            self._rate[key] = arr
            if len(arr) >= AUTHORITY_RATE_LIMIT:
                return 429, {"ok": False, "code": "rate_limited", "message": "灰雾拒绝了过多试探，请稍后再试。"}
            arr.append(now)
        clean = norm_phrase(phrase)
        digest = sha256_hex(self.authority_salt + clean) if clean else ""
        ok = bool(self.authority_hash) and clean != "" and hmac.compare_digest(digest, self.authority_hash)
        if not ok:
            # 不返回长度/接近程度等任何提示
            return 200, {"ok": False, "message": "灰雾没有回应。"}
        atok = "auth_" + secrets.token_urlsafe(24)
        exp = now + AUTHORITY_TOKEN_TTL_SEC
        self._authority_tokens[atok] = exp
        return 200, {"ok": True, "message": "灰雾认出了你。专属权柄已开启。",
                     "authority_token": atok, "expires_at": exp}

    # ---------------- 云端多槽存档 ----------------
    def save_list(self, user_id: str):
        with self.lock, self._conn() as c:
            rows = c.execute("SELECT slot,revision,sha256,meta_json,updated_at,length(payload_json) AS bytes "
                             "FROM saves WHERE user_id=? ORDER BY slot", (user_id,)).fetchall()
        items = []
        for r in rows:
            try:
                meta = json.loads(r["meta_json"] or "{}")
            except Exception:
                meta = {}
            items.append({"slot": r["slot"], "revision": r["revision"], "sha256": r["sha256"],
                          "meta": meta, "bytes": r["bytes"], "updated_at": r["updated_at"]})
        return {"ok": True, "saves": items, "message": "ok"}

    def save_get(self, user_id: str, slot: int):
        with self.lock, self._conn() as c:
            r = c.execute("SELECT * FROM saves WHERE user_id=? AND slot=?", (user_id, slot)).fetchone()
        if not r:
            return 404, {"ok": False, "code": "save_not_found", "message": "云端该槽位没有档案。"}
        meta = {}
        try:
            meta = json.loads(r["meta_json"] or "{}")
        except Exception:
            pass
        return 200, {"ok": True, "slot": r["slot"], "revision": r["revision"], "sha256": r["sha256"],
                     "size_bytes": len(r["payload_json"].encode("utf-8")), "payload_json": r["payload_json"],
                     "meta": meta, "updated_at": r["updated_at"], "message": "ok"}

    def save_put(self, user_id: str, slot: int, body: dict):
        if not (SLOT_MIN <= slot <= SLOT_MAX):
            return 400, {"ok": False, "code": "bad_slot", "message": "槽位超出范围（0~20）。"}
        text = body.get("payload_json")
        if not isinstance(text, str) and isinstance(body.get("payload"), dict):
            text = json.dumps(body["payload"], ensure_ascii=False)
        if not text:
            return 400, {"ok": False, "code": "empty_payload", "message": "缺少 payload_json。"}
        try:
            parsed = json.loads(text)
        except Exception:
            return 400, {"ok": False, "code": "bad_json", "message": "存档 JSON 无法解析。"}
        if not isinstance(parsed, dict) or not isinstance(parsed.get("state"), dict):
            return 400, {"ok": False, "code": "bad_payload", "message": "存档必须包含 state 字典。"}
        digest = sha256_hex(text)
        given = str(body.get("sha256", "")).lower()
        if given and given != digest:
            return 400, {"ok": False, "code": "sha256_mismatch", "message": "SHA256 校验不一致，已拒绝写入。"}
        meta = body.get("meta") or parsed.get("meta") or {}
        with self.lock, self._conn() as c:
            r = c.execute("SELECT revision FROM saves WHERE user_id=? AND slot=?", (user_id, slot)).fetchone()
            cur_rev = int(r["revision"]) if r else 0
            base_rev = int(body.get("base_revision", body.get("revision", 0)))
            if base_rev != -1 and base_rev != cur_rev:
                return 409, {"ok": False, "code": "revision_conflict", "server_revision": cur_rev,
                             "message": f"云端档案已被更新（当前版本 {cur_rev}，你的基准为 {base_rev}）。请先下载合并或强制覆盖。"}
            new_rev = cur_rev + 1
            now = time.time()
            c.execute("INSERT INTO saves VALUES(?,?,?,?,?,?,?) "
                      "ON CONFLICT(user_id,slot) DO UPDATE SET revision=excluded.revision, sha256=excluded.sha256, "
                      "payload_json=excluded.payload_json, meta_json=excluded.meta_json, updated_at=excluded.updated_at",
                      (user_id, slot, new_rev, digest, text, json.dumps(meta, ensure_ascii=False), now))
        return 200, {"ok": True, "slot": slot, "revision": new_rev, "sha256": digest,
                     "updated_at": now, "message": f"云端档案已写入（版本 {new_rev}）。"}

    # ---------------- 心跳与排行榜 ----------------
    def heartbeat(self, user_row, body: dict):
        if user_row:
            with self.lock, self._conn() as c:
                c.execute("UPDATE users SET last_seen=? WHERE user_id=?", (time.time(), user_row["user_id"]))
        notice = ""
        try:
            if os.path.exists(self.notice_file):
                notice = open(self.notice_file, encoding="utf-8").read().strip()[:500]
        except Exception:
            pass
        return {"ok": True, "server_time": time.time(), "notice": notice, "message": "pong"}

    def submit_score(self, user_row, body: dict):
        cat = re.sub(r"[^A-Za-z0-9_]", "", str(body.get("category", "sequence")))[:32] or "sequence"
        try:
            score = float(body.get("score", 0))
        except Exception:
            return 400, {"ok": False, "code": "bad_score", "message": "分数格式错误。"}
        seq = str(body.get("sequence", ""))[:40]
        extra = body.get("extra") if isinstance(body.get("extra"), dict) else {}
        now = time.time()
        with self.lock, self._conn() as c:
            r = c.execute("SELECT score FROM scores WHERE user_id=? AND category=?", (user_row["user_id"], cat)).fetchone()
            best = max(score, float(r["score"])) if r else score
            c.execute("INSERT INTO scores VALUES(?,?,?,?,?,?) ON CONFLICT(user_id,category) DO UPDATE SET "
                      "score=excluded.score, sequence=excluded.sequence, extra_json=excluded.extra_json, updated_at=excluded.updated_at",
                      (user_row["user_id"], cat, best, seq, json.dumps(extra, ensure_ascii=False), now))
            rank = c.execute("SELECT COUNT(*) FROM scores WHERE category=? AND score>?", (cat, best)).fetchone()[0] + 1
        return 200, {"ok": True, "category": cat, "best_score": best, "rank": rank, "message": "成绩已登记。"}

    def leaderboard(self, category: str, limit: int):
        limit = max(1, min(100, limit))
        with self.lock, self._conn() as c:
            rows = c.execute("SELECT s.user_id, s.score, s.sequence, s.updated_at, u.nickname, u.username "
                             "FROM scores s JOIN users u ON u.user_id=s.user_id "
                             "WHERE s.category=? ORDER BY s.score DESC, s.updated_at ASC LIMIT ?",
                             (category, limit)).fetchall()
        entries = [{"rank": i + 1, "nickname": r["nickname"], "sequence": r["sequence"],
                    "score": r["score"], "updated_at": r["updated_at"]} for i, r in enumerate(rows)]
        return {"ok": True, "category": category, "entries": entries, "message": "ok"}


class Handler(BaseHTTPRequestHandler):
    server_version = "GreyFogAuthority/1.2.7"
    protocol_version = "HTTP/1.1"

    @property
    def store(self) -> Store:
        return self.server.store

    def log_message(self, fmt, *args):
        # 默认静音，避免访问日志中意外记录敏感参数；需要排错时设 GRAYFOG_HTTP_LOG=1
        if os.environ.get("GRAYFOG_HTTP_LOG") == "1":
            super().log_message(fmt, *args)

    def _send(self, code: int, data: dict):
        raw = json.dumps(data, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(raw)))
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Headers", "Content-Type, Authorization, X-Device-Id, X-Client-Version")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, PUT, OPTIONS")
        self.end_headers()
        self.wfile.write(raw)

    def _body(self) -> dict:
        try:
            n = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            n = 0
        if n <= 0:
            return {}
        if n > 16 * 1024 * 1024:
            return {}
        raw = self.rfile.read(n)
        try:
            parsed = json.loads(raw.decode("utf-8"))
            return parsed if isinstance(parsed, dict) else {}
        except Exception:
            return {}

    def do_OPTIONS(self):
        self._send(200, {"ok": True})

    def do_GET(self):
        u = urlparse(self.path)
        path = u.path.rstrip("/")
        qs = parse_qs(u.query)
        if path == "/healthz":
            self._send(200, {"ok": True, "service": "grayfog-authority", "version": VERSION, "time": time.time()})
            return
        if path == "/api/v1/info":
            self._send(200, {
                "ok": True, "version": VERSION, "auth": "Bearer <token>",
                "authority_endpoint": "/authority/verify",
                "save_concurrency": "base_revision (-1=force) + sha256(payload_json)",
                "endpoints": [
                    "POST /api/v1/auth/register", "POST /api/v1/auth/login", "POST /api/v1/auth/guest",
                    "POST /api/v1/auth/logout", "GET /api/v1/auth/me",
                    "POST /authority/verify", "POST /api/v1/authority/verify",
                    "GET /api/v1/saves", "GET /api/v1/saves/{slot}", "POST|PUT /api/v1/saves/{slot}",
                    "POST /api/v1/heartbeat", "GET /api/v1/leaderboard", "POST /api/v1/leaderboard",
                ],
            })
            return
        if path == "/api/v1/auth/me":
            info = self.store.user_by_token(self.headers)
            if not info:
                self._send(401, {"ok": False, "code": "unauthorized", "message": "请先登录。"})
                return
            self._send(200, {"ok": True, "player": self.store._user_dict(info[0]), "message": "ok"})
            return
        if path == "/api/v1/saves":
            info = self.store.user_by_token(self.headers)
            if not info:
                self._send(401, {"ok": False, "code": "unauthorized", "message": "请先登录后再访问云端档案。"})
                return
            self._send(200, self.store.save_list(info[0]["user_id"]))
            return
        if path.startswith("/api/v1/saves/"):
            info = self.store.user_by_token(self.headers)
            if not info:
                self._send(401, {"ok": False, "code": "unauthorized", "message": "请先登录。"})
                return
            try:
                slot = int(path.rsplit("/", 1)[1])
            except ValueError:
                self._send(400, {"ok": False, "message": "槽位编号无效。"})
                return
            code, res = self.store.save_get(info[0]["user_id"], slot)
            self._send(code, res)
            return
        if path == "/api/v1/leaderboard":
            cat = str(qs.get("category", ["sequence"])[0])
            try:
                lim = int(qs.get("limit", [20])[0])
            except ValueError:
                lim = 20
            self._send(200, self.store.leaderboard(cat, lim))
            return
        self._send(404, {"ok": False, "code": "not_found", "message": "接口不存在。"})

    def do_PUT(self):
        self.do_POST()

    def do_POST(self):
        u = urlparse(self.path)
        path = u.path.rstrip("/")
        b = self._body()
        st = self.store
        ip = self.client_address[0] if self.client_address else "0.0.0.0"
        dev = str(b.get("device_id", "")) or self.headers.get("X-Device-Id", "")

        if path in ("/authority/verify", "/api/v1/authority/verify"):
            code, res = st.verify_authority(str(b.get("phrase", "")), ip, dev)
            self._send(code, res)
            return
        if path == "/api/v1/auth/register":
            code, res = st.register(str(b.get("username", "")).strip(), str(b.get("password", "")), str(b.get("nickname", "")))
            self._send(code, res)
            return
        if path == "/api/v1/auth/login":
            code, res = st.login(str(b.get("username", "")).strip(), str(b.get("password", "")))
            self._send(code, res)
            return
        if path == "/api/v1/auth/guest":
            code, res = st.guest(str(b.get("nickname", "")), dev)
            self._send(code, res)
            return
        if path == "/api/v1/auth/logout":
            self._send(200, st.logout(self.headers))
            return

        if path == "/api/v1/heartbeat":
            info = st.user_by_token(self.headers)
            # 心跳允许匿名设备（未登录也能上报在线心跳，但不写账户 last_seen）
            if self.headers.get("Authorization", "") and not info:
                self._send(401, {"ok": False, "code": "unauthorized", "message": "令牌无效或已过期。"})
                return
            self._send(200, st.heartbeat(info[0] if info else None, b))
            return
        if path == "/api/v1/leaderboard":
            info = st.user_by_token(self.headers)
            if not info:
                self._send(401, {"ok": False, "code": "unauthorized", "message": "请先登录后再提交排行成绩。"})
                return
            code, res = st.submit_score(info[0], b)
            self._send(code, res)
            return
        if path.startswith("/api/v1/saves/"):
            info = st.user_by_token(self.headers)
            if not info:
                self._send(401, {"ok": False, "code": "unauthorized", "message": "请先登录。"})
                return
            try:
                slot = int(path.rsplit("/", 1)[1])
            except ValueError:
                self._send(400, {"ok": False, "message": "槽位编号无效。"})
                return
            code, res = st.save_put(info[0]["user_id"], slot, b)
            self._send(code, res)
            return
        self._send(404, {"ok": False, "code": "not_found", "message": "接口不存在。"})


def load_default_authority():
    here = os.path.dirname(os.path.abspath(__file__))
    meta_path = os.path.join(os.path.dirname(here), "data", "meta", "meta.json")
    salt, digest = SALT_DEFAULT, ""
    if os.path.exists(meta_path):
        try:
            d = json.load(open(meta_path, encoding="utf-8"))
            salt = str(d.get("authority_salt", salt))
            digest = str(d.get("authority_phrase_sha256", ""))
        except Exception:
            pass
    env_hash = os.environ.get("GRAYFOG_AUTHORITY_SHA256", "").strip().lower()
    if env_hash:
        digest = env_hash
    return salt, digest


def main():
    salt, default_hash = load_default_authority()
    here = os.path.dirname(os.path.abspath(__file__))
    ap = argparse.ArgumentParser(description="灰雾之下 参考权威服务器 (v%s)" % VERSION)
    ap.add_argument("--host", default=os.environ.get("GRAYFOG_HOST", "127.0.0.1"))
    ap.add_argument("--port", type=int, default=int(os.environ.get("GRAYFOG_PORT", "8787")))
    ap.add_argument("--db", default=os.environ.get("GRAYFOG_DB", os.path.join(here, "data", "grayfog.db")))
    ap.add_argument("--authority-hash", default=default_hash, help="加盐口令的 SHA256（默认读取 data/meta/meta.json 或环境变量 GRAYFOG_AUTHORITY_SHA256）")
    args = ap.parse_args()
    store = Store(args.db, args.authority_hash, salt)
    srv = ThreadingHTTPServer((args.host, args.port), Handler)
    srv.store = store
    print(f"[GrayFogAuthority] listening on http://{args.host}:{args.port}  db={args.db}  authority_configured={bool(args.authority_hash)}", flush=True)
    try:
        srv.serve_forever(poll_interval=0.2)
    except KeyboardInterrupt:
        pass
    finally:
        srv.server_close()


if __name__ == "__main__":
    main()
