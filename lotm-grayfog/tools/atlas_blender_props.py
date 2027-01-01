import bpy, math, os, sys
OUT = os.path.expanduser("~/workspace/lotm-rpg-127/assets/art/props")
os.makedirs(OUT, exist_ok=True)

def clear():
    bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete()
    for b in (bpy.data.meshes, bpy.data.materials, bpy.data.cameras, bpy.data.lights):
        pass

def mat(name, rgb, rough=0.65, metal=0.0, emit=None, estr=0.0):
    m = bpy.data.materials.new(name); m.use_nodes = True
    bs = m.node_tree.nodes["Principled BSDF"]
    bs.inputs["Base Color"].default_value = (*rgb, 1)
    bs.inputs["Roughness"].default_value = rough
    bs.inputs["Metallic"].default_value = metal
    if emit:
        try:
            bs.inputs["Emission Color"].default_value = (*emit, 1)
            bs.inputs["Emission Strength"].default_value = estr
        except Exception:
            bs.inputs["Emission"].default_value = (*emit, 1)
    return m

IRON=mat("iron",(0.08,0.08,0.11),0.45,0.75); BRASS=mat("brass",(0.55,0.36,0.12),0.35,0.85)
WOOD=mat("wood",(0.28,0.16,0.08),0.8); WOOD2=mat("wood2",(0.42,0.25,0.12),0.8)
STONE=mat("stone",(0.32,0.33,0.38),0.9); STONE2=mat("stone2",(0.45,0.46,0.5),0.9)
GLASS=mat("glass",(1.0,0.62,0.2),0.2,0,(1.0,0.5,0.12),2.2)
PURPLE=mat("purple",(0.42,0.2,0.75),0.25,0,(0.45,0.15,0.9),1.4)
CRIMSON=mat("crimson",(0.55,0.05,0.1),0.4,0,(0.7,0.05,0.12),0.8)
TEAL=mat("teal",(0.1,0.55,0.55),0.25,0,(0.05,0.7,0.65),1.1)
WAX=mat("wax",(0.92,0.85,0.7),0.6); FLAME=mat("flame",(1,0.6,0.15),0.2,0,(1,0.45,0.05),4)
PAPER=mat("paper",(0.85,0.78,0.62),0.9); RED=mat("red",(0.5,0.08,0.12),0.7)
GREEN=mat("green",(0.12,0.35,0.18),0.8); BLUE=mat("blue",(0.1,0.18,0.45),0.7)
GOLD=mat("gold",(0.8,0.58,0.15),0.3,0.9); BONE=mat("bone",(0.82,0.78,0.66),0.85)

def box(loc, scale, material, rot=(0,0,0)):
    bpy.ops.mesh.primitive_cube_add(location=loc, rotation=rot)
    o=bpy.context.object; o.scale=scale; o.data.materials.append(material); return o
def cyl(loc, r, h, material, rot=(0,0,0), verts=20):
    bpy.ops.mesh.primitive_cylinder_add(location=loc, rotation=rot, vertices=verts, radius=r, depth=h)
    o=bpy.context.object; o.data.materials.append(material); return o
def cone(loc, r, h, material, rot=(0,0,0), verts=20):
    bpy.ops.mesh.primitive_cone_add(location=loc, rotation=rot, vertices=verts, radius1=r, depth=h)
    o=bpy.context.object; o.data.materials.append(material); return o
def sph(loc, r, material, scale=(1,1,1)):
    bpy.ops.mesh.primitive_uv_sphere_add(location=loc, radius=r, segments=24, ring_count=16)
    o=bpy.context.object; o.scale=scale; o.data.materials.append(material); return o
def torus(loc, R, r, material, rot=(0,0,0)):
    bpy.ops.mesh.primitive_torus_add(location=loc, rotation=rot, major_radius=R, minor_radius=r, major_segments=32, minor_segments=10)
    o=bpy.context.object; o.data.materials.append(material); return o

def gas_lamp():
    cyl((0,0,0.08),0.34,0.16,IRON); cyl((0,0,1.05),0.07,1.9,IRON)
    torus((0,0,0.55),0.16,0.035,BRASS); torus((0,0,1.65),0.15,0.03,BRASS)
    box((0,0,2.25),(0.34,0.34,0.42),IRON); box((0,0,2.25),(0.27,0.27,0.34),GLASS)
    sph((0,0,2.25),0.17,FLAME,(1,1,1.5)); cone((0,0,2.85),0.5,0.42,IRON,verts=4)
    sph((0,0,3.12),0.09,BRASS)
def crystal():
    cyl((0,0,0.12),0.75,0.24,STONE,verts=9)
    for x,y,h,r,m,tilt in [(0,0,1.7,0.34,PURPLE,0.08),(-0.45,0.1,1.1,0.24,TEAL,-0.35),(0.48,-0.05,1.25,0.26,CRIMSON,0.38),(-0.2,-0.35,0.8,0.18,PURPLE,-0.15),(0.25,0.35,0.65,0.15,TEAL,0.2)]:
        cone((x,y,h/2+0.15),r,h,m,(tilt,tilt*0.5,0),verts=6)
