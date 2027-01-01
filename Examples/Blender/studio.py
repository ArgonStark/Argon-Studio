"""Generate an editable, silent product-film set for Argon Studio.

Run inside Blender in background mode with a JSON settings file and destination.
The only scene modified is the temporary factory file created by the CLI.
"""
import json
from math import cos, pi, sin
from pathlib import Path
import sys

import bpy
from mathutils import Vector

config_path, destination = sys.argv[sys.argv.index("--") + 1:]
spec = json.loads(Path(config_path).read_text(encoding="utf-8"))
width, height = int(spec["width"]), int(spec["height"])
fps, seconds = int(spec["fps"]), float(spec["seconds"])
assert 64 <= width <= 8192 and 64 <= height <= 8192 and 0.25 <= seconds <= 120
assert fps in (24, 25, 30, 50, 60)
hue = str(spec.get("accent", "#84edc6")).lstrip("#")
assert len(hue) == 6
color = tuple((int(hue[i:i+2], 16) / 255) ** 2.2 for i in (0, 2, 4))
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.samples = min(256, max(1, int(spec.get("samples", 12))))
scene.cycles.use_denoising = True
scene.cycles.max_bounces = 4
scene.render.resolution_x = width
scene.render.resolution_y = height
scene.render.resolution_percentage = 100
scene.render.fps = fps
scene.frame_start = 1
scene.frame_end = round(seconds*fps)
scene.render.image_settings.file_format = "PNG"
scene.render.film_transparent = False
scene.render.filepath = "//frames/frame-"
scene.world = bpy.data.worlds.new("Studio reflections")
if bpy.app.version < (5,0):
    scene.world.use_nodes = True
world_light = scene.world.node_tree.nodes.get("Background")
world_light.inputs["Color"].default_value = (0.04, 0.06, 0.12, 1)
world_light.inputs["Strength"].default_value = 0.22

def material(name, rgb, metal=0, roughness=0.3):
    mat = bpy.data.materials.new(name)
    if bpy.app.version < (5,0):
        mat.use_nodes = True
    node = mat.node_tree.nodes.get("Principled BSDF")
    node.inputs["Base Color"].default_value = (*rgb, 1)
    node.inputs["Metallic"].default_value = metal
    node.inputs["Roughness"].default_value = roughness
    return mat

def finish(name, mat, bevel=0):
    ob = bpy.context.object
    ob.name = name
    ob.data.materials.append(mat)
    if bevel:
        modifier = ob.modifiers.new(name="Machined edge", type="BEVEL")
        modifier.width = bevel
        modifier.segments = 5
        modifier.harden_normals = True
    return ob

def aim(ob, target):
    ob.rotation_euler = (Vector(target)-ob.location).to_track_quat("-Z", "Y").to_euler()

def light(name, pos, target, rgb, energy, size, height):
    bpy.ops.object.light_add(type="AREA", location=pos)
    ob = bpy.context.object
    ob.name = name
    ob.data.color = rgb
    ob.data.energy = energy
    ob.data.shape = "RECTANGLE"
    ob.data.size, ob.data.size_y = size, height
    aim(ob, target)
    return ob

ink = material("Midnight glaze", (0.009, 0.020, 0.043), 0.61, 0.23)
stone = material("Basalt", (0.022, 0.031, 0.043), 0.15, 0.42)
mint = material("Anodized color", color, 0.62, 0.21)
brass = material("Satin copper", (0.64, 0.28, 0.104), 0.86, 0.22)
pearl = material("Porcelain", (0.83, 0.92, 0.95), 0.06, 0.20)

# A continuous curved studio wall, three textured steps, and a floating product.
profile = [(-24, 0), (4, 0)] + [
    (4+3*sin(i*pi/48), 3-3*cos(i*pi/48)) for i in range(1,25)
] + [(7, 14)]
verts = [(x,y,z) for y,z in profile for x in (-23,23)]
faces = [(2*i,2*i+1,2*i+3,2*i+2) for i in range(len(profile)-1)]
mesh = bpy.data.meshes.new("Cyclorama")
mesh.from_pydata(verts, [], faces)
mesh.materials.append(stone)
for poly in mesh.polygons:
    poly.use_smooth = True
