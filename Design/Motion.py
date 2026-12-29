import bpy
from math import cos, radians, sin, pi
from pathlib import Path
import os


def ramp(frame, first, last):
    fraction = max(0, min(1, (frame - first) / (last - first)))
    return fraction * fraction * (3 - 2 * fraction)


def arc(frame, first, last):
    if first < frame < last:
        return sin(pi * (frame - first) / (last - first)) ** 2
    return 0


source = Path(__file__).resolve().parent
out = Path(os.environ.get("ICON_OUTPUT", source / "frames")).resolve()
out.mkdir(exist_ok=True, parents=True)
bpy.ops.wm.open_mainfile(filepath=str(source / "Hitokoto.blend"))
scene = bpy.context.scene
scene.objects["Ground"].hide_render = True
scene.render.film_transparent = True
scene.render.image_settings.color_mode = 'RGBA'
scene.render.resolution_x = scene.render.resolution_y = 384
scene.camera.data.ortho_scale = 12.0
scene.cycles.samples = int(os.environ.get("ICON_SAMPLES", 24))
card = scene.objects["Laughing photo"]
sun = scene.objects["Sun"]
smile = scene.objects["Smile"].data.splines[0]
base = [pt.co.copy() for pt in smile.points]
home = card.location.copy()
angles = card.rotation_euler.copy()
start = sun.location.copy()
rays = []
for direction in [22, 51, 80]:
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16)
    obj = bpy.context.object
    obj.name = "Laugh ray"
    obj.data.materials.append(sun.data.materials[0])
    obj.rotation_euler.z = radians(direction)
    rays.append(obj)

for frame in range(30):
    arrival = 1 - (1 - min(frame / 9, 1)) ** 3
    laugh = arc(frame, 5, 17)
    settle = arc(frame, 14, 24)
    card.location = home
    card.location.y += -1.05 * (1 - arrival) + .43 * laugh - .13 * settle
    card.rotation_euler = angles
    card.rotation_euler.z += radians(-27 * (1 - arrival) + 6 * laugh - 3 * settle)
    card.rotation_euler.y += radians(46 * (1 - arrival) - 10 * laugh + 4 * settle)
    card.rotation_euler.x += radians(-22 * (1 - arrival) + 6 * settle)
    card.scale = (.66 + .34 * arrival + .03 * laugh,) * 3

    landing = 1 - ramp(frame, 2, 10)
    sun.location = start
    sun.location.x += 1.0 * landing
    sun.location.y += 2.1 * landing + .28 * arc(frame, 10, 17)
    sun.location.z += 1.4 * landing
    sun.scale = (.665 * (1 + .15 * laugh), .665 * (1 - .12 * laugh), .202)
    for i, (pt, pt0) in enumerate(zip(smile.points, base)):
        pt.co = pt0
        pt.co.y += (.55 * (1 - ramp(frame, 5, 12)) - .13 * laugh + .05 * settle) * sin(i * pi / (len(base) - 1))

    for i, ray in enumerate(rays):
        age = frame - i
        strength = arc(age, 8, 20)
        ray.hide_render = strength < .01
        distance = 1.0 + 1.0 * ramp(age, 8, 20)
        angle = ray.rotation_euler.z
        ray.location = (3.0 + distance * cos(angle), 3.45 + distance * sin(angle), 1.5)
        ray.scale = (.60 * strength, .15 * strength ** .5, .12)
    scene.render.filepath = str(out / f"{frame:02}.png")
    bpy.ops.render.render(write_still=True)
