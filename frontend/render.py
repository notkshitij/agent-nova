import bpy as b, math, os
from mathutils import Vector
b.ops.wm.read_factory_settings(use_empty=True)
s=b.context.scene
s.render.engine='CYCLES'
s.view_settings.view_transform='Khronos PBR Neutral'
s.cycles.samples=12
s.cycles.use_denoising=True
s.render.resolution_x=2000
s.render.resolution_y=900
s.render.resolution_percentage=100
s.render.filepath=os.path.abspath('keys.jpg')
s.render.image_settings.file_format='JPEG'
s.render.image_settings.quality=94
s.world=b.data.worlds.new('sky')
s.world.color=(.72,.61,.64)
def mat(rgb):
 m=b.data.materials.new('m');m.use_nodes=True;m.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value=(*rgb,1);m.diffuse_color=(*rgb,1);m.roughness=.32;return m
white=mat((1,.81,.74));nova=mat((1,.103,.055));dark=mat((.029,.009,.039));lilac=mat((.48,.32,1));mint=mat((.16,.78,.66))
def box(x,y,z,w,h,d,r,m):
 b.ops.mesh.primitive_cube_add(location=(x,y,z))
 o=b.context.object;o.dimensions=(w,h,d);b.ops.object.transform_apply(location=False,rotation=False,scale=True)
 mod=o.modifiers.new('round','BEVEL');mod.width=r;mod.segments=10
 o.modifiers.new('normals','WEIGHTED_NORMAL');o.data.materials.append(m)
def label(x,y,z,l):
 b.ops.object.text_add(location=(x,y,z));o=b.context.object;o.data.body=l;o.data.align_x='CENTER';o.data.align_y='CENTER';o.data.size=.54;o.data.extrude=.003;o.data.materials.append(dark)
box(0,0,-.4,30,30,.8,.1,white)
peach=mat((1,.32,.2))
for j,row in enumerate(['1234567890','QWERTYUIOP','ASDFGHJKL;','ZXCVBNM,./','0123456789']):
 for i,c in enumerate(row):
  x=(i-4.5)*2.1;y=(2-j)*2.1
  if i in (4,5) and j in (1,2):continue
  m={(3,1):lilac,(6,2):mint,(2,3):peach,(7,0):peach}.get((i,j),white)
  box(x,y,.48,2,2,1.05,.23,m)
  if m==lilac:
   for n,h in enumerate([.28,.65,1,.54,.32]):box(x+(n-2)*.21,y,1.01,.12,h,.07,.034,dark)
  else:label(x,y,1.008,'✦' if False else ('+' if m==mint else c))
box(0,1.05,.72,4.1,4.1,1.55,.48,nova)
box(0,1.05,1.222,3.18,2.02,.8,.398,dark)
for x in (-.61,.61):box(x,1.05,1.57,.32,.86,.27,.134,white)
b.ops.object.light_add(type='AREA',location=(-5,4,9));o=b.context.object;o.data.energy=1450;o.data.shape='DISK';o.data.size=5
b.ops.object.light_add(type='AREA',location=(6,0,6));o=b.context.object;o.data.energy=490;o.data.size=4
target=Vector((0,1,0));b.ops.object.camera_add(location=(4,-11,15));cam=b.context.object;cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='ORTHO';cam.data.ortho_scale=14;s.camera=cam
b.ops.render.render(write_still=True)