def candle_altar():
    box((0,0,0.35),(0.95,0.55,0.35),STONE); box((0,0,0.78),(1.05,0.62,0.1),STONE2)
    box((0,0,0.9),(0.75,0.42,0.04),RED)
    for i,(x,y,h) in enumerate([(-0.65,-0.25,0.75),(-0.35,0.22,0.55),(0,0,0.95),(0.38,-0.2,0.6),(0.68,0.22,0.8)]):
        cyl((x,y,0.92+h/2),0.09,h,WAX); sph((x,y,1.02+h),0.075,FLAME,(0.75,0.75,1.7))
    torus((0,0,1.25),0.3,0.025,GOLD,(math.radians(90),0,0))
def coffin():
    box((0,0,0.35),(0.55,1.15,0.35),WOOD)
    box((0,0.55,0.38),(0.68,0.55,0.38),WOOD2); box((0,0,0.74),(0.48,1.05,0.07),WOOD2)
    box((0,0.45,0.84),(0.07,0.34,0.04),GOLD); box((0,0.45,0.85),(0.24,0.07,0.04),GOLD)
    for y in (-0.8,0,0.8): box((0,y,0.72),(0.6,0.06,0.05),IRON)
def bookshelf():
    box((0,0,1.15),(0.95,0.28,1.15),WOOD)
    cols=[RED,BLUE,GREEN,PURPLE,BRASS,CRIMSON,TEAL]
    for si,z in enumerate((0.45,1.05,1.65)):
        box((0,-0.3,z-0.28),(0.88,0.04,0.05),WOOD2)
        x=-0.72
        for i in range(9):
            h=0.42+((i*37+si*13)%10)/45
            box((x,-0.31,z+h/2-0.25),(0.065,0.05,h/2),cols[(i+si*3)%len(cols)],(0,0,0.06 if i==8 else 0))
            x+=0.17
    box((0,-0.05,2.38),(1.02,0.36,0.09),WOOD2); sph((-0.6,-0.25,2.6),0.16,TEAL)
def cauldron():
    sph((0,0,0.72),0.72,IRON,(1,1,0.82)); cyl((0,0,1.22),0.58,0.14,IRON)
    cyl((0,0,1.3),0.5,0.05,TEAL); torus((0,0,1.05),0.66,0.045,BRASS)
    for a in (0.4,2.5,4.6):
        cyl((math.cos(a)*0.45,math.sin(a)*0.45,0.22),0.07,0.5,IRON,(math.sin(a)*0.35,-math.cos(a)*0.35,0))
    for x,y,r in [(-0.25,0.1,0.13),(0.18,-0.15,0.17),(0.3,0.25,0.1)]:
        sph((x,y,1.42),r,TEAL)
    cyl((0.45,0.2,1.65),0.035,0.95,WOOD2,(0.7,-0.5,0))
def tarot_table():
    cyl((0,0,0.85),0.95,0.1,WOOD,verts=28); cyl((0,0,0.42),0.16,0.8,WOOD2)
    cyl((0,0,0.07),0.55,0.14,WOOD,verts=24); cyl((0,0,0.93),0.82,0.035,RED,verts=28)
    for i in range(7):
        a=i*math.pi*2/7
        box((math.cos(a)*0.48,math.sin(a)*0.48,0.98),(0.14,0.2,0.018),PAPER,(0,0,-a))
        box((math.cos(a)*0.48,math.sin(a)*0.48,1.0),(0.1,0.15,0.01),PURPLE if i%2 else GOLD,(0,0,-a))
    sph((0,0,1.12),0.22,TEAL); cyl((0,0,0.97),0.16,0.08,BRASS)
def gargoyle():
    box((0,0,0.3),(0.7,0.7,0.3),STONE); box((0,0,0.68),(0.55,0.55,0.12),STONE2)
    sph((0,0,1.25),0.48,STONE,(0.9,0.8,1.15)); sph((0,-0.08,1.88),0.34,STONE,(1,0.9,0.95))
    cone((-0.28,0,2.25),0.11,0.42,STONE2,(0,0.45,0)); cone((0.28,0,2.25),0.11,0.42,STONE2,(0,-0.45,0))
    sph((-0.13,-0.34,1.95),0.055,CRIMSON); sph((0.13,-0.34,1.95),0.055,CRIMSON)
    for s in (-1,1):
        box((s*0.62,0.18,1.55),(0.48,0.07,0.62),STONE,(0.15,s*-0.55,s*0.35))
        cyl((s*0.42,-0.25,0.95),0.13,0.65,STONE,(0.5,s*-0.3,0))
        sph((s*0.52,-0.5,0.72),0.17,STONE2,(1.2,1,0.7))
