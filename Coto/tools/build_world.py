#!/usr/bin/env python3
"""Builds Coto's world models from Quaternius' CC0 MegaKits (Stylized Nature, Medieval Village).

    python3 Coto/tools/build_world.py <nature_dir> <village_dir> <out_dir>

- Nature: trees, grass, flowers, bushes, ferns, mushrooms, rocks and pebbles → `Plant_*.rig` / `Flora_*.rig`.
- Village: houses assembled from the modular walls, windows, doors and roofs → `House_*.rig`.
- Their textures, resized to 1024 px, prefixed `N_` / `V_` so they never collide.
Houses are in metres with the door facing +z; the app scales them to the map.
"""
import os, sys
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
import rigconvert as rc

def texture_copier(src_dirs, out, prefix):
    done = {}
    def rename(name):
        if name in done: return done[name]
        path = next((os.path.join(d, name) for d in src_dirs if os.path.exists(os.path.join(d, name))), None)
        if path is None:
            print("missing texture", name); done[name] = None; return None
        im = Image.open(path)
        alpha = im.mode in ("RGBA", "LA") and min(im.getchannel("A").getextrema()) < 250
        im = im.convert("RGBA" if alpha else "RGB")
        if max(im.size) > 1024: im.thumbnail((1024, 1024), Image.LANCZOS)
        base = prefix + os.path.splitext(name)[0]
        if alpha:
            dst = base + ".png"; im.save(os.path.join(out, dst), optimize=True)
        else:
            dst = base + ".jpg"; im.save(os.path.join(out, dst), quality=90)
        done[name] = dst
        return dst
    return rename

NATURE = {
    # Trees (keep the names the game already uses).
    "CommonTree_1": "Plant_CommonTree_1", "CommonTree_2": "Plant_CommonTree_2", "CommonTree_3": "Plant_CommonTree_3",
    "CommonTree_4": "Plant_CommonTree_4", "CommonTree_5": "Plant_CommonTree_5",
    "Pine_1": "Plant_Pine_1", "Pine_2": "Plant_Pine_2", "Pine_3": "Plant_Pine_3", "Pine_4": "Plant_Pine_4", "Pine_5": "Plant_Pine_5",
    "DeadTree_1": "Plant_DeadTree_1", "DeadTree_2": "Plant_DeadTree_2", "DeadTree_3": "Plant_DeadTree_3",
    "TwistedTree_1": "Plant_TwistedTree_1", "TwistedTree_3": "Plant_TwistedTree_3",
    # Ground cover.
    "Grass_Common_Short": "Flora_GrassShort", "Grass_Common_Tall": "Flora_GrassTall", "Grass_Wispy_Short": "Flora_WispyShort",
    "Grass_Wispy_Tall": "Flora_WispyTall", "Flower_3_Group": "Flora_Flowers3", "Flower_4_Group": "Flora_Flowers4",
    "Flower_3_Single": "Flora_Flower3", "Flower_4_Single": "Flora_Flower4", "Clover_1": "Flora_Clover1", "Clover_2": "Flora_Clover2",
    "Fern_1": "Flora_Fern", "Bush_Common": "Flora_Bush", "Bush_Common_Flowers": "Flora_BushFlowers",
    "Mushroom_Common": "Flora_Mushroom", "Mushroom_Laetiporus": "Flora_Laetiporus", "Plant_1": "Flora_Plant1", "Plant_7": "Flora_Plant7",
    "Rock_Medium_1": "Flora_Rock1", "Rock_Medium_2": "Flora_Rock2", "Rock_Medium_3": "Flora_Rock3",
    "Pebble_Round_1": "Flora_Pebble1", "Pebble_Round_3": "Flora_Pebble3", "Pebble_Square_2": "Flora_Pebble2",
    "RockPath_Round_Wide": "Flora_PathStones",
}

