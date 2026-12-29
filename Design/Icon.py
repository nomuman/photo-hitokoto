import bpy
from mathutils import Vector
from math import cos, sin, radians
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

def color(hex_code):
    def lin(x):
        return (x / 12.92) if x <= .04045 else ((x + .055) / 1.055) ** 2.4
    return tuple(lin(int(hex_code[i:i+2], 16) / 255) for i in range(0, 6, 2)) + (1,)

def enamel(name, tint, roughness=.31, coat=.2):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = color(tint)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = mat.diffuse_color
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Coat Weight"].default_value = coat
    shader.inputs["Coat Roughness"].default_value = .22
    return mat

def group(name, point, angle):
    obj = bpy.data.objects.new(name, None)
    scene.collection.objects.link(obj)
    obj.location = point
    obj.rotation_euler = [radians(x) for x in angle]
    return obj

def finish(obj, name, material, parent):
    obj.name = name
    obj.parent = parent
    obj.data.materials.append(material)
    for face in obj.data.polygons:
        face.use_smooth = True
    return obj

def oval(name, center, axes, material, parent=None, angle=0):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=80, ring_count=48, location=center)
    obj = finish(bpy.context.object, name, material, parent)
    obj.scale = axes
    obj.rotation_euler.z = radians(angle)
    return obj

def arc(center, radius, start, stop, steps=16):
    return [(center[0] + radius * cos(radians(start + (stop-start)*i/steps)),
             center[1] + radius * sin(radians(start + (stop-start)*i/steps))) for i in range(steps+1)]

def shape(name, center, line, height, bevel, material, parent=None):
    mesh = bpy.data.meshes.new(name)
    vertices = [(x, y, z) for z in [-height / 2, height / 2] for x, y in line]
    n = len(line)
    quads = [(i, (i+1)%n, n+(i+1)%n, n+i) for i in range(n)]
    faces = [tuple(reversed(range(n))), tuple(range(n, n*2))] + quads
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)
    obj.location = center
    modifier = obj.modifiers.new("Soft rolled edges", 'BEVEL')
    modifier.width = bevel
    modifier.segments = 12
    modifier.use_clamp_overlap = False
    modifier.limit_method = 'ANGLE'
    modifier.angle_limit = .28
    modifier.harden_normals = True
    obj.modifiers.new("Clean surface", 'WEIGHTED_NORMAL')
    return finish(obj, name, material, parent)

def tile(name, center, width, height, depth, radius, bevel, mat, parent=None):
    a, b = width/2 - radius, height/2 - radius
    line = []
    for i, pair in enumerate([(a,b),(-a,b),(-a,-b),(a,-b)]):
        line += arc(pair, radius, i*90, (i+1)*90)
    return shape(name, center, line, depth, bevel, mat, parent)

def bezier(p0, p1, p2, p3, steps=12):
    points = []
    for j in range(1, steps+1):
        t = j/steps
        points.append(tuple((1-t)**3*a + 3*(1-t)**2*t*b + 3*(1-t)*t*t*c + t**3*d
                            for a,b,c,d in zip(p0,p1,p2,p3)))
    return points

def light(name, center, size, energy, tint):
    data = bpy.data.lights.new(name, 'AREA')
    data.shape = 'DISK'
    data.energy = energy
    data.size = size
    data.color = color(tint)[:3]
    obj = bpy.data.objects.new(name, data)
    obj.location = center
    obj.rotation_euler = (-Vector(center)).to_track_quat('-Z','Y').to_euler()
    scene.collection.objects.link(obj)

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
