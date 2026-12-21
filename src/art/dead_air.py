"""Blender 5.2 background build. Local assets only. Units are studs, +Z up."""
import sys, math, json
from pathlib import Path
import bpy, bmesh
from mathutils import Vector
here=Path(__file__).resolve().parent
sys.path.insert(0,str(here))
import bake_hero

bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
scene.unit_settings.scale_length=.28
colors=dict(bone='D6CFB5',paint='728882',brushed='ACB8AF',bakelite='202827',glass='0A2121',
            felt='214746',walnut='754832',tube='9DE6C8',coated='214958',record='FF4321',
            iron='374641',rust='945231',ochre='C29553',paper='EAE3C5',wine='6B2221')
mats={}
for name,h in colors.items():
    m=bpy.data.materials.new(name)
    if not m.use_nodes: m.use_nodes=True
    bs=m.node_tree.nodes.get('Principled BSDF')
    m.diffuse_color=tuple((v/255)**2.2 for v in bytes.fromhex(h))+(1,)
    bs.inputs['Base Color'].default_value=m.diffuse_color
    bs.inputs['Metallic'].default_value={'brushed':.85,'iron':.62,'paint':.28}.get(name,0)
    bs.inputs['Roughness'].default_value={'brushed':.26,'glass':.12,'bakelite':.31}.get(name,.52)
    if name in ('tube','record'):
        bs.inputs['Emission Color'].default_value=m.diffuse_color
        bs.inputs['Emission Strength'].default_value=2
    mats[name]=m

kits={}
groups={}
def kit(name,offset):
    global group,origin
    group=bpy.data.collections.new(name)
    scene.collection.children.link(group)
    origin=Vector(offset)
    groups[name]=group
    kits[name]=[]
def piece(mat,x,y,z,w,d,h,b=.018,axis=''):
    # Native parts use the same pivot, axis and dimensions as Blender's base cage.
    kits[group.name].append([mat,x,z,y,w,h,d,axis])
    loc=origin+Vector((x,y,z))
    if axis:
        length={'Y':d,'X':w,'Z':h}[axis]
        bpy.ops.mesh.primitive_cylinder_add(vertices=20,radius=(d if axis=='X' else w)/2,depth=length,
            location=loc,rotation={'X':(0,math.pi/2,0),'Y':(math.pi/2,0,0),'Z':(0,0,0)}[axis])
    else:
        bpy.ops.mesh.primitive_cube_add(size=1,location=loc)
        bpy.context.object.dimensions=(w,d,h)
        bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    ob=bpy.context.object
    for c in list(ob.users_collection): c.objects.unlink(ob)
    group.objects.link(ob)
    ob.name=group.name+'_'+mat
    ob.data.materials.append(mats[mat])
    if b:
        bevel=ob.modifiers.new('Pressed edge','BEVEL')
        bevel.width=min(b,min(w,h,d)*.25)
        bevel.segments=2 if b>.048 else 1
        ob.modifiers.new('Plane normals','WEIGHTED_NORMAL')
P=piece
def base(x=0):
    P('bakelite',x,0,-3.16,2.42,1.45,.28)
    P('paint',x,0,-1.6,2.62,1.55,2.89,.06)
    P('bakelite',x,-.775,-1.58,.042,.023,2.75,0)
    for i in [-1,1]:
        P('brushed',x+i*.24,-.818,-.77,.065,.111,.58)
    P('walnut',x,0,-.12,2.98,1.85,.21,.06)
    P('brushed',x,0,-.007,2.96,1.83,.04)