def build_nature(src, out):
    rename = texture_copier([os.path.join(src, "Textures"), os.path.join(src, "OBJ")], out, "N_")
    for name, dst in NATURE.items():
        rc.static(os.path.join(src, "OBJ", name + ".obj"), os.path.join(out, dst + ".rig"), rename)

# MARK: Houses

def house(V, style="plaster", w=2, d=2, floors=1, door="round", chimney=True, shutters=True, extras=()):
    """A house of w×d wall modules (2 m each), `floors` storeys, a tiled gable roof (ridge along z) and the door at +z."""
    P = lambda n: os.path.join(V, "OBJ", n + ".obj")
    spec = []
    W, D = w * 2.0, d * 2.0
    H = 3.12
    for gx in range(w):
        for gz in range(d):
            spec.append((P("Floor_Brick"), -W / 2 + 1 + gx * 2, 0, -D / 2 + 1 + gz * 2, 0))
    for f in range(floors):
        y = f * H
        ground = f == 0
        wall = ("Wall_UnevenBrick" if (style == "brick" or (style == "mixed" and ground)) else "Wall_Plaster")
        plain = wall + "_Straight" if not (style == "mixed" and not ground) else "Wall_Plaster_WoodGrid"
        window = wall + ("_Window_Wide_Round" if ground else "_Window_Thin_Round")
        win_piece = "Window_Wide_Round1" if ground else "Window_Thin_Round1"
        shut = "WindowShutters_Wide_Round_Open" if ground else "WindowShutters_Thin_Round_Open"
        # Sides: (centre of the side, yaw, number of modules, along-axis vector)
        sides = [((0, D / 2), 0, w, (1, 0)), ((0, -D / 2), 180, w, (-1, 0)), ((W / 2, 0), 90, d, (0, -1)), ((-W / 2, 0), -90, d, (0, 1))]
        for (cx, cz), yaw, n, (ax, az) in sides:
            for k in range(n):
                off = -n + 1 + k * 2
                x, z = cx + ax * off, cz + az * off
                front = yaw == 0
                if ground and front and k == (n - 1) // 2:
                    spec.append((P(wall + ("_Door_Round" if door == "round" else "_Door_Flat")), x, y, z, yaw))
                    spec.append((P("Door_1_Round" if door == "round" else "Door_1_Flat"), x - 0.53 * (1 if yaw == 0 else -1), y, z, yaw))
                elif (k + f) % 2 == 0 or n == 1:
                    spec.append((P(window), x, y, z, yaw))
                    spec.append((P(win_piece), x, y, z, yaw))
                    if shutters: spec.append((P(shut), x, y, z, yaw))
                else:
                    spec.append((P(plain), x, y, z, yaw))
        for sx in (-1, 1):
            for sz in (-1, 1):
                spec.append((P("Corner_Exterior_Wood"), sx * W / 2, y, sz * D / 2, 0))
    top = floors * H
    roof = {(2, 2): "Roof_RoundTiles_4x4", (2, 3): "Roof_RoundTiles_4x6", (3, 3): "Roof_RoundTiles_6x6", (3, 4): "Roof_RoundTiles_6x8",
            (4, 4): "Roof_RoundTiles_8x8", (2, 4): "Roof_RoundTiles_4x8"}[(w, d)]
    spec.append((P(roof), 0, top, 0, 0))
    gable = {2: "Roof_Front_Brick4", 3: "Roof_Front_Brick6", 4: "Roof_Front_Brick8"}[w]
    spec.append((P(gable), 0, top, D / 2, 0))
    spec.append((P(gable), 0, top, -D / 2, 180))
    if chimney: spec.append((P("Prop_Chimney"), W / 2 - 0.9, top - 0.2, -D / 4, 0))
    spec.extend(extras)
    return spec