def fog_lantern():
    cyl((0,0,0.1),0.42,0.2,BRASS); cyl((0,0,0.85),0.36,1.3,TEAL,verts=8)
    for i in range(8):
        a=i*math.pi/4; box((math.cos(a)*0.38,math.sin(a)*0.38,0.85),(0.035,0.035,0.68),BRASS)
    torus((0,0,0.25),0.4,0.045,BRASS); torus((0,0,1.48),0.4,0.045,BRASS)
    cone((0,0,1.78),0.5,0.45,IRON,verts=8); torus((0,0,2.18),0.2,0.04,BRASS,(math.radians(90),0,0))
    sph((0,0,0.85),0.2,FLAME,(1,1,1.6))
def steam_valve():
    cyl((0,0,0.55),0.34,1.1,IRON); cyl((0,0,0.12),0.55,0.24,BRASS)
    cyl((-0.55,0,0.75),0.2,0.8,BRASS,(0,math.radians(90),0)); cyl((0.55,0,0.75),0.2,0.8,BRASS,(0,math.radians(90),0))
    cyl((0,0,1.35),0.11,0.55,BRASS); torus((0,0,1.72),0.52,0.07,RED)
    for i in range(4):
        a=i*math.pi/2; cyl((math.cos(a)*0.26,math.sin(a)*0.26,1.72),0.045,0.52,RED,(math.radians(90),0,-a+math.pi/2))
    sph((0,0,1.72),0.14,BRASS)
    cyl((0,-0.42,1.05),0.2,0.08,PAPER,(math.radians(90),0,0)); torus((0,-0.47,1.05),0.2,0.03,BRASS)
def gravestone():
    box((0,0,0.15),(0.75,0.45,0.15),STONE)
    box((0,0,0.95),(0.52,0.16,0.8),STONE2); cyl((0,0,1.75),0.52,0.16,STONE2,(math.radians(90),0,0),verts=24)
    box((0,-0.1,1.25),(0.07,0.03,0.42),STONE); box((0,-0.1,1.32),(0.26,0.03,0.07),STONE)
    for x,z in [(-0.3,0.55),(0.25,0.4),(0.05,0.7)]:
        sph((x,-0.12,z),0.09,GREEN,(1.4,0.4,0.8))
    cyl((0.55,-0.25,0.35),0.07,0.5,WAX); sph((0.55,-0.25,0.68),0.06,FLAME,(0.75,0.75,1.6))
def pocket_watch():
    torus((0,0,1.15),0.78,0.13,GOLD,(math.radians(90),0,0))
    cyl((0,0,1.15),0.72,0.1,PAPER,(math.radians(90),0,0),verts=36)
    for i in range(12):
        a=i*math.pi/6; box((math.cos(a)*0.58,-0.07,1.15+math.sin(a)*0.58),(0.035,0.02,0.09),IRON,(0,0,a))
    box((0.18,-0.09,1.32),(0.035,0.02,0.34),IRON,(0,0.7,0)); box((-0.2,-0.09,1.02),(0.03,0.02,0.42),CRIMSON,(0,-1.1,0))
    cyl((0,0,2.08),0.13,0.22,GOLD); torus((0,0,2.38),0.2,0.045,GOLD,(math.radians(90),0,0))
    box((0,0,0.18),(0.65,0.4,0.18),WOOD)

PROPS = {
 "atlas_gas_lamp": gas_lamp, "atlas_crystal_cluster": crystal,
 "atlas_candle_altar": candle_altar, "atlas_coffin": coffin,
 "atlas_bookshelf": bookshelf, "atlas_cauldron": cauldron,
 "atlas_tarot_table": tarot_table, "atlas_gargoyle": gargoyle,
 "atlas_fog_lantern": fog_lantern, "atlas_steam_valve": steam_valve,
 "atlas_gravestone": gravestone, "atlas_pocket_watch": pocket_watch,
}

scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.samples = 24
scene.cycles.use_denoising = False
scene.cycles.device = 'CPU'
scene.render.resolution_x = 256; scene.render.resolution_y = 256
scene.render.film_transparent = True
scene.render.image_settings.file_format = 'PNG'
scene.view_settings.view_transform = 'Standard'
world = bpy.data.worlds.new("W"); scene.world = world; world.use_nodes = True
world.node_tree.nodes["Background"].inputs[1].default_value = 0.55

for name, fn in PROPS.items():
    clear(); fn()
    # camera 3/4 view
    cam_data = bpy.data.cameras.new("cam"); cam = bpy.data.objects.new("cam", cam_data)
    scene.collection.objects.link(cam); scene.camera = cam
    cam.location = (4.6, -5.2, 4.2); cam.rotation_euler = (math.radians(58), 0, math.radians(41))
    cam_data.type = 'ORTHO'; cam_data.ortho_scale = 4.5
    for loc, energy, col in [((3,-3,6),900,(1,0.85,0.65)), ((-4,-2,4),350,(0.6,0.7,1.0)), ((0,4,5),250,(0.8,0.6,1.0))]:
        ld = bpy.data.lights.new("L",'POINT'); ld.energy = energy; ld.color = col
        lo = bpy.data.objects.new("L", ld); lo.location = loc; scene.collection.objects.link(lo)
    scene.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)
    print("RENDERED", name)
print("ALL_DONE")
