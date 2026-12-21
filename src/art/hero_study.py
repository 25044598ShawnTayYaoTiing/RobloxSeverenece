"""Run in Blender background mode with -- output-directory. Preview only."""
import sys
sys.dont_write_bytecode=True
from pathlib import Path
out = Path(sys.argv[-1])
base = Path(__file__).with_name("watch.py").read_text()
exec(base.split("import json")[0].replace("vertices=48","vertices=20").replace("q.segments=4","q.segments=2"))
base_box=B
def B(x,y,z,w,d,h,a=ink,r=.006):
    return base_box(x,y,z,w,d,h,a,min(r,.35*min(w,d,h)))
s.cycles.samples=12
sys.path.insert(0,str(Path.home()/".agents/skills/blender-asset-qa/scripts"))
import qa_check
def finish(name,pos,target,focal):
    import json
    # Retain the soft shell radii, simplify micro-bevels for the client mesh budget.
    for obj in s.objects:
        for modifier in obj.modifiers:
            if modifier.type == "BEVEL" and modifier.width < .006:
                modifier.segments = 1
    b.context.view_layer.update()
    report=qa_check.run(objects=[o.name for o in s.objects if o.type=='MESH' and not o.name.startswith('Set')],profile='render',eps=.00005,tol=.003,uv=False)
    (out/(name+'.json')).write_text(json.dumps(report,default=str))
    if not report['pass']:
        raise RuntimeError(report['errors'])
    sys.path.insert(0,str(Path(__file__).parent))
    import bake_hero
    bake_hero.export(name)
    shot(str(out/name),pos,target,focal)
    b.ops.wm.save_as_mainfile(filepath=str(out/(name+'.blend')))
    for o in list(s.objects): b.data.objects.remove(o,do_unlink=True)
def grain(a,freq,strength):
    tree=a.node_tree
    p=tree.nodes.get("Principled BSDF")
    noise=tree.nodes.new("ShaderNodeTexNoise")
    noise.inputs['Scale'].default_value=freq
    bump=tree.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value=strength
    bump.inputs["Distance"].default_value=.0005
    tree.links.new(noise.outputs["Fac"],bump.inputs["Height"])
    tree.links.new(bump.outputs["Normal"],p.inputs["Normal"])
grain(iv,165,.24)
grain(ink,90,.18)
grain(green,240,.4)
pi=math.pi
lens=mat('coated','173643',0,.74)
lens.node_tree.nodes.get('Principled BSDF').inputs['Roughness'].default_value=.14
# M-06 yoke and enamel case
C(0,.025,.288,.016,.224,steel)
C(0,.025,.186,.036,.037,ink)
B(0,.025,.163,.164,.051,.016,gray,.004)
for side in [-1,1]:
    B(side*.078,.025,.113,.011,.051,.102,gray,.005)
    for dx,r,d,a in [(.07,.019,.012,ink),(.086,.016,.006,steel),(.09,.008,.003,ink)]:
        C(side*dx,.025,.08,r,d,a).rotation_euler.y=pi/2
B(0,0,.08,.132,.236,.117,iv,.013)
B(0,-.119,.08,.126,.014,.109,ink,.007)
B(0,-.018,.14,.144,.253,.008,gray,.003)
B(0,.112,.08,.134,.018,.116,gray,.008)
for i in range(7):B(.066,.048+i*.008,.084,.001,.004,.046,ink,.0004)
for x in [-.051,.051]:
    for z in [.041,.119]:C(x,-.127,z,.003,.003,steel,pi/2)
for y,r,d,a in [(-.13,.043,.009,gray),(-.143,.039,.018,ink),(-.155,.037,.007,steel),(-.165,.038,.014,ink),(-.173,.034,.003,gray),(-.176,.031,.004,ink),(-.179,.026,.003,lens),(-.181,.016,.002,glass)]:
    C(0,y,.08,r,d,a,pi/2)
for i in range(32):
    t=i*pi/16
    B(.038*math.sin(t),-.165,.08+.038*math.cos(t),.002,.011,.0015,ink,.0004).rotation_euler.y=t
C(.049,-.128,.058,.004,.005,red,pi/2)
B(.066,-.052,.077,.002,.089,.033,ink,.001)
T(.0672,-.052,.076,'M E R I D I A N',.009)
b.context.object.rotation_euler.z=pi/2
T(.0672,-.052,.065,'AV   /   06     0318',.006,gray)
b.context.object.rotation_euler.z=pi/2
B(0,.67,.1,3,.04,3,green).name='Set'
L(.36,-.62,.61,.45,14);L(-.42,.19,.39,.31,9,(1,.74,.41),(0,0,.1))
finish("M06",(.46,-.61,.005),(0,-.012,.104),64)
# workstation
B(0,0,-.028,1.72,.84,.056,oak,.016)
B(0,0,.002,1.62,.79,.005,green,.002)
B(0,.115,.026,.38,.31,.046,ink,.012)
B(0,.115,.067,.357,.294,.05,iv,.009)
B(0,.133,.282,.483,.425,.405,iv,.046)
B(0,-.063,.282,.492,.075,.411,iv,.032)
B(0,-.101,.302,.44,.014,.318,ink,.008)
B(0,-.11,.302,.407,.016,.288,glass,.008)
for i in range(14): B(.242,.027+i*.019,.29,.002,.008,.145,ink,.0008)
for i in range(2): C(.157+i*.038,-.105,.113,.012,.014,gray,pi/2)
C(-.192,-.103,.111,.005,.009,jade,pi/2)
T(-.092,-.103,.105,'M E R I D I A N',.015,ink)
for i,(line,h) in enumerate([('INDEX    /    06',.018),('08  :  59',.048),('RETURN NOT RECORDED',.013)]):
    T(0,-.119,.372-i*.077,line,h,jade)
B(0,-.268,.0205,.504,.176,.033,iv,.009)
for j in range(5):
    for i in range(16):
        if j==0 and 4<i<11:continue
        B((i-7.5)*.029+(.087 if j==0 and i==4 else 0),-.327+j*.03,.044,.201 if j==0 and i==4 else .026,.026,.02,gray if i in [0,15] or j==4 else iv,.003)
for i in range(3):B(-.51,-.089,.009+i*.005,.233,.316,.005,iv,.002).rotation_euler.z=.03*i
T(-.51,-.089,.022,'FORM  06',.017,ink)
b.context.object.rotation_euler.x=0
C(.48,-.083,.063,.047,.118,green)
C(.48,-.083,.122,.042,.002,glass)
b.ops.mesh.primitive_torus_add(major_radius=.034,minor_radius=.006,major_segments=24,minor_segments=8,location=(.531,-.083,.067),rotation=(pi/2,0,0))
obj(b.context.object,green,0)
B(0,.57,.27,4,.02,2,gray).name='Set'
L(.3,-.3,1.24,.9,20);L(-.75,.21,.75,.43,11,(1,.76,.5),(0,0,.3))
finish("Index06",(.84,-1.54,.78),(0,-.035,.213),54)
