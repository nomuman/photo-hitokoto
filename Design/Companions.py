import bpy
from pathlib import Path
import os

directory = Path(__file__).resolve().parent
output = Path(os.environ.get("ICON_OUTPUT", Path.cwd())).resolve()
output.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.open_mainfile(filepath=str(directory / 'Companions.blend'))
scene = bpy.context.scene
scene.render.use_stamp_filename = False
scene.render.resolution_x = 520
scene.render.resolution_y = 520
scene.render.threads = 3
scene.cycles.samples = 36
scene.render.film_transparent = True
scene.render.image_settings.color_mode = 'RGBA'
bpy.data.objects["Backdrop"].hide_render = True
scene.camera.data.ortho_scale = 8.7
scene.render.filepath = str(output / 'Print.png')
bpy.ops.render.render(write_still=True)
for name in ("Print edge", "Image", "Speech bubble"):
    bpy.data.objects[name].hide_render = True
for obj in bpy.data.objects:
    if obj.name.startswith("Dot"):
        obj.hide_render = True
scene.camera.data.ortho_scale = 5.75
bpy.data.objects["Instant print"].location = (.24,-.14,.33)
scene.render.filepath = str(output / 'Chick.png')
bpy.ops.render.render(write_still=True)