kit('Brew',(-24.5,-1.55,4.5))
base()
P('bakelite',0,0,.1,2.24,1.47,.19,.06)
P('coated',0,.43,1.19,2.04,.59,2.11,.07)
P('brushed',-.32,0,1.97,1.35,1.35,1.49,.045,'Z')
P('bakelite',-.32,0,2.73,1.48,1.48,.16,.03,'Z')
P('bakelite',-.32,0,2.86,.39,.39,.16,.02,'Z')
P('brushed',-.32,-.18,1.12,.23,.23,.27,.01,'Z')
P('bakelite',-.32,-.37,1.2,.13,.52,.11)
P('paint',.741,-.1,1.27,.58,.88,2.17,.073)
P('glass',.74,-.55,1.82,.41,.038,.62)
P('record',.74,-.58,1.95,.18,.034,.074,0)
P('bakelite',.74,-.58,1.21,.24,.12,.24,.01,'Y')
for i in range(5): P('brushed',-.32,-.58+.14*i,.214,1.35,.045,.045,0)
# The carried cup is now a server assembly.
# Complementary enamel oven on the adjoining base unit.
base(3.02)
P('bone',3.02,0,.81,2.78,1.56,1.56,.074)
P('bakelite',3.02,-.793,.81,2.61,.071,1.37,.036)
P('glass',2.71,-.841,.81,1.78,.043,1.09)
P('brushed',3.71,-.916,.81,.097,.18,1.06)
for z in (.51,1.05):
    P('brushed',4.058,-.9,z,.294,.164,.294,.014,'Y')
    P('bakelite',4.058,-.992,z+.062,.027,.025,.117,0)
for i in range(6): P('paint',2.71,-.866,.57+i*.094,1.58,.009,.013,0)
kit('Printer',(-9.45,11,4.4))
base()
P('bone',0,.03,.46,2.72,1.61,.91,.09)
P('bakelite',0,-.81,.39,2.27,.13,.41)
P('paint',0,-.89,.375,2.14,.085,.32)
P('bakelite',0,-.942,.421,.66,.03,.092,0)
P('felt',0,.29,1,2.54,.97,.46)
P('bone',0,.02,1.394,2.7,1.62,.41,.066)
P('bone',0,.03,1.69,2.49,1.41,.14,.06)
P('glass',-.72,-.8,1.394,.98,.035,.225)
P('tube',-.78,-.825,1.395,.64,.025,.04,0)
for i in range(6): P('record' if i==5 else 'paint',.05+i*.204,-.819,1.38,.14,.09,.11,.01)
P('iron',0,-.68,.949,1.76,1.34,.04,0)  # live printout feeds across this tray
kit('Bin',(-9.45,29,4.4))
P('bakelite',0,0,-3.15,2.38,1.33,.3)
P('coated',0,0,-1.47,2.64,1.54,3.14,.089)
P('bakelite',0,-.766,-1.41,2.23,.105,2.52,.03)
P('paint',0,-.824,-1.41,2.14,.054,2.41)
P('glass',0,-.858,-1.76,.43,.042,1.27)
P('brushed',0,-.9,-.52,.85,.115,.095)
P('bone',0,0,.31,2.85,1.72,.61,.085)
P('bakelite',0,-.06,.615,2.15,.216,.032)
P('record',1,-.873,.31,.136,.039,.136,.012,'Y')
P('bone',-.13,-.06,1.05,1.39,.027,.86,0)
for i in range(7): P('bakelite',-1+i*.148,-.869,.305,.068,.035,.24,0)
bpy.context.view_layer.update()
# Local origins keep collision, native kits and detailed meshes on one socket.
for key, point in [('Brew',(-24.5,-1.55,4.5)), ('Printer',(-9.45,11,4.4)), ('Bin',(-9.45,29,4.4))]:
    bake_hero.export(key, groups[key], Vector(point))
# Movable and repeated assemblies stay as native instances to share the mesh budget.
kit('Archive',(-26,37,5.45))
P('walnut',0,0,0,6,1.51,8.5)
for j in range(5):
    z=-3.18+j*1.57
    P('bakelite',0,-.756,z,5.65,.05,1.43)
    for i in range(9):
        x=-2.45+i*.607
        P(['bone','paint','brushed','ochre','felt'][(i*j+j+i)%5],x,-.81,z,.537,.12,1.31)
        P('paper',x,-.879,z+.23,.331,.027,.32,0)
        P('iron',x,-.902,z-.31,.145,.038,.145,0,'Y')
