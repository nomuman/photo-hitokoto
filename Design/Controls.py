import json
import os
import re
from math import cos, pi, radians, sin
from pathlib import Path

import bpy
from Studio import arc, bezier, color as linear, group, oval, shape, tile

output = Path(os.environ.get("ICON_OUTPUT", "Controls"))
output.mkdir(parents=True, exist_ok=True)
info = {"author": "xcode", "version": 1}
(output / "Contents.json").write_text(json.dumps({"info": info}) + "\n")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.samples = 16
scene.cycles.max_bounces = 3
scene.cycles.use_denoising = False
scene.render.threads_mode = 'FIXED'
scene.render.threads = 2
scene.render.film_transparent = True
scene.render.use_stamp_filename = False
scene.render.use_stamp_date = False
scene.render.use_stamp_render_time = False
scene.render.image_settings.color_mode = 'RGBA'
scene.render.resolution_percentage = 100
scene.view_settings.view_transform = 'Standard'
scene.render.dither_intensity = 0
camera = bpy.data.cameras.new("Orthographic")
camera.type = 'ORTHO'
camera.ortho_scale = 10
scene.camera = bpy.data.objects.new("Camera", camera)
scene.collection.objects.link(scene.camera)
scene.camera.location = (0, 0, 20)
style = (Path(__file__).resolve().parents[1] / "Hitokoto/Views/Style.swift").read_text()
palette = {}
for token, light, dark in re.findall(r"static let (\w+) = (?:adaptive\(|Color\(hex: )0x([A-F0-9]{6})(?:, 0x([A-F0-9]{6}))?\)", style):
    palette[token] = [light, dark or light]
palette["restingFace"] = [palette["paper"][0], palette["softInk"][1]]
ramps = {}


def material(token):
    mat = bpy.data.materials.new(token)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    geometry = nodes.new("ShaderNodeNewGeometry")
    direction = nodes.new("ShaderNodeVectorMath")
    direction.operation = 'DOT_PRODUCT'
    direction.inputs[1].default_value = (-.42, .52, .74)
    links.new(geometry.outputs["Normal"], direction.inputs[0])
    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.interpolation = 'EASE'
    for point in (.63, .82):
        ramp.color_ramp.elements.new(point)
    ramps[token] = ramp.color_ramp.elements
    links.new(direction.outputs["Value"], ramp.inputs[0])
    emission = nodes.new("ShaderNodeEmission")
    links.new(ramp.outputs[0], emission.inputs[0])
    links.new(emission.outputs[0], nodes["Material Output"].inputs[0])
    return mat


def appearance(dark):
    for token, stops in ramps.items():
        base = linear(palette[token][dark])
        stops[0].color = tuple(c * .52 for c in base[:3]) + (1,)
        stops[1].color = stops[2].color = base
        stops[3].color = tuple(c + (1 - c) * .15 for c in base[:3]) + (1,)


paper = material("paper")
slate = material("softInk")
ink = material("ink")
face = material("faceInk")
resting_face = material("restingFace")
red = material("mainRule")
lead = material("mainInk")
warning = material("warningInk")
blue = material("secondaryInk")
sky = material("secondaryRule")
sun = material("tertiaryFill")
gold = material("tertiaryInk")
root = group("Pin", (0, 0, 0), (0, 0, 0))


def verify_palette(filename, dark):
    image = bpy.data.images.load(filename)
    image.colorspace_settings.name = "Non-Color"
    pixels = bytes(round(c * 255) for c in image.pixels[:])
    bpy.data.images.remove(image)
    colors = {pixels[i:i+3] for i in range(0, len(pixels), 4) if pixels[i+3] == 255}
    materials = {obj.active_material.name for obj in root.children_recursive if obj.active_material}
    missing = [name for name in materials if bytes.fromhex(palette[name][dark]) not in colors]
    if missing:
        raise ValueError(f"{filename} is missing base colors for {missing}")


def last_frame(sheet, target, edge):
    image = bpy.data.images.load(str(sheet.resolve()))
    image.colorspace_settings.name = "Non-Color"
    width = image.size[0]
    source = image.pixels[:]
    frame = bpy.data.images.new(target.stem, width=edge, height=edge, alpha=True)
    frame.colorspace_settings.name = "Non-Color"
    frame.pixels[:] = [c for y in range(1, edge + 1)
                       for c in source[(y * width - edge) * 4:y * width * 4]]
    frame.filepath_raw = str(target.resolve())
    frame.file_format = 'PNG'
    frame.save()
    bpy.data.images.remove(frame)
    bpy.data.images.remove(image)


