"""Annex kit in studs. Run Blender in background with -- output-directory."""
import sys
import json
from pathlib import Path
sys.dont_write_bytecode=True
root=Path(__file__).parent
out=Path(sys.argv[-1])
sys.path.insert(0,str(root))
sys.path.insert(0,str(Path.home()/".agents/skills/blender-asset-qa/scripts"))
import qa_check, bake_hero
exec((root/'watch.py').read_text().split('import json')[0].replace('vertices=48','vertices=12').replace('q.segments=4','q.segments=1'))
pi=math.pi
box=B
def B(x,y,z,w,d,h,a=ink,r=.035):
    return box(x,y,z,w,d,h,a,min(r,.33*min(w,d,h)))
def done(name):
    report=qa_check.run(profile='render',eps=.00005,tol=.004,uv=False)
    (out/(name+'.json')).write_text(json.dumps(report,default=str))
    if report['errors']:raise ValueError(name,report['errors'][:3])
    bake_hero.export(name)
    for o in list(s.objects): b.data.objects.remove(o,do_unlink=True)
# Office chair centered on seat top assembly, contact plane at -1.96
for i in range(5):
    t=2*pi*i/5
    x,y=math.cos(t),math.sin(t)
    B(.64*x,.64*y,-1.57,1.39,.15,.12,steel).rotation_euler.z=t
    C(1.25*x,1.25*y,-1.695,.062,.18,ink)
    C(1.25*x,1.25*y,-1.815,.145,.19,ink,pi/2).rotation_euler.z=t
C(0,0,-1.33,.206,.66)
C(0,0,-.76,.118,.64,steel)
B(0,0,-.334,1.08,.89,.26)
B(0,0,-.149,2.43,2.14,.175,ink,.08)
B(0,0,.055,2.54,2.19,.391,green,.18)
B(0,-1.16,.73,.32,.13,2.03,steel)
B(0,-1.019,1.54,2.39,.26,1.9,ink,.12)
B(0,-.842,1.54,2.45,.34,1.86,green,.146)
for i in [-1,1]:
    B(i*1.29,-.05,.4,.111,.24,1.13,steel)
    B(i*1.28,-.05,1,.32,1.42,.19,ink,.08)
    B(i*1.14,0,-.15,.45,.25,.09,steel)
done('Swivel')
# recessed fluorescent grille, keeping the game's live light
for i in [-1,1]:
    B(i*1.73,0,-.09,.166,5.71,.28,gray)
    B(0,i*2.785,-.09,3.34,.146,.28,gray)
    B(i*1.617,0,-.213,.052,5.48,.094,ink)
for j in range(-3,4):
    B(0,j*.76,-.208,3.32,.032,.108,gray,.008)
B(0,0,-.222,.059,5.55,.082,gray)
done('Grille')
# Four drawer filing bank, preserve ID plates
B(0,0,0,4.8,2.99,7.2,ink,.066)
for i in range(4):
    z=-2.7+1.7*i
    B(0,-1.51,z,4.611,.178,1.61,gray,.055)
    B(0,-1.608,z-.37,1.63,.036,.374,ink)
    for side in [-1,1]:
        B(side*.61,-1.68,z-.37,.122,.22,.124,steel)
    B(0,-1.796,z-.37,1.33,.111,.118,steel)
    C(1.943,-1.609,z+.5,.09,.058,steel,pi/2)
    B(1.943,-1.641,z+.5,.025,.01,.104,ink)
done('Filing')
# Brushed elevator surround (origin at header centre)
for i in [-1,1]:
    B(i*4.108,-.35,-5.968,.22,.22,9.48,steel)
    B(i*4.24,-.289,-5.968,.057,.106,9.48,ink)
    for j in range(4):
        B(i*5.184,-.27,-3.28+j*.117,.84,.11,.049,ink)
    B(i*4.87,-.259,-10.45,1.457,.08,.471,ink)
B(0,-.334,-1.28,8.416,.246,.207,steel)
B(0,-.321,-1.095,8.447,.209,.109,ink)
done('LiftTrim')
# Ribbed casing for the time clock. Screen and slot stay interactive.
B(0,0,0,3,.72,4.6,ink,.161)
B(0,-.363,0,2.836,.316,4.357,iv,.135)
for i in [-1,1]:
    B(0,-.526,i*1.09,2.529,.052,1.3,steel)
    for j in [-1,1]: C(j*1.21,-.528,i*1.94,.046,.041,gray,pi/2)