P('brushed',2.9,-.86,0,.071,.19,2.3)
kit('Terminal',(0,0,0))
base()
P('iron',0,0,.74,2.64,1.58,1.48,.08)
P('bone',0,-.77,.8,2.51,.182,1.25,.065)
P('glass',-.285,-.882,.811,1.64,.099,.94,.08)
for i in range(2): P('bakelite',.942,-.94,.625+.46*i,.28,.178,.28,.015,'Y')
P('tube',.934,-.891,1.318,.22,.06,.055)
for i in range(6): P('bakelite',-1.01+i*.162,-.803,.09,.079,.08,.095)
kit('Relay',(4,0,0))
P('bakelite',0,0,-1.02,2.62,1.44,4.56)
P('paint',0,0,1.29,2.72,1.6,.12)
for i in range(4):
    z=.77-i*1.01
    P('iron',0,-.751,z,2.42,.13,.939)
    P('glass',-.37,-.841,z,1.41,.076,.57)
    for j in range(3): P(['tube','ochre','brushed'][j],.55+.22*j,-.849,z+.09,.092,.072,.092,0,'Y')
    P('brushed',.78,-.902,z-.194,.618,.17,.075)
P('rust',0,-.755,-2.95,2.49,.105,.16)
kit('Vault',(0,-18,-17))
P('iron',0,0,0,11.95,.65,11.89)
for sign in [-1,1]:
    P('paint',sign*2.84,-.346,0,5.58,.09,11.64)
    for i in range(7): P('iron',sign*5.37,-.465,-4.8+1.6*i,.267,.16,.267,0,'Y')
    for z in (-4.22,4.22): P('rust',sign*2.92,-.437,z,5.74,.14,.24)
for mat,r,y in [('iron',3.24,-.49),('brushed',2.91,-.59),('bakelite',2.64,-.69),('paint',2.31,-.79)]:
    P(mat,0,y,0,r,.19,r,.015,'Y')
for j in range(8): P('brushed',math.sin(j*.7854)*.93,-.904,math.cos(j*.7854)*.93,.149,.103,.149,0,'Y')
kit('Outfall',(72,0,-23))
for sign in [-1,1]:
    P('iron',4.57*sign,0,4,.42,.33,7.8)
    P('rust',4.14*sign,0,4.65,.66,8,.66,.03,'Y')
    P('iron',4.14*sign,0,4.65,.87,.39,.87,.03,'Y')
    P('brushed',4.18*sign,0,6.25,.195,8,.195,0,'Y')
    P('iron',4.16*sign,0,.53,1.24,8,.58)
    P('iron',3.45*sign,0,.4,.15,8,.13)
P('iron',0,0,7.48,8.97,.35,.44)
P('glass',0,0,.259,6.73,8,.045,0)
# Meridian MD-5 dictation deck, smoked reel covers and a low brass desk light.
kit('Dictation',(12,0,0))
P('walnut',0,0,.23,3.4,1.94,.46,.09)
P('brushed',0,0,.464,3.22,1.8,.05)
P('bakelite',0,-.64,.52,3.04,.43,.1)
for side in [-1,1]:
    x=side*.75
    for mat,r,z in [('bakelite',1.22,.51),('paint',1.11,.57),('glass',.96,.62),('brushed',.32,.67)]:
        P(mat,x,.22,z,r,r,.085,.012,'Z')
    for j in range(3):
        a=math.tau*j/3
        P('paint',x+.32*math.sin(a),.22+.32*math.cos(a),.669,.21,.21,.03,.006,'Z')
for i in range(6):
    P('record' if i==0 else 'bone',-.99+.314*i,-.63,.616,.26,.31,.124)