def save(name, angle=0, points=22, template=False, columns=1, rows=1, resting=None):
    camera.ortho_scale = 10 * max(columns, rows)
    root.rotation_euler.z = radians(angle)
    folder = output / f"Pin{name}.imageset"
    folder.mkdir(exist_ok=True)
    if resting:
        stills = output / f"Pin{resting}.imageset"
        stills.mkdir(exist_ok=True)
    images = []
    resting_images = []
    for dark in range(1 if template else 2):
        appearance(dark)
        for scale in [2, 3]:
            scene.render.resolution_x = points * scale * columns
            scene.render.resolution_y = points * scale * rows
            suffix = "-dark" if dark else ""
            filename = f"{name}{suffix}@{scale}x.png"
            scene.render.filepath = str((folder / filename).resolve())
            bpy.ops.render.render(write_still=True)
            if not template:
                verify_palette(scene.render.filepath, dark)
            image = {"filename": filename, "idiom": "universal", "scale": f"{scale}x"}
            if dark:
                image["appearances"] = [{"appearance": "luminosity", "value": "dark"}]
            images.append(image)
            if resting:
                still = stills / f"{resting}{suffix}@{scale}x.png"
                last_frame(folder / filename, still, points * scale)
                verify_palette(str(still.resolve()), dark)
                resting_images.append({**image, "filename": still.name})
    props = {"template-rendering-intent": "template" if template else "original"}
    catalog = {"images": images, "info": info, "properties": props}
    (folder / "Contents.json").write_text(json.dumps(catalog, indent=2) + "\n")
    if resting:
        catalog["images"] = resting_images
        (stills / "Contents.json").write_text(json.dumps(catalog, indent=2) + "\n")
    for obj in list(root.children_recursive):
        bpy.data.objects.remove(obj, do_unlink=True)


def dot(x, y, r, mat=ink, z=0, depth=None):
    oval(mat.name, (x, y, z), (r, r, depth or r), mat, root)


def slab(x, y, w, h, mat, z=0, radius=.6, angle=0, depth=.7):
    obj = tile(mat.name, (x, y, z), w, h, depth, radius, min(.27, radius * .75, depth * .45), mat, root)
    obj.rotation_euler.z = radians(angle)


def line(path, radius=.57, mat=slate, z=0, loop=False):
    curve = bpy.data.curves.new(mat.name, type='CURVE')
    curve.dimensions = '3D'
    curve.bevel_depth = radius
    curve.bevel_resolution = 5
    spline = curve.splines.new('POLY')
    spline.points.add(len(path)-1)
    spline.use_cyclic_u = loop
    for pt, (x, y) in zip(spline.points, path):
        pt.co = (x, y, z, 1)
    obj = bpy.data.objects.new(mat.name, curve)
    scene.collection.objects.link(obj)
    obj.parent = root
    curve.materials.append(mat)
    if not loop:
        for x, y in (path[0], path[-1]):
            dot(x, y, radius, mat, z)


def ring(x, y, size, thickness=.55, mat=slate, z=0):
    line(arc((x, y), size, 0, 360, 48)[:-1], thickness, mat, z, True)


for selected in (False, True):
    edge = blue if selected else ink
    fill = sky if selected else slate
    suffix = "" if selected else "Idle"
    slab(0, 0, 8.1, 7.2, edge, radius=1.35)
    slab(0, 0, 7.35, 6.45, paper, .42, 1.1)
    slab(0, .46, 6.25, 4.5, fill, .84, .76)
    dot(1.24, 1.5, .93, paper, 1.26, .36)
    line([(-2.56, -.88), (-1, .69), (.41, -.8), (1.38, .02), (2.52, -.97)], .54, ink, 1.23)
    save("Photo" + suffix, 7 if selected else 0, 28)

    slab(0, .56, 8.35, 6.35, edge, radius=2)
    shape("Tail", (0, 0, 0), [(-2.8, -4.15), (.6, -2.1), (-2.9, -1)], .68, .18, edge, root)
    for x in [-2.25, 0, 2.25]:
        dot(x, .56, .74, paper, .42, .44)
    save("Talk" + suffix, -5 if selected else 0, 28)

    for i, mat in enumerate([edge, fill, edge]):
        slab(0, 1.45 - i*1.3, 7.85, 5.22, mat, i*.79, .96)
    slab(0, -1.15, 7.05, 4.39, paper, 2.02, .71)
    line([(-2.42, -.56), (2.42, -.56)], .49, edge, 2.4)
    line([(-2.42, -1.92), (.53, -1.92)], .42, edge, 2.4)
    save("Album" + suffix, 5 if selected else 0, 28)