for j in range(9):B(1.5,-.016,-.56+j*.14,.024,.38,.053,gray)
B(0,-.584,.039,2.466,.17,.45,gray)
done('ClockShell')
# Cryostat and retaining rings, origin at centre of glass
for z,r,d,a in [(-3,1.4,2,ink),(0,1.15,4,green),(2.15,1.25,.3,jade),(2.7,1.4,.8,gray)]:
    C(0,0,z,r,d,a)
for z in [-3.69,-2.22,2.51,2.931]:C(0,0,z,1.426,.085,steel)
for i in [-1,1]:
    B(i*1.172,0,0,.141,.201,4.78,steel)
    B(i*.854,-.805,0,.065,.074,4.72,gray)
    C(i*.885,-1.115,-2.61,.086,.127,steel,pi/2)
B(0,-1.33,-3,.894,.266,.505,gray)
B(0,-1.478,-3,.734,.041,.314,ink)
for i in range(4):B(-.24+.16*i,-1.51,-3,.081,.036,.136,jade if i==0 else gray)
done('Cryo')
# Padded medical couch and restraint rails
B(0,0,-.17,8.84,3.91,.332,ink,.112)
B(0,0,.047,9,4,.55,green,.16)
for i in [-1,1]:
    for x in [-2.6,2.6]:
        B(x,i*2.195,-.183,.179,.161,1.092,steel)
        B(x,i*2.195,-.577,.211,.884,.132,steel)
    C(0,i*2.195,.329,.086,5.435,steel).rotation_euler.y=pi/2
    B(i*3.58,0,.042,.226,4.034,.594,ink,.05)
done('Couch')
# Machined rails and recessed handle on both faces of each sliding gate
for side in [-1,1]:
    for x in [-3.354,3.354]:
        B(x,side*.173,0,.139,.08,9.075,steel)
    for z in [-4.133,4.133]:
        B(0,side*.171,z,6.712,.067,.078,steel)
    B(2.628,side*.184,-.57,.66,.09,2.49,ink)
    for z in [-1.364,.224]:
        B(2.628,side*.293,z,.115,.256,.135,gray)
    B(2.628,side*.449,-.57,.148,.133,1.778,steel)
    for i in range(5):B(0,side*.168,-3.55+i*.141,2.83,.047,.058,ink)
done('GateTrim')
# Atrium desk: black enamel intake register, sorting trays, brass name rail.
B(0,-2.16,-1.37,6.14,.1,1.21,steel)
B(0,-2.221,-1.37,6.01,.037,1.095,ink)
B(-4.9,-.36,.139,2.57,1.63,.12,ink)
B(-4.9,-.36,.229,2.39,1.44,.075,iv)
B(-4.9,-.36,.28,.056,1.43,.045,gray)
B(-4.43,-.336,.295,.83,.018,.025,ink)
B(-5.444,-.336,.295,.83,.018,.025,ink)
for k in range(3):
    z=.142+k*.368
    B(5.42,0,z,1.54,1.83,.086,gray)
    B(5.42,0,z+.087,1.315,1.62,.103,iv)
for i in [-1,1]:
    B(5.42+i*.793,0,.541,.064,1.84,1.007,ink)
B(-2.827,-1.13,.293,1.526,.117,.466,ink)
B(-2.827,-1.13,.106,1.64,.49,.079,steel)
done('Intake')
# Positive retention rails and calibration control bank for the sample tray
for i in [-1,1]:
    B(-1,-.416*i,1.25,3.974,.079,.125,steel)
    B(-1,-.416*i,.631,3.974,.091,.169,gray)
    B(-1+1.931*i,0,.9,.117,.912,.904,ink)
B(2.3,-1.016,.39,1.789,.087,.388,gray)
for i in range(5):
    B(1.676+i*.308,-1.096,.397,.19,.131,.17,iv if i<4 else jade)
for i in range(6):
    B(2.31,-1.006,1.528+i*.074,1.314,.031,.029,gray)
done('SampleRack')
# Ward telephone annunciator grille and card holder.
for i in range(8):
    B(0,-.156,-.831+i*.084,1.984,.064,.036,ink)
B(0,-.144,1.882,3.419,.101,.088,steel)
B(0,-.144,.356,3.419,.101,.088,steel)
done('PhoneTrim')