for i in range(9): P('bakelite',1.08+i*.051,-.69,.623,.022,.18,.013,0)
P('tube',.88,-.65,.598,.13,.12,.07)
kit('TaskLamp',(8,0,0))
P('bakelite',0,0,.085,1.18,1.18,.17,.04,'Z')
P('brushed',0,0,1.02,.11,.11,1.88,.012,'Z')
P('brushed',0,-.31,1.96,.13,.68,.13,.012,'Y')
P('coated',0,-.65,1.84,2.38,.78,.59,.14)
P('tube',0,-.65,1.53,2.2,.63,.045)
for key in ('TaskLamp','Dictation'):
    bpy.context.view_layer.update()
    bake_hero.export(key, groups[key], Vector((8 if key == "TaskLamp" else 12,0,0)))
kit('Conduit',(72,0,1))
for sign in [-1,1]:
    P('iron',2.136*sign,0,3.67,.202,.24,7.1)
    P('rust',1.888*sign,0,6.25,.275,8,.275,0,'Y')
P('iron',0,0,7.139,4.34,.246,.292)
for i in range(6): P('iron',0,-3+i*1.334,.26,4.46,.052,.052,0)
# Side chair, tubular cantilever frame, seat and upholstered back. Front is -Y.
kit('Visitor',(16,0,0))
for s in (-1,1):
    x=s*.97
    P('brushed',x,0,.105,.16,2.24,.16,.02,'Y')
    P('brushed',x,-1,1.12,.16,.16,2.12,.02,'Z')
    P('brushed',x,0,1.83,.16,2.16,.16,.02,'Y')
    P('brushed',x,1.01,2.78,.14,.14,2.03,.02,'Z')
    P('walnut',x,0,2.77,.23,2.14,.145,.045)
    P('brushed',x,-1,2.4,.13,.13,.65,.01,'Z')
P('iron',0,0,1.84,1.89,1.97,.14)
P('felt',0,0,2.035,1.88,2,.32,.11)
P('felt',0,1,3.32,2.14,.34,1.52,.11)
P('walnut',0,1.19,3.32,2.1,.08,1.47)
kit('InTray',(20,0,0))
for h in (.05,.46):
    P('iron',0,0,h,1.34,1.62,.06)
    P('paper',0,.03,h+.102,1.22,1.49,.142)
    P('ochre',.24,-.72,h+.18,.34,.16,.025)
for s in (-1,1):
    P('brushed',s*.642,.22,.315,.055,1.18,.61)
kit('Sorter',(30,0,0))
P('iron',0,0,.23,8.4,2.15,.46)
P('paint',0,0,1.74,8.72,2.36,2.64,.06)
P('walnut',0,0,3.14,9,2.62,.24,.064)
P('iron',0,.46,4.72,8.7,1.64,2.95)
P('bone',0,-.4,4.71,8.7,.09,.13)
for x in [-4.32,-2.16,0,2.16,4.32]:
    P('bone',x,-.405,4.72,.07,.105,2.96)
    P('bakelite',x,-1.186,1.7,.032,.018,2.48,0)
for i,x in enumerate([-3.24,-1.08,1.08,3.24]):
    P('brushed',x,-1.218,2.55,.96,.136,.112)
    for j in (0,1):
        h=.12+((3*i+j)%5)*.083
        P('paper',x,.12,3.28+1.5*j+h/2,1.57,1.31,h)
        P('ochre' if (i+j)%3 else 'wine',x-.4,-.55,3.28+1.5*j+h,.55,.15,.03)