slab(0, .84, 2.9, 6.93, red, radius=.68, depth=1.5)
slab(0, 2.72, 2.96, .86, paper, .03, .3, depth=1.56)
shape("Point", (0, 0, 0), [(0, -4.92), (1.44, -2.19), (-1.44, -2.19)], 1.24, .22, lead, root)
shape("Lead", (0, 0, .08), [(0, -5.02), (.74, -3.57), (-.74, -3.57)], 1.34, .18, ink, root)
save("Pencil", -41, 34)
for i in range(8):
    a = radians(i*45)
    slab(3.48*cos(a), 3.48*sin(a), 1.92, 1.58, slate, radius=.45, angle=i*45, depth=1)
ring(0, 0, 2.53, 1.19)
ring(0, 0, 1.79, .44, paper, .87)
dot(0, 0, 1.4, ink, .52, .7)
save("Gear", 9, 28)
for i in range(8):
    a = radians(i*45)
    line([(r*cos(a), r*sin(a)) for r in [3.52, 4.15]], .47, blue)
dot(0, 0, 2.84, sky, depth=1.66)
save("Morning", 9)
shape("Sunset", (0, -.78, 0), arc((0, 0), 3.16, 0, 180, 48), 1.54, .25, sky, root)
for angle in range(45, 136, 45):
    a = radians(angle)
    line([(r*cos(a), -.78 + r*sin(a)) for r in (4.1, 4.72)], .42, blue)
slab(0, -1.25, 9.06, 1.18, ink, 1.01, .58)
slab(0, -3.13, 5.75, 1.08, blue, radius=.53)
save("Evening")


def expression(active, blink, squint, cheeks=0, joy=0):
    dot(0, 0, 4.38, sun if active else slate, depth=1.65)
    if not active:
        dot(0, 0, 3.63, resting_face, .64, 1.29)
    for x in [-1.72, 1.72]:
        if not active or blink < 1:
            oval("Eye", (x, .84, 1.86), (.48, .64 - .46 * blink, .31), face, root)
        else:
            ends = .91 - .30 * squint
            line([(x-.86, ends), (x, .91 + .62 * squint), (x+.86, ends)], .45, face, 1.62)
        if active and cheeks > 0:
            dot(2.92 if x > 0 else -2.92, -.57 + .18 * joy, .6 * cheeks, gold, 1.18, .29)
    corner = -.94 + .25 * joy
    lip = -2 - .45 * squint - .21 * joy
    mouth = [(-1.67, corner)]
    mouth += bezier(mouth[0], (-.8, lip), (.93, lip), (1.67, corner))
    line(mouth, .48, face, 1.58 if active else 1.85)


def ease(t):
    u = max(0, min(1, t))
    return u * u * (3 - 2 * u)


def pulse(t):
    return sin(pi * t) ** 2 if 0 < t < 1 else 0


expression(False, 0, 0)
save("Smile", points=30)

sheet = root
for i in range(18):
    row, col = divmod(i, 6)
    dip = pulse(i / 5)
    rise = pulse((i - 2) / 10)
    land = pulse((i - 9) / 7)
    turn = ease((i - 2) / 7)
    grin = pulse((i - 2) / 13)
    height = -.26 * dip + .34 * rise - .09 * land
    roll = 9 * turn - 4 * dip + 6 * rise - 1.6 * land
    root = group(f"Laugh {i}", (10 * (col - 2.5), 10 * (1 - row) + height, 0),
                 (5 * dip - 8 * rise, -5 * grin, roll))
    root.parent = sheet
    squash = .05 * dip - .026 * rise + .014 * land
    root.scale = (1 + squash, 1 - squash, 1)
    expression(True, ease(i / 2), ease((i - 2) / 4), ease((i - 2) / 5), grin)
root = sheet
save("LaughMotion", points=30, columns=6, rows=3, resting="Laugh")

line([(-2.11, .13), (-2.11, 1.38)] + arc((0, 1.38), 2.11, 180, 0) + [(2.11, .13)], .67)
slab(0, -1.4, 7.5, 5.39, slate, .8, 1.2, depth=1.6)
line([(0, -.7), (0, -2.12)], .57, paper, 1.58)
save("Lock")
for x, person in [(-2.35, blue), (2.35, sky)]:
    slab(x, -2.11, 4.06, 3.04, person, radius=1.48, depth=1.4)
    dot(x, 1.64, 1.65, person, depth=1.18)