def build_village(src, out):
    rename = texture_copier([os.path.join(src, "Textures", "Normals Godot-Unity"), os.path.join(src, "Textures")], out, "V_")
    P = lambda n: os.path.join(src, "OBJ", n + ".obj")
    houses = {
        "House_Cottage": house(src, "plaster", 2, 2, 1),
        "House_Brick": house(src, "brick", 2, 3, 1, door="flat"),
        "House_Tall": house(src, "mixed", 2, 2, 2),
        "House_Long": house(src, "mixed", 3, 4, 2, extras=[(P("Prop_Crate"), 3.6, 0, 2.6, 20), (P("Prop_Crate"), 3.5, 0, 1.6, -10)]),
        "House_Shop": house(src, "brick", 2, 2, 1, chimney=False),
        "House_Office": house(src, "plaster", 2, 2, 1, door="flat", chimney=True),
    }
    for name, spec in houses.items():
        rc.composite(spec, os.path.join(out, name + ".rig"), rename)
    rc.composite([(P("Prop_Wagon"), 0, 0, 0, 0)], os.path.join(out, "Prop_Wagon.rig"), rename)
    rc.composite([(P("Prop_Crate"), 0, 0, 0, 0)], os.path.join(out, "Prop_Crate.rig"), rename)

# MARK: People (Universal Base Characters + Modular Outfits + Universal Animation Library)

def character_textures(out):
    done = {}
    def rename(path):
        if path in done: return done[path]
        name = os.path.basename(path)
        if not os.path.exists(path):
            # The glTF folders do not always carry every texture: look in the packs' texture folders.
            for root in CHAR_TEXTURE_DIRS:
                for cand_name in (name, name.replace("_png.png", ".png")):
                    cand = os.path.join(root, cand_name)
                    if os.path.exists(cand): path = cand; break
                if os.path.exists(path): break
            name = os.path.basename(path)
        im = Image.open(path).convert("RGB")
        big = ("Ranger" in name or "Peasant" in name) and "Normal" not in name
        im.thumbnail((2048, 2048) if big else (1024, 1024), Image.LANCZOS)
        dst = "C_" + os.path.splitext(name)[0] + ".jpg"
        im.save(os.path.join(out, dst), quality=90)
        done[path] = dst
        return dst
    return rename

CHAR_TEXTURE_DIRS = []

# Game clip name = library clip name.
CLIPS = ["Idle=Idle_Loop", "Walk=Walk_Loop", "Run=Jog_Fwd_Loop", "Run_Shoot=Jog_Fwd_Loop", "Idle_Gun_Pointing=Pistol_Aim_Neutral",
         "Idle_Gun_Shoot=Pistol_Shoot", "Interact=Interact", "Wave=Dance_Loop", "HitRecieve=Hit_Chest", "Death=Death01",
         "PickUp=PickUp_Table", "Talk=Idle_Talking_Loop", "Sprint=Sprint_Loop", "Kneel=Fixing_Kneeling"]

