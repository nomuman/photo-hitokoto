import bpy
from Studio import arc, bezier, enamel, group, light, oval, shape, tile
from pathlib import Path
import os

output = Path(os.environ.get("ICON_OUTPUT", Path.cwd()))
output.mkdir(parents=True, exist_ok=True)
size = int(os.environ.get("ICON_SIZE", 1024))
style = os.environ.get("ICON_STYLE", "Hitokoto")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.samples = int(os.environ.get("ICON_SAMPLES", 124))
scene.cycles.max_bounces = 6
scene.cycles.use_denoising = True
scene.render.threads_mode = 'FIXED'
scene.render.threads = int(os.environ.get("ICON_THREADS", 4))
scene.render.resolution_x = size
scene.render.resolution_y = size
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = 'PNG'
scene.render.use_stamp_filename = False
scene.render.image_settings.color_mode = 'RGB'
scene.render.image_settings.color_depth = '8'
scene.view_settings.view_transform = 'Khronos PBR Neutral'
scene.world = bpy.data.worlds.new("Studio")
scene.world.use_nodes = True
background = scene.world.node_tree.nodes.get("Background")
background.inputs["Color"].default_value = (0.91, 0.95, 1, 1)
background.inputs["Strength"].default_value = 0.58

paper = enamel("Ivory", "FFFCF1", .34,.14)
ink = enamel("Ink", "241F22", .43,.045)
red = enamel("Vermilion", "E93616", .66,0)
sunny = os.environ.get("SKY", "blue") == "gold"
sky = enamel("Sky", "FFBD14" if sunny else "40BCF2", .4,.12)
sun = enamel("Sun", "F2380E" if sunny else "FFBD0A", .26,.22)
tile("Ground",(0,0,-.42),25,25,.5,1,.1,red)
card=group("Laughing photo",(-.06,.50,.60),(-5,-5,9))
unit=.072
def xy(x,y):
    return ((x-61.5)*unit,(54.5-y)*unit)
def segment(name,points,z,r,mat):
    curve=bpy.data.curves.new(name,type="CURVE")
    curve.dimensions='3D'
    curve.bevel_depth=r
    curve.bevel_resolution=10
    sp=curve.splines.new('POLY')
    sp.points.add(len(points)-1)
    for pt,(x,y) in zip(sp.points,points):
        pt.co=(*xy(x,y),z,1)
    obj=bpy.data.objects.new(name,curve)
    scene.collection.objects.link(obj)
    obj.parent=card
    curve.materials.append(mat)
    for x,y in [points[0],points[-1]]:
        oval(name+" cap",(*xy(x,y),z),(r,r,r),mat,card)
edge=arc((96,26),15,-90,0)+arc((96,83),15,0,90)
edge+=[(60,98)]
edge+=bezier(edge[-1],(55,98),(54,99),(50,103))
edge+=bezier(edge[-1],(45,108),(37,112),(30,114))
edge+=bezier(edge[-1],(26,115.15),(23,112.5),(24.8,108.5))
edge+=bezier(edge[-1],(27.7,102.1),(27.9,98.49),(24,97.697))
edge+=arc((27,83),15,101.54,180)[1:]
edge+=arc((27,26),15,180,270)
shape("Photo and speech bubble",(0,0,0),[xy(*p) for p in reversed(edge)],.75,.15,paper,card)
view=arc((95,27),7,-90,0)+[(102,55)]
view+=bezier(view[-1],(102,60),(98,64),(94,60))
view+=[(85.6,50.5)]
view+=bezier(view[-1],(83.4,48),(80.6,48),(78.4,50.5))
view+=[(70,60)]
view+=bezier(view[-1],(65,65.5),(58,65.5),(53,60))
view+=[(44.6,50.5)]
view+=bezier(view[-1],(42.4,48),(39.6,48),(37.4,50.5))
view+=[(29,60)]
view+=bezier(view[-1],(25,64),(21,60),(21,55))
view+=arc((28,27),7,180,270)
shape("Sky", (0,0,.417),[xy(*p) for p in reversed(view)],.20,.081,sky,card)
oval("Sun",(*xy(61.5,34),.53),(.665,.665,.202),sun,card)
for x in [41,82]:
    ridge=[(x-12.5,59.9),(x-3.6,50.1)]
    ridge+=bezier(ridge[-1],(x-1.65,47.93),(x+1.65,47.93),(x+3.6,50.1))
    ridge+=[(x+12.5,59.9)]
    segment("Smiling mountain",ridge,.503,.278,ink)
mouth=[(43.5,76)]
mouth+=bezier(mouth[-1],(51.5,86.8),(72.5,86.8),(80.5,74),48)
segment("Smile",mouth,.377,.26,ink)
light("Window", (-4.3,6.1,9), 6.4, 790, "FFF4E2")
light("Bounce", (5,1.5,6.5), 5.3, 310, "E2F2FF")
light("Edge", (1,6,2), 4, 195, "FFFEFA")
cam = bpy.data.cameras.new("Flat projection")
cam.type = 'ORTHO'
cam.ortho_scale = 10
camera = bpy.data.objects.new("Icon camera",cam)
scene.collection.objects.link(camera)
camera.location = (0,0,17)
scene.camera = camera
scene.render.filepath = "//AppIcon.png"
bpy.context.preferences.filepaths.save_version = 0
if size >= 1024:
    bpy.ops.wm.save_as_mainfile(filepath=str(output / (style + ".blend")), compress=True, relative_remap=False)
scene.render.filepath = str((output / (style + ".png")).resolve())
bpy.ops.render.render(write_still=True)
