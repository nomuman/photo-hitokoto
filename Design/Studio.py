import bpy
from mathutils import Vector
from math import cos, sin, radians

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
    bpy.context.scene.collection.objects.link(obj)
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
    bpy.context.scene.collection.objects.link(obj)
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
    bpy.context.scene.collection.objects.link(obj)
