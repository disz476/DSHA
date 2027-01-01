#!/usr/bin/env python3
"""为既有数据补充：材料鉴定标记、替代分组、唯一性与源质、唯一性登记表。
可重复执行（幂等）。"""
import json, glob, os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(ROOT, "data")

SEFIRAH = {
    "诡秘之主": "源堡",
    "上帝": "混沌海",
    "永恒之暗": "永暗之河",
    "毁灭天灾": "灾祸之城",
    "堕落母神": "母巢",
    "混沌之子": "失序之国",
    "欲望母树": "暗影世界",
    "知识荒野": "知识荒野",
    "命运之轮": "光之钥",
}

UNIQUE_DESC = {
    "愚者": "灰雾之上的那张高背椅始终空着，只有坐上去的人才知道它有多冷。",
    "门": "一扇没有门框的门。推开它的人会忘记自己从哪里来。",
    "错误": "一枚两面都是正面的硬币。它从不落地，只在被看见时翻转。",
    "太阳": "一团不会熄灭的火。靠近它会感到温暖，久留会被晒成影子。",
    "暴君": "一顶浸透海水的铁冠。戴上它的人听得见每一场风暴的呼吸。",
    "白塔": "一座只有一层、却永远走不到尽头的图书馆。",
    "倒吊人": "一根垂下的绳索，绳结的形状每天都在变。",
    "观众": "一面能照出「别人眼中的你」的镜子。看久了，镜中人会先眨眼。",
    "黑暗": "一小块不会反光的黑。把它放进灯下，灯就少了一块影子。",
    "死神": "一只空了的沙漏。沙子不在了，时间还在走。",
    "黄昏巨人": "一块刻着巨人脚印的石板，脚印比石板还深。",
    "红祭司": "一支燃尽的火把，火焰却还在灰烬里跳。",
    "魔女": "一面只映出灾祸的镜子。镜子里的世界总是比现实早一天毁灭。",
    "母亲": "一枚温热的种子。它记得所有被它养大又吃掉的东西。",
    "月亮": "一片永远背对太阳的月相。它的背面住着别的东西。",
    "黑皇帝": "一纸从未生效、也从未被废除的敕令。",
    "审判者": "一柄没有重量的天平，倾斜的方向取决于谁在看它。",
    "深渊": "一口向下生长的井。井口在缩小，井底在变大。",
    "被缚者": "一段永远解不开的锁链。它捆住的东西，正是它自己。",
    "隐者": "一本合着的书。书页上的字只在你不看的时候移动。",
    "完美者": "一件没有任何接缝的作品。它唯一的缺陷是「太完整」。",
    "命运之轮": "一枚永远在转的轮盘，指针停在哪个格子上，哪个格子就成为过去。",
}


def load(p):
    with open(p, encoding="utf-8") as f:
        return json.load(f)


def save(p, obj):
    with open(p, "w", encoding="utf-8") as f:
        json.dump(obj, f, ensure_ascii=False, indent=1)


def main():
    # ---------------- 物品：grade / identifiable / 替代组 ----------------
    ip = os.path.join(DATA, "items", "items.json")
    items = load(ip)
    by_id = {it["id"]: it for it in items}
    for it in items:
        cat = it.get("category", "")
        if cat in ("material", "mystic_material"):
            it.setdefault("grade", int(it.get("rarity", 1)))
            it["identifiable"] = cat == "mystic_material"
            it.setdefault("sub_group", "potion_material")
    # ---------------- 唯一性物品 ----------------
    pathways = []
    for f in sorted(glob.glob(os.path.join(DATA, "pathways", "*.json"))):
        pathways.append(load(f))
    registry = []
    for p in pathways:
        short = p["short"]
        uid = "item_unique_%s" % short
        if uid not in by_id:
            it = {
                "id": uid,
                "name": "%s的唯一性" % p["name"],
                "category": "uniqueness",
                "category_label": "唯一性",
                "desc": UNIQUE_DESC.get(p["name"].replace("途径", ""), "该途径唯一性的具象化。"),
                "rarity": 5,
                "price": 0,
                "max_stack": 1,
                "tags": ["uniqueness", "pathway_" + short],
                "pathway": p["id"],
                "sefirah": SEFIRAH.get(p.get("group_name", ""), ""),
                "uniqueness": True,
            }
            items.append(it)
            by_id[uid] = it
        p["sefirah"] = SEFIRAH.get(p.get("group_name", ""), "")
        p["uniqueness"] = {
            "id": uid,
            "name": "%s的唯一性" % p["name"],
            "desc": UNIQUE_DESC.get(p["name"].replace("途径", ""), ""),
            "note": "原著未逐条给出唯一性的外形与能力细节，此处为游戏化呈现。",
        }
        registry.append({
            "pathway": p["id"],
            "pathway_name": p["name"],
            "sefirah": p["sefirah"],
            "item_id": uid,
            "item_name": p["uniqueness"]["name"],
            "desc": p["uniqueness"]["desc"],
            "holder": "序列 2 以上的本途径非凡者或隐秘组织",
            "status": "封存",
            "confidence": "游戏化补充",
        })
        save(os.path.join(DATA, "pathways", os.path.basename(p["id"]) + ".json"), p)

    # 写回途径文件（按 short 命名）
    for p in pathways:
        path = os.path.join(DATA, "pathways", p["short"] + ".json")
        save(path, p)
    save(ip, items)
    save(os.path.join(DATA, "world", "uniqueness.json"), registry)
    print("items=%d pathways=%d uniqueness=%d" % (len(items), len(pathways), len(registry)))


if __name__ == "__main__":
    main()
