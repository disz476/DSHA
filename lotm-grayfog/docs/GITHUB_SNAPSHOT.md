# GitHub 快照说明（2027-01-01）

本仓库是《诡秘之主：灰雾之下》v1.2.7/137 工程的防丢失快照，含 ATLAS 两轮改动（WebSocket 联机、Blender 道具/特效/新玩法）。

## 入库内容
- 全部 GDScript 源码、场景、数据 JSON、文档、测试、工具脚本、参考服务器源码、素材 .import 元数据
- docs/PAUSE-ARCHIVE-20261231.md：暂停的旧项目存档

## 未入库（有意排除）
- 图片/音频等二进制素材（连接器快照限 UTF-8、16MiB）：完整工程在本机 ~/workspace/lotm-rpg-127/ 与原始 zip 中
- export/release.keystore 与 export_presets.cfg（含签名密码）：签名文件只存本机，勿入任何仓库
- APK、.godot 缓存、构建产物、备份目录、小说全文

恢复完整工程：以本仓库源码 + 本机原始素材包合并；导出 APK 前需在本机恢复 export_presets 与 keystore。
