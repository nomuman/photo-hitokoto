import bpy
from mathutils import Vector
from math import pi, cos, sin, radians
from pathlib import Path
import os

output = Path(os.environ.get("ICON_OUTPUT", Path.cwd()))
output.mkdir(parents=True, exist_ok=True)
size = int(os.environ.get("ICON_SIZE", 1024))
style = os.environ.get("ICON_STYLE", "poppy")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.samples = int(os.environ.get("ICON_SAMPLES", 96))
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
background.inputs["Strength"].default_value = 0.48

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

palette = {
    'tide': ('087CA7', '37C6E2', 'FF4734'),
    'berry': ('6540CB', '55D4ED', 'FF4834'),
    'poppy': ('FF5128', '34C8DA', '193C5A'),
    'honey': ('FFAD16', '32BCD3', 'FF462E'),
    'night': ('122039', '2289A2', 'F54334'),
}
base, sky, voice = palette[style]
paper = enamel("Warm porcelain", "FFFBF6", .38, .15)
yellow = enamel("Yolk", "FFCB14", .37, .12)
upper = enamel("Tangerine", "FF7826", .29, .24)
lower = enamel("Papaya", "EF4517", .3)
eye = enamel("Espresso", "29172A", .22, .45)
light_dot = enamel("Pearl", "FFFFFC", .21, .2)
blue = enamel("Clear sky", sky, .46, .09)
message = enamel("Spoken word", voice, .26, .32)
tile("Backdrop", (0,0,-.4), 22, 22, .5, .8, .12, enamel("Field", base, .68, 0))
card = group("Instant print", (-.39,.28,.33), (-4,-6,10))
tile("Print edge", (0,0,0), 6.14, 6.65, .46, .6, .20, paper, card)
tile("Image", (0,.32,.25), 5.35, 5.12, .20, .42, .085, blue, card)
bird = group("Piyo", (-.18,.21,.0), (0,0,-16))
bird.parent = card
oval("Chest", (-.09,-1.43,.43), (1.44,1.11,.67), yellow, bird)
oval("Cheeks", (0,.02,.43), (2.07,1.91,1.36), yellow, bird)
oval("Tuft A", (-.54,1.98,.65), (.30,.65,.38), yellow, bird, 31)
oval("Tuft B", (.01,1.95,.65), (.28,.57,.34), yellow, bird, -16)
blush = enamel("Cheek tint", "FF9761", .46, .08)
for n in [-1,1]:
    spot = oval("Blush", (n*1.258,-.19,1.48), (.26,.136,.066), blush, bird)
    spot.rotation_euler.y = radians(n*27)
    oval("Eye", (n*.85,.30,1.644), (.225,.285,.155), eye, bird)
    oval("Catchlight", (n*.85-.057,.394,1.788), (.050,.050,.026), light_dot, bird)
oval("Lower bill", (.04,-.53,1.76), (.57,.32,.335), lower, bird)
oval("Beak", (.025,-.263,1.854), (.748,.337,.478), upper, bird)
oval("Wing", (-1.62,-1.46,.94), (.47,.81,.46), yellow, bird, -32)
oval("Wing", (1.43,-1.67,.84), (.43,.59,.46), yellow, bird, 32)
bubble = group("One word", (1.70,-2.22,2.19), (-3,4,-9))
a,b,r = 1.09,.12,1.07
line = arc((a,b),r,0,90)
line += [(-.70,b+r)]
line += bezier(line[-1],(-1.07,1.19),(-1.42,1.68),(-1.67,1.68))
line += arc((-1.67,1.53),.15,90,202)[1:]
line += bezier(line[-1],(-1.72,1.25),(-1.58,1.095),(-1.764,.951))
line += arc((-a,b),r,129,180)[1:]
line += arc((-a,-b),r,180,270)
line += arc((a,-b),r,270,360)
shape("Speech bubble", (0,0,0), line, .60, .085, message, bubble)
for j in [-1,0,1]:
    oval("Dot", (j*.967,.007,.347), (.295,.295,.15), light_dot, bubble)
light("Window", (-4.3,6.1,9), 5.6, 960, "FFF4E2")
light("Bounce", (5,1.5,6.5), 4.5, 350, "DFF2FF")
light("Edge", (1,6,2), 3.4, 380, "FFFEFA")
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
