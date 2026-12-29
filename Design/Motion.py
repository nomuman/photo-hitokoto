import bpy
from math import radians, sin, pi
from pathlib import Path
import os

source = Path(__file__).resolve().parent
out = Path(os.environ.get("ICON_OUTPUT", source / "frames")).resolve()
out.mkdir(exist_ok=True, parents=True)
bpy.ops.wm.open_mainfile(filepath=str(source / "Hitokoto.blend"))
scene = bpy.context.scene
card = scene.objects["Laughing photo"]
sun = scene.objects["Sun"]
smile = scene.objects["Smile"].data.splines[0]
base = [pt.co.copy() for pt in smile.points]
home = card.location.copy()
angles = card.rotation_euler.copy()
start = sun.location.copy()
scene.render.resolution_x = scene.render.resolution_y = 320
scene.cycles.samples = int(os.environ.get("ICON_SAMPLES", 24))
for frame in range(20):
    t = frame / 19
    bounce = sin(2*pi*t) * (1-t) ** 1.5
    lift = sin(pi * t) ** 2
    spring = sin(pi * min(t * 1.48, 1)) ** 2
    card.location = home
    card.location.y += .46 * spring - .20 * lift
    card.rotation_euler = angles
    card.rotation_euler.z += radians(9 * bounce - 3.5 * lift)
    card.rotation_euler.y += radians(10 * bounce)
    card.scale = (1-.08*(1-t)**4 + .038*spring - .016*lift,) * 3
    sun.location = start
    sun.location.y += .22 * sin(pi * min(1, t * 1.8))**2 - .10 * lift
    for i, (pt, pt0) in enumerate(zip(smile.points,base)):
        pt.co = pt0
        pt.co.y += (.42 * (1-t)**5 - .16 * spring + .08 * lift) * sin(i*pi/(len(base)-1))
    scene.render.filepath = str(out / f"{frame:02}.png")
    bpy.ops.render.render(write_still=True)
