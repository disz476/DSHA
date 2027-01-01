#!/usr/bin/env python3
"""把生成的 4x4 素材表切成单张透明 PNG，并把角色立绘压缩到游戏尺寸。

用法： python3 tools/slice_art.py
输出：
  assets/art/icons/items/*.png
  assets/art/icons/abilities/*.png
  assets/art/buildings/*.png
  assets/art/actors/*.png（统一高度 320，保留透明边距）
"""
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "assets" / "art"

SHEETS = {
    "icons/items/sheet_weapons.png": ("icons/items", [
        "weapon_revolver", "weapon_rifle", "weapon_shotgun", "weapon_sword",
        "weapon_dagger", "weapon_cane", "weapon_spear", "weapon_axe",
        "weapon_crossbow", "weapon_knuckles", "ammo_generic", "weapon_grenade",
        "weapon_whip", "weapon_hammer", "weapon_scythe", "weapon_bayonet"]),
    "icons/items/sheet_equipment.png": ("icons/items", [
        "armor_coat", "armor_hat", "armor_boots", "armor_gloves",
        "acc_ring", "acc_amulet", "acc_mask", "acc_belt",
        "armor_cloak", "armor_chest", "acc_spectacles", "acc_brooch",
        "acc_satchel", "acc_watch", "acc_lantern", "acc_umbrella"]),
    "icons/items/sheet_materials.png": ("icons/items", [
        "potion_red", "potion_blue", "potion_green", "potion_purple",
        "potion_gold", "mat_herb", "mat_crystal", "mat_powder",
        "mat_candle", "mat_shard", "mat_fish", "mat_cloth",
        "mat_flour", "mat_meat", "mat_coins", "mat_book"]),
    "icons/items/sheet_artifacts.png": ("icons/items", [
        "artifact_book", "artifact_lamp", "artifact_quill", "artifact_tarot",
        "artifact_mirror", "artifact_mask", "artifact_armor", "artifact_flute",
        "artifact_staff", "artifact_dagger", "artifact_cross", "artifact_crown",
        "artifact_dice", "artifact_box", "artifact_banner", "artifact_key"]),
    "icons/abilities/sheet_abilities_a.png": ("icons/abilities", [
        "ab_fire", "ab_lightning", "ab_ice", "ab_wind",
        "ab_shadow", "ab_holy", "ab_poison", "ab_bone",
        "ab_blood", "ab_mind", "ab_dream", "ab_curse",
        "ab_shield", "ab_heal", "ab_puppet", "ab_rift"]),
    "icons/abilities/sheet_abilities_b.png": ("icons/abilities", [
        "ab_eye", "ab_tarot", "ab_book", "ab_candle",
        "ab_mirror", "ab_wheel", "ab_clock", "ab_portal",
        "ab_seal", "ab_quill", "ab_mask", "ab_key",
        "ab_dice", "ab_bell", "ab_chains", "ab_star"]),
    "buildings_sheet.png": ("buildings", [
        "church", "tenement", "shop", "factory",
        "warehouse", "manor", "tavern", "police",
        "apothecary", "bookshop", "clocktower", "cemetery",
        "carriage", "lighthouse", "theatre", "ruin"]),
}


def trim_square(img: Image.Image, pad: int = 6) -> Image.Image:
    bbox = img.getbbox()
    if not bbox:
        return img
    img = img.crop(bbox)
    side = max(img.size) + pad * 2
    canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    canvas.paste(img, ((side - img.width) // 2, (side - img.height) // 2), img)
    return canvas


def main() -> None:
    for rel, (out_dir, names) in SHEETS.items():
        path = ART / rel
        if not path.exists():
            print("missing", path)
            continue
        im = Image.open(path).convert("RGBA")
        # 画布可能不是正方形（部分模型输出），按短边切 4x4
        side = min(im.width, im.height)
        im = im.crop((0, 0, side, side))
        cell = side // 4
        out = ART / out_dir
        out.mkdir(parents=True, exist_ok=True)
        for i, name in enumerate(names):
            r, c = divmod(i, 4)
            tile = im.crop((c * cell, r * cell, (c + 1) * cell, (r + 1) * cell))
            tile = trim_square(tile)
            tile.thumbnail((160, 160), Image.LANCZOS)
            tile.save(out / f"{name}.png")
        print("sliced", rel, len(names))

    # 子弹表 2x2
    ammo_path = ART / "icons/items/sheet_ammo.png"
    if ammo_path.exists():
        im = Image.open(ammo_path).convert("RGBA")
        side = min(im.width, im.height)
        cell = side // 2
        for i, name in enumerate(["ammo_normal", "ammo_silver", "ammo_holy", "ammo_hunter"]):
            r, c = divmod(i, 2)
            tile = trim_square(im.crop((c * cell, r * cell, (c + 1) * cell, (r + 1) * cell)))
            tile.thumbnail((160, 160), Image.LANCZOS)
            tile.save(ART / "icons/items" / f"{name}.png")
        print("sliced ammo")

    # 角色立绘统一高度
    for f in (ART / "actors").glob("*.png"):
        im = Image.open(f).convert("RGBA")
        bbox = im.getbbox()
        if bbox:
            im = im.crop(bbox)
        ratio = 360.0 / max(im.height, 1)
        im = im.resize((max(1, int(im.width * ratio)), 360), Image.LANCZOS)
        im.save(f)
    print("actors resized")


if __name__ == "__main__":
    main()
