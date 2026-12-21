import bpy, json, math
from pathlib import Path
bpy.ops.wm.read_factory_settings(use_empty=True)
seen=set()
for name,rows in json.loads(Path('.local/annex.json').read_text()).items():
    family=name.rsplit(' ',1)[0]
    if family.startswith('Lift'): family='Lift'
    if family in seen or family in ('Shell','Return','Dado','Archive shell','Track','Runway','Patrol','Staff marker','Shot marker','Atrium shell') or family[:1].isdigit(): continue
    seen.add(family)
    coll=bpy.data.collections.new(family)
    bpy.context.scene.collection.children.link(coll)
    coll.asset_mark()
    for x,y,z,w,h,d,c,m,s,r,*metadata in rows:
        if m=='Cylinder': bpy.ops.mesh.primitive_cylinder_add(vertices=24,radius=w/2,depth=h)
        else: bpy.ops.mesh.primitive_cube_add(size=1)
        obj=bpy.context.object
        obj.name=s or m
        obj.dimensions=(w,d,h)
        bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
        obj.location=(x,-z,y)
        obj.rotation_euler.z=math.radians(r)
        for old in list(obj.users_collection): old.objects.unlink(obj)
        coll.objects.link(obj)
        mat=bpy.data.materials.get(c) or bpy.data.materials.new(c)
        mat.diffuse_color=[(v/255)**2.2 for v in bytes.fromhex(c)]+[1]
        obj.data.materials.append(mat)
        mod=obj.modifiers.new('Edge catch','BEVEL')
        mod.width=min(.04,min(w,d,h)/5)
        mod.segments=2
    coll.instance_offset=coll.objects[0].location.copy()
# Preserve the anonymous Cube generation separately from its in-game proxy.
bpy.ops.import_scene.gltf(filepath=str(Path("src/art/Receiver.glb").resolve()))
source=bpy.data.collections.new("Receiver - Cube")
bpy.context.scene.collection.children.link(source)
source.asset_mark()
for obj in list(bpy.context.selected_objects):
    if obj.type!="MESH":
        continue
    for old in list(obj.users_collection):
        old.objects.unlink(obj)
    source.objects.link(obj)
    obj.name="Receiver - Cube"
    obj.data.materials.clear()
    obj.data.materials.append(bpy.data.materials["A33826"])
    mod=obj.modifiers.new("Preview LOD","DECIMATE")
    mod.ratio=.08
bpy.context.view_layer.update()
assert len(source.objects)>0
import mathutils
for i,c in enumerate(sorted(bpy.data.collections,key=lambda c:c.name)):
    low=[min((o.matrix_world @ mathutils.Vector(v))[k] for o in c.objects for v in o.bound_box) for k in range(3)]
    high=[max((o.matrix_world @ mathutils.Vector(v))[k] for o in c.objects for v in o.bound_box) for k in range(3)]
    center=mathutils.Vector(((low[0]+high[0])/2,(low[1]+high[1])/2,low[2]))
    offset=mathutils.Vector(((i%5)*26,(i//5)*22,0))
    for o in c.objects:
        o.location+=offset-center
    c.instance_offset=offset
    c.asset_data.description="AFTERSHIFT / Annex 06 / "+c.name+" / stud scale"
bpy.context.view_layer.update()
bpy.ops.object.select_all(action='DESELECT')
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(Path('src/art/Annex.blend').resolve()))
print(len(bpy.data.collections))
