# 手机版说明（Android / 一加 13）

## 一、最快试玩：Godot Android 编辑器
1. 在手机安装 **Godot 4.6 Android 版**（官网 godotengine.org 的 Android 编辑器 APK）。
2. 把 `LordOfMysteriesRPG` 整个文件夹（或 zip 解压后）放进手机存储。
3. 打开 Godot → 导入 → 选择 `project.godot` → 按 ▶ 运行。
4. 游戏自动识别触屏：左侧摇杆移动，右下「攻击 / 交互 / 换弹」，右侧竖排为背包、角色、
   途径、封印物、教会、任务、地图、联机、设置。

> 一加 13（骁龙 8 至尊）性能足够；若发热，可在 Godot 设置里把渲染限制为 60 FPS。

## 二、导出 APK（需要一台装有 Android SDK 的电脑）
1. 安装 **JDK 17**、**Android SDK Build-Tools 34+ / Platform 34**，设置 `ANDROID_HOME`。
2. Godot 编辑器 → 编辑器 → 管理导出模板 → 下载 4.6 模板。
3. 项目 → 导出 → Android：使用仓库内 `export_presets.cfg`，填入调试密钥库（或让 Godot 自动生成）。
4. 导出 `LordOfMysteriesRPG.apk`，传到手机安装（允许「安装未知来源应用」）。

命令行：
```bash
godot --headless --path . --export-debug "Android" build/LordOfMysteriesRPG.apk
```

本仓库已设置：
- `display/window/handheld/orientation = 0`（横屏）
- `stretch/mode = canvas_items`、`scale_mode = fractional`（适配 1.5K/2K 屏）
- `rendering/textures/vram_compression/import_etc2_astc = true`（移动端显存压缩）

## 三、局域网联机（含异地）
1. 同一 Wi-Fi：主机点「联机 → 开主机」，另一位输入主机局域网 IP + 端口 7777 → 加入。
2. 异地：两台手机都装 **蒲公英**（或 ZeroTier / Tailscale），登录同一网络，用分配的虚拟 IP
   代替局域网 IP 即可；端口保持 7777。
3. 联机是「共享世界、各自结算」：地图、时间、世界事件一致；敌人、掉落各自生成，
   不会互相抢怪，适合 2–4 人跑团式探索。

## 四、已知限制
- 本仓库不包含已签名的 APK；当前构建环境没有 Android SDK/导出模板，无法在此直接产出安装包。
- 触屏 UI 以 16:9 横屏为基准，超宽屏（20:9）会在左右留出更多场景，不会拉伸。