P('walnut',0,.45,6.23,9,1.98,.1)
kit('RecallDeck',(42,0,0))
P('iron',0,0,.23,6.38,2.64,.46)
P('paint',0,0,1.77,6.99,3,2.68)
P('walnut',0,0,3.17,7.25,3.28,.16)
P('brushed',0,0,3.315,7.29,3.3,.13)
P('bone',0,.25,4.48,3.11,2,2.21,.13)
P('bakelite',0,-.77,4.48,2.86,.106,1.76)
P('iron',0,-1.18,3.46,2.94,.72,.16)
P('bone',0,-1.19,3.563,2.69,.51,.065)
P('bakelite',1.96,-1.502,1.91,.042,.04,2.34)
P('brushed',2.72,-1.567,2.59,.86,.118,.14)
P('ochre',-2.6,-1.542,2.49,.92,.092,.33)
kit('Register',(50,0,0))
P('walnut',0,0,0,6.5,.2,3.55)
P('felt',0,-.12,0,6.25,.07,3.32)
for i,x in enumerate([-2.23,-.78,.72,2.22]):
    P('paper',x,-.185,.18-(i%2)*.52,1.24,.03,1.78,0)
    P('wine' if i==2 else 'paint',x,-.212,.72-(i%2)*.52,.94,.025,.16,0)
    for j in range(3):
        P('paint',x,-.207,.36-(i%2)*.52-.19*j,.91-.125*j,.02,.034,0)
    P('ochre',x,-.24,.94-(i%2)*.52,.096,.08,.096,.01,'Y')
# Validate modifier output, closed solids, area and budget before baking.
graph=bpy.context.evaluated_depsgraph_get()
for name,c in groups.items():
    tris=0
    for ob in c.objects:
        evaluated=ob.evaluated_get(graph)
        mesh=evaluated.to_mesh()
        bm=bmesh.new()
        bm.from_mesh(mesh)
        assert all(e.is_manifold for e in bm.edges) and bm.calc_volume(signed=True)>0 and mesh.uv_layers,ob.name
        bm.free()
        mesh.calc_loop_triangles()
        assert all(t.area>0 for t in mesh.loop_triangles),ob.name
        tris+=len(mesh.loop_triangles)
        evaluated.to_mesh_clear()
    print(name,tris)
    assert tris<15000
(here.parent/'client'/'NightKit.luau').write_text('-- Generated by src/art/dead_air.py\nreturn [=[\n'+json.dumps([colors,kits],separators=(',',':'))+'\n]=]\n',encoding='utf8',newline='\n')
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(here/'DeadAir.blend'),compress=True)
# A disposable review stage in memory only.
stage={
    'Brew':((-24.5,-1.55,4.5),(-6.8,0,3.3)),
    'Printer':((-9.45,11,4.4),(-.42,0,3.3)),
    'Bin':((-9.45,29,4.4),(7.28,0,3.3)),
    'TaskLamp':((8,0,0),(3.55,.65,3.3)),
    'Dictation':((12,0,0),(3.55,-.98,3.3)),
}
for name,c in groups.items():
    for ob in c.objects:
        if name in stage:
            src,dst=stage[name]
            ob.location+=Vector(dst)-Vector(src)
        else: ob.hide_render=True
bpy.ops.mesh.primitive_cube_add(size=1, location=(3.55,-.3,1.65))
stand=bpy.context.object
stand.dimensions=(4.05,3.44,3.3)
stand.data.materials.append(mats['walnut'])
bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
edge=stand.modifiers.new('Trim','BEVEL')
edge.width=.047
edge.segments=3
bpy.ops.mesh.primitive_plane_add(size=200)
bpy.context.object.data.materials.append(mats['iron'])
def aim(ob): ob.rotation_euler=(Vector((0,0,3))-ob.location).to_track_quat('-Z','Y').to_euler()
for pos,power,size in [((-5,-5,10),1400,7),((3,4,9),1800,5),((6,-5,4),530,5)]:
    bpy.ops.object.light_add(type='AREA',location=pos)
    l=bpy.context.object
    l.data.energy=power
    l.data.size=size
    aim(l)
bpy.ops.object.camera_add(location=(5,-24,11))
scene.camera=bpy.context.object
aim(scene.camera)
scene.camera.data.lens=44
scene.world=bpy.data.worlds.new('Stage')
scene.world.color=(.19,.24,.23)
scene.render.engine='CYCLES'
scene.cycles.samples=5
scene.cycles.use_denoising=True
scene.render.resolution_percentage=100
scene.render.resolution_x=1040
scene.render.resolution_y=590
scene.render.filepath=str(here/'DeadAir.png')
bpy.ops.render.render(write_still=True)