save("People")
for x in (-3.13, 3.13):
    slab(x, -1.43, 3.13, 2.56, sky, radius=1.22, depth=1.25)
    dot(x, 1.2, 1.25, sky)
slab(0, -2.1, 4.52, 3.3, blue, 2, 1.61, depth=1.54)
dot(0, 1.99, 1.57, blue, 2)
save("Group")
for x in (-1.75, 1.75):
    slab(x, -2.68, 1.97, 3.39, gold, -.55, .36, 19 if x > 0 else -19)
dot(0, 1.06, 3.58, sun, .4, 1.36)
star = []
for i in range(10):
    a = radians(90 + i * 36)
    r = 2.36 if i % 2 == 0 else 1.26
    star.append((r*cos(a), 1.06 + r*sin(a)))
shape("Star", (0, 0, 1.8), star, .58, .12, face, root)
save("Medal", -8)
dot(0, 0, 4.02, slate, depth=.82)
dot(0, 0, 3.15, paper, .41, .61)
line([(0, 1.99), (0, 0), (1.65, -.86)], .5, ink, 1.01)
save("Clock")
slab(0, 3.92, 2.62, 1.15, ink, radius=.55)
slab(0, 3.15, 1.16, 1.38, ink, radius=.46)
slab(3.02, 2.21, 1.7, 1.06, ink, radius=.48, angle=-45)
dot(0, -.7, 3.83, slate, .52, .84)
dot(0, -.7, 2.9, paper, .98, .58)
line([(0, -.7), (1.23, .88)], .45, ink, 1.61)
dot(0, -.7, .73, ink, 1.61)
save("Stopwatch")
slab(0, -1.36, 6.26, 5.84, warning, radius=1)
slab(0, 2.81, 8.25, 1.26, warning, radius=.62)
slab(0, 3.68, 3.21, 1.49, warning, -.13)
for x in [-1.13, 1.13]:
    line([(x, .63), (x, -2.53)], .41, paper, .37)
save("Trash", -4)
for name, color in [("Help", blue), ("Alert", warning), ("Chosen", blue), ("Clear", slate)]:
    dot(0, 0, 4.38, color, depth=1.05)
    if name == "Chosen":
        line([(-2.45, .06), (-.71, -1.62), (2.5, 1.68)], .62, paper, 1.03)
    elif name == "Clear":
        for d in [1, -1]:
            line([(-1.55, d*1.55), (1.55, -d*1.55)], .62, paper, 1.03)
    else:
        path = [(0, 2.65), (0, -.41)]
        if name == "Help":
            path = arc((0, 1.21), 1.44, 170, -53) + [(0, -.44)]
        line(path, .59, paper, 1)
        dot(0, -2.24, .64, paper, 1.03)
    save(name)
ring(0, 0, 3.81, .56)
save("Choice", template=True)
line([(-2.73, .18), (-.86, -1.82), (3.18, 2.27)], .77, blue)
save("Check")
slab(-1.2, -.7, 5.6, 6.6, slate, radius=1)
slab(1.1, .75, 5.6, 6.6, blue, .87, 1)
for y in [1.51, .01]:
    slab(1.08, y, 3.54, .84, paper, 1.35, .4, depth=.4)
save("Copy", 4)
for side in (-1, 1):
    x = side * 2.17
    slab(x, -.1, 4.57, 7, blue, radius=.81)
    slab(x, .1, 3.49, 5.55, paper, .59, .47)
    for y, width in [(1.18, 2.21), (-.38, 1.55)]:
        slab(x - side * (2.21 - width) / 2, y, width, .7, slate, 1, .34, depth=.41)
save("Book")
slab(-1.57, 1.15, 5.68, 6.22, blue, radius=1)
line([(-3.64, .06), (-2.39, 3.21), (-1.14, .06)], .41, paper, .38)
line([(-3.24, .98), (-1.54, .98)], .36, paper, .38)
slab(1.81, -1.43, 5.35, 5.67, slate, 1, .97)
line([(.22, -.51), (3.4, -.51)], .39, paper, 1.43)
line([(1.81, .22), (1.81, -.51)], .37, paper, 1.43)
for d in [-1, 1]:
    line([(1.81 + d, -.65), (1.81 - d * 1.26, -3.24)], .37, paper, 1.43)