def build_people(ubc, outfits, ual, out):
    base = os.path.join(ubc, "Base Characters", "Godot - UE")
    hair = os.path.join(ubc, "Hairstyles", "Rigged to Head Bone", "glTF (Godot -Unreal)")
    wear = os.path.join(outfits, "Exports", "glTF (Godot-Unreal)", "Outfits")
    CHAR_TEXTURE_DIRS[:] = [os.path.join(ubc, "Base Characters", "Textures", "Normals Unity - Godot"), os.path.join(ubc, "Base Characters", "Textures"),
                            os.path.join(ubc, "Hairstyles", "Textures", "Normals Unity - Godot"), os.path.join(ubc, "Hairstyles", "Textures"),
                            os.path.join(outfits, "Textures", "Ranger"), os.path.join(outfits, "Textures", "Peasant"), os.path.join(outfits, "Textures", "Base"), wear]
    anim = os.path.join(ual, "Unreal-Godot", "UAL1_Standard.glb")
    rename = character_textures(out)
    rc.anims_renamed(anim, os.path.join(out, "People.anim"), CLIPS)
    attach = ["gun:hand_r:Pistol_Aim_Neutral", "back:spine_03:Idle_Loop", "head:Head:Idle_Loop"]
    M = lambda o: os.path.join(wear, o + ".gltf")
    H = lambda h: os.path.join(hair, h + ".gltf")
    male_head = os.path.join(base, "Superhero_Male_FullBody.gltf") + "::head"
    female_head = os.path.join(base, "Superhero_Female_FullBody.gltf") + "::head"
    ranger3 = "::tex=T_Ranger_BaseColor|" + os.path.join(outfits, "Textures", "Ranger", "T_Ranger_3_BaseColor.png")
    peasant2 = "::tex=T_Peasant_BaseColor|" + os.path.join(outfits, "Textures", "Peasant", "T_Peasant_2_BaseColor.png")
    people = {
        "Person_Hunter_M": [M("Male_Ranger") + "::skip=Hood", male_head, H("Hair_SimpleParted"), H("Eyebrows_Regular")],
        "Person_Hunter_M_Beard": [M("Male_Ranger") + "::skip=Hood", male_head, H("Hair_Buzzed"), H("Hair_Beard"), H("Eyebrows_Regular")],
        "Person_Hunter_F": [M("Female_Ranger") + "::skip=Hood", female_head, H("Hair_Long"), H("Eyebrows_Female")],
        "Person_Helper_M": [M("Male_Ranger") + ranger3, male_head, H("Hair_Buzzed"), H("Eyebrows_Regular")],
        "Person_Helper_F": [M("Female_Ranger") + ranger3, female_head, H("Hair_Buns"), H("Eyebrows_Female")],
        "Person_Peasant_M1": [M("Male_Peasant"), male_head, H("Hair_SimpleParted"), H("Eyebrows_Regular")],
        "Person_Peasant_M2": [M("Male_Peasant") + peasant2, male_head, H("Hair_Buzzed"), H("Hair_Beard"), H("Eyebrows_Regular")],
        "Person_Peasant_F1": [M("Female_Peasant"), female_head, H("Hair_Buns"), H("Eyebrows_Female")],
        "Person_Peasant_F2": [M("Female_Peasant") + peasant2, female_head, H("Hair_Long"), H("Eyebrows_Female")],
        "Person_Hood_M": [M("Male_Ranger"), male_head, H("Eyebrows_Regular")],
    }
    for name, parts in people.items():
        rc.character(os.path.join(out, name + ".rig"), parts, anim, attach, rename)

# MARK: Fantasy props (Fantasy Props MegaKit)

PROPS = ["Barrel", "Barrel_Apples", "Crate_Wooden", "FarmCrate_Apple", "FarmCrate_Carrot", "FarmCrate_Empty", "Bench", "Stall_Cart_Empty",
         "Stall_Empty", "Lantern_Wall", "Torch_Metal", "Bucket_Wooden_1", "Table_Large", "Stool", "Workbench", "Banner_1", "Banner_1_Cloth",
         "Banner_2", "Banner_2_Cloth", "Cauldron", "WeaponStand", "Anvil", "Coin_Pile", "Coin_Pile_2", "Chest_Wood", "Bag", "Mug", "Pot_1"]

def build_props(src, out):
    rename = texture_copier([os.path.join(src, "Textures"), os.path.join(src, "Exports", "OBJ")], out, "F_")
    for name in PROPS:
        rc.static(os.path.join(src, "Exports", "OBJ", name + ".obj"), os.path.join(out, "Fantasy_" + name + ".rig"), rename)

if __name__ == "__main__":
    if sys.argv[1] == "props":
        os.makedirs(sys.argv[3], exist_ok=True); build_props(sys.argv[2], sys.argv[3]); sys.exit(0)
    nature, village, out = sys.argv[1:4]
    os.makedirs(out, exist_ok=True)
    if len(sys.argv) > 6:
        build_people(sys.argv[4], sys.argv[5], sys.argv[6], out)
    if nature != "-": build_nature(nature, out)
    if village != "-": build_village(village, out)