back = bpy.data.objects.new("Seamless studio wall", mesh)
scene.collection.objects.link(back)
for r,z,d,m in [(2.4,0.05,0.10,stone),(1.92,0.17,0.14,ink),
                (1.84,0.25,0.024,brass),(1.84,0.36,0.20,stone)]:
    bpy.ops.mesh.primitive_cylinder_add(vertices=128, radius=r, depth=d, location=(0,0,z))
    finish("Turntable",m,min(d*0.24,0.055))

center = Vector((0,0,2.12))
rings=[]
for i,r in enumerate([1.48,1.23,1.03]):
    bpy.ops.mesh.primitive_torus_add(major_radius=r, minor_radius=[0.067,0.035,0.046][i],
                                    major_segments=144,minor_segments=24,location=center)
    ring=finish("Gimbal "+str(i+1), [mint,brass,pearl][i])
    bpy.ops.object.shade_smooth()
    rings.append(ring)
bpy.ops.mesh.primitive_uv_sphere_add(segments=72, ring_count=40, radius=0.76, location=center)
stone_core=finish("Ceramic core",ink)
bpy.ops.object.shade_smooth()
marks=[]
for i in range(3):
    x=(i-1)*0.209
    z=(i-1)*0.055
    bpy.ops.mesh.primitive_cube_add(size=1,location=(x,-0.74,z))
    bar=bpy.context.object
    bar.dimensions=(0.113,0.13,0.78-i*0.131)
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    bar.rotation_euler[1]=0.43
    bar.parent=stone_core
    marks.append(finish("Inlaid mark",mint,0.028))
bpy.ops.mesh.primitive_uv_sphere_add(segments=48,ring_count=24,radius=0.139)
satellite=finish("Counterweight",brass)
bpy.ops.object.shade_smooth()
bpy.ops.object.camera_add(location=(0,-10,3.6))
cam=bpy.context.object
cam.name="Studio track"
cam.data.lens=52
cam.data.sensor_width=36
scene.camera=cam
target=Vector((0,0,1.88))
light("Key",(-4,-4,6),center,(0.87,0.96,1),760,3.8,1.4)
light("Fill",(4,-1,4.6),center,(0.50,0.79,1),440,0.65,4.5)
light("Back edge",(-1,2,4.6),center,(1,0.53,0.29),590,2.8,1.1)
light("Wall wash",(0,2,1.5),(0,6,1.65),color,410,3.2,2.0)
light("Front strip",(1.8,-5,1.3),center,(1,0.96,0.88),130,0.32,2.6)

# Key every frame so changes to a Blender version's interpolation defaults
# do not affect the shot or the seam at the next revolution.
for n in range(scene.frame_end+1):
    frame=n+1
    a=2*pi*n/scene.frame_end
    h=0.075*sin(a)
    for i,ring in enumerate(rings):
        ring.location.z=center.z+h
        ring.rotation_euler=(pi/2+0.31*sin(a+i),0.18*cos(a+i),[0.58,-0.57,0.15][i]+0.48*sin(a+i*1.6))
        ring.keyframe_insert(data_path="rotation_euler",frame=frame)
        ring.keyframe_insert(data_path="location",frame=frame)
    satellite.location=rings[0].rotation_euler.to_matrix() @ Vector((1.48*cos(a),1.48*sin(a),0))+rings[0].location
    satellite.keyframe_insert(data_path="location",frame=frame)
    stone_core.location.z=center.z+h
    stone_core.rotation_euler[2]=0.24*sin(a+0.3)
    stone_core.keyframe_insert(data_path="rotation_euler",frame=frame)
    stone_core.keyframe_insert(data_path="location",frame=frame)
    radius=(9.3 if width>=height else 10.1*height/width)+0.54*cos(a)
    if width>=height:
        radius*=max(1.0, (width/height)*0.78)
    theta=0.42*sin(a)
    cam.location=(radius*sin(theta),-radius*cos(theta),3.63+0.67*cos(a))
    aim(cam,target)
    cam.keyframe_insert(data_path="location",frame=frame)
    cam.keyframe_insert(data_path="rotation_euler",frame=frame)
scene.frame_set(1)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(Path(destination).resolve()))