save("Translate")
slab(0, 0, 6.06, 9, slate, radius=1.24)
ring(0, 1.28, 1.17, .39, paper, .52)
slab(0, -.43, 3.84, 2.75, paper, .99, .66)
line([(0, -.12), (0, -.82)], .3, slate, 1.36)
line([(-.93, -3.52), (.93, -3.52)], .25, paper, .43)
save("PhoneLock", points=38)
slab(-.57, .48, 8.14, 6.91, slate, radius=1.15)
slab(-.57, .74, 6.91, 5.07, paper, .48, .67)
dot(.82, 1.95, .74, slate, .92, .44)
line([(-3.44, -.89), (-1.72, .93), (.09, -.96)], .54, slate, .99)
dot(2.04, -1.84, 2.58, warning, 1.66, .75)
line([(2.04, -.44), (2.04, -1.92)], .38, paper, 2.42)
dot(2.04, -3.19, .42, paper, 2.42)
save("PhotoError", points=38)
for r in [2.66, 4.96, 7.26]:
    line(arc((0, -3.56), r, 56, 124), .64)
dot(0, -3.56, .83, warning)
save("Offline", points=38)
for name, zoom in [("Search", None), ("ZoomIn", 1), ("ZoomOut", 0)]:
    ring(-.84, .84, 3.03, .53)
    line([(1.34, -1.34), (3.76, -3.76)], .68)
    if zoom is not None:
        line([(-2.04, .84), (.36, .84)], .37)
        if zoom:
            line([(-.84, -.36), (-.84, 2.04)], .37)
    save(name, points=24, template=True)
for d in [-1, 1]:
    line([(-2.67, 2.67*d), (2.67, -2.67*d)], .71)
save("Close", template=True)
for name, angle in [("Forward", 0), ("Back", 180), ("Up", 90), ("Down", -90)]:
    line([(-1.65, 3.28), (1.65, 0), (-1.65, -3.28)], .94)
    save(name, angle, 16, True)
line([(-2.87, -2.87), (2.8, 2.8)], .6)
line([(-1.83, 2.8), (2.8, 2.8)], .6)
line([(2.8, 2.8), (2.8, -1.83)], .6)
save("External", points=18, template=True)
tray = [(-3.47, .29)] + arc((-2.42, -2.66), 1.05, 180, 270)
tray += arc((2.42, -2.66), 1.05, 270, 360) + [(3.47, .29)]
line(tray, .54)
line([(0, -1.26), (0, 3.95)], .56)
line([(-2.05, 1.91), (0, 3.95), (2.05, 1.91)], .56)
save("Share", points=24, template=True)
for x in [-3.36, 0, 3.36]:
    dot(x, 0, 1.05, slate)
save("More", points=24, template=True)
for y in [-2.7, 0, 2.7]:
    dot(-3.46, y, .78, slate)
    line([(-1.23, y), (3.7, y)], .61)
save("List", points=20, template=True)
retry = arc((0, -.18), 3.5, -14, -334, 72)
x, y = retry[-1]
line(retry, .56)
line([(x - 2.92, y), (x, y), (x, y + 2.92)], .56)
save("Retry", template=True)

for muted in (False, True):
    body = slate if muted else blue
    slab(-3.14, 0, 2.46, 3.68, body, radius=.64, depth=1.4)
    shape("Horn", (0, 0, 0), [(-2.85, -1.55), (-.46, -3.61), (.24, -3.61),
                              (.24, 3.61), (-.46, 3.61), (-2.85, 1.55)], 1.3, .29, body, root)
    slab(-.09, 0, .95, 7.42, ink, .45, .47)
    if muted:
        for d in (-1, 1):
            line([(1.61, d * 1.38), (4.02, -d * 1.38)], .59, warning)
    else:
        for radius in (2.18, 4.08):
            line(arc((0, 0), radius, -41, 41), .54, ink)
    save("Muted" if muted else "Sound", points=24)

for deg in range(0, 181, 45):
    a = radians(deg)
    line([(r*cos(a), .59 + .87*r*sin(a)) for r in (3.76, 4.33)], .44, gold)
slab(0, -3.45, 2.51, 1.85, slate, radius=.83)
slab(0, -1.99, 3.09, 2.14, sun, radius=.7)
dot(0, .49, 2.93, gold, depth=.98)
dot(0, .49, 2.51, sun, .43, 1.12)
line([(-.96, .67), (0, -.35), (.96, .67)], .33, face, 1.52)
line([(0, -.35), (0, -2.39)], .33, face, 1.52)
slab(0, -2.89, 3.36, 1.08, ink, 1.59, .53)
save("Hint", -9)
