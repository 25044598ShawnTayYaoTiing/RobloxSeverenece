"""AFTERSHIFT / Annex 06. Local coordinates in studs. Front faces positive Z."""
import json, math, pathlib
out = {}
level = 0
ink, teal, paper, metal, oak, amber, glow, mint = "182831 236168 E6E1CE 768586 895438 F3A331 FFFADF 87FFE3".split()
def group(name,x=0,z=0,r=0):
    global parts, origin
    parts=[]
    origin=x,z,r
    out[f"{name} {len(out):03}"]=parts
def box(x,y,z,w,h,d,c,m='SmoothPlastic',label='',rot=0):
    a,b,t=origin
    u,v=round(math.cos(math.radians(t))),round(math.sin(math.radians(t)))
    parts.append([round(a+x*u+z*v,3),y+level,round(b+z*u-x*v,3),w,h,d,c,m,label,t+rot])
def sign(x,y,z,w,h,s,c=ink,r=0):
    box(x,y,z,w,h,.09,c,label=s,rot=r)
def drum(x,y,z,w,h,c):
    box(x,y,z,w,h,w,c,'Cylinder')
def wall(x,z,w,r=0):
    group('Dado',x,z,r)
    for y,h,d,c,m in [(6,12,.4,'D7D9CC','SmoothPlastic'),(1.6,3.2,.45,'688889','SmoothPlastic'),(.27,.54,.5,ink,'Metal'),(3.25,.14,.52,metal,'Metal'),(11.75,.5,.55,ink,'Metal')]:
        box(0,y,0,w,h,d,c,m)
def desk(x,z,r,lab=False):
    group('Assay bench' if lab else 'Reader 06',x,z,r)
    box(0,2.85,0,8,.27,4,paper if lab else oak,'Metal' if lab else 'Wood')
    box(0,2.64,0,8,.16,4,ink)
    for i in (-1,1):
        box(i*3,1.32,0,1.5,2.64,3.6,metal,'Metal')
        for j in range(3):
            box(i*3,.58+j*.8,1.82,1.42,.74,.09,paper)
            box(i*3,.76+j*.8,1.9,.65,.08,.1,ink)
    if lab:
        box(-1,3.14,0,4,.25,2,metal)
        for i in range(5):
            drum(-2.5+i*.75,3.88,0,.52,1.24,'9CD4CD')
            drum(-2.5+i*.75,4.55,0,.55,.18,amber)
        box(2.3,4,0,2,2,2,ink)
        sign(2.3,4,1.04,1.8,.75,'+  03.6 C')
        return
    box(0,3.2,-.55,2.6,.4,1.8,ink)
    box(0,4.55,-.6,3.4,2.5,2.4,paper)
    box(0,4.64,.62,3,1.91,.13,ink)
    sign(0,4.64,.71,2.72,1.62,'> SHIFT  06\n  00:00:00\n  AWAITING _','103A39')
    box(1.2,3.56,.61,.19,.09,.08,amber,'Neon')
    box(0,3.08,1.36,3,.18,.96,paper)
    for i in range(4):
        box(0,3.19,1.04+i*.21,2.75 if i<3 else 1.4,.06,.14,metal)
    for i in range(3):
        box(-2.75,3.035+i*.078,.3,1.55,.074,2,amber if i==0 else paper,rot=4*i)
    drum(2.7,3.4,1,.65,.84,teal)
    drum(2.7,3.83,1,.52,.02,ink)
    chair(x,z,r)
def chair(x,z,r):
    group('Swivel',x,z,r)
    drum(0,1,3.6,.36,1.9,metal)
    for a in (0,60,120):
        box(0,.25,3.6,3,.25,.22,ink,'Metal',rot=a)
    box(0,1.96,3.6,2.55,.5,2.3,teal,'Fabric')
    box(0,3,4.77,.38,2.4,.2,metal)
    box(0,3.55,4.55,2.55,1.93,.42,teal,'Fabric')
    for i in (-1,1):
        box(i*1.3,2.48,3.72,.13,1,.15,metal)
        box(i*1.3,3,3.72,.31,.17,1.45,ink)
def plant(x,z):
    group('Specimen',x,z)
    drum(0,1,0,2.3,2,paper)
    drum(0,2,0,2,.1,ink)
    for i in range(9):
        a=i*2.4
        box(.66*math.sin(a),3+i%3*.36,.66*math.cos(a),.62,2+i%3*.72,.23,['27574B','47745C','699167'][i%3],'SmoothPlastic',rot=i*137)
group('Shell')
box(0,-.5,0,80,1,100,'535F62','Concrete')
box(0,12.4,0,80,.8,100,'BBC4BB')
box(0,.025,0,12,.05,98,'7F9691','Concrete')
for i in (-1,1):
    box(i*4.9,.06,0,.19,.025,97,amber)
for x in range(-36,37,6):
    box(x,11.95,0,.065,.1,98,metal)
for z in range(-48,49,6):
    box(0,11.95,z,78,.1,.065,metal)
for x in [-30,-18,0,18,30]:
    for z in range(-42,43,12):
        group('Troffer',x,z)
        box(0,11.83,0,3.6,.25,5.72,metal,'Metal')
        box(0,11.66,0,3.28,.12,5.42,glow if x<=0 else 'D9F7FF','Light' if x==0 or abs(z)%24==6 else 'Neon')
        box(0,11.58,0,.09,.05,5.42,metal)
for s in (-1,1):
    wall(39*s,0,96,90)
    wall(22.5*s,0,33)
    for t in (-1,1):
        wall(18*s,t*40,24)
        wall(38*s,t*40,2)
        if s == -1 and t == -1:
            # Recess the red phone so a full-width route remains past the archive.
            wall(-27.6,-48,22.8)
            wall(-8.9,-48,5.8)
            wall(-14,-49.7,4.8)
            for edge in (-16.2,-11.8):
                wall(edge,-48.85,1.7,90)
        else:
            wall(22.5*s,t*48,33)
        for z,w in [(8,16),(32,16)]:
            wall(6*s,t*z,w,90)
        group('Portal',6*s,20*t,90*s)
        box(0,10.6,0,8,2.8,.48,oak,'Wood')
        for i in (-1,1):
            box(3.94*i,4.6,0,.36,9.2,.78,ink,'Metal')
        name={(-1,-1):'01   INDEX',(-1,1):'02   AUDIT',(1,-1):'03   ASSAY',(1,1):'04   WATCH'}[s,t]
        sign(0,10.45,-.3,7.6,1.55,name,ink,180)
        group(name,22.5*s,20*t)
        box(0,.05,0,32.6,.1,39.6,'29555D' if s<0 else '859796','Fabric' if s<0 else 'Marble')
        for i in range(8):
            box((i-3.5)*3*s-4.5*s,6,t*19.7,2.94,11.4,.14,oak,'Wood')
        sign(0,9.4,t*19.54,15,2.8,name,ink,180 if t>0 else 0)
        plant(10*s,35*t)
        group("Threshold",33.5*s,40*t)
        box(0,10.5,0,7,3,.42,ink)
        sign(0,10,-.28*t,6,1,"RETURN",ink,180 if t>0 else 0)
        plant(35*s,5*t)
        for i in (-1,1):
            for j in (-1,1):
                desk(22*s+7*i,20*t+9*j,180 if j>0 else 0,s>0 and t<0)
        for i in range(4):
            group('Storage',36*s,t*(12+i*5),-90*s)
            box(0,3.6,0,4.8,7.2,3,ink,'Metal')
            for k in range(4):
                box(0,1+k*1.75,1.53,4.58,1.6,.16,metal,'Metal')
                sign(0,1+k*1.75,1.66,1.6,.6,f'R / {i*4+k:02}')
                box(0,.52+k*1.75,1.71,1.3,.14,.28,ink)


    for i in (-1,1):
        group('Return',i*22,s*44)
        box(0,.04,0,33,.08,7.6,'758988')
    group('Direction',0,s*10,180 if s>0 else 0)
    sign(0,9.6,0,10,1.55,'<  04     /     02  >' if s>0 else '<  01     /     03  >')
    for i in (-4,4):
        box(i,11.1,0,.08,1.6,.08,ink)
group('Surveillance',22,39,180)
feeds={
    1:'CAM 01\nCORRIDOR N\nONLINE',
    2:'CAM 02\nCORRIDOR S\nONLINE',
    3:'CAM 03\n01 INDEX\nONLINE',
    4:'CAM 04\n02 AUDIT\nONLINE',
    5:'CAM 05\n03 ASSAY\nONLINE',
    6:'CAM 06\n04 WATCH\nONLINE',
    7:'CAM 07\nLIFT / 06\nONLINE',
    8:'CAM 08\n07 RECALL\nWEAK SIGNAL',
    9:'CAM 09\nRESTRICTED',
    10:'CAM 10\nNO SIGNAL',
}
for i in range(-2,3):
    for j in (0,1):
        cam_num=i+3+5*j
        sign(i*4.3,3.9+j*2.6,0,4,2.44,feeds[cam_num],'123B42')
for i in (-1,1):
    box(i*5.5,.9,1.4,1.2,1.8,1.5,ink,'Metal')
box(0,1.35,1.15,11.2,.9,.25,metal,'Metal')
box(0,1.88,1.4,14,.2,2,oak,'Wood')
box(0,2.14,1.15,13.6,.32,1.1,ink,'Metal')
box(0,1.9,2.36,13.4,.08,.08,mint,'Neon')
box(0,2.38,1.35,3.2,.2,.85,teal,'Metal')
for side in (-1,1):
    group("Chronometer",5.67*side,0,-90*side)
    box(0,6,0,10,4.6,.22,oak,"Wood")
    sign(0,7,.18,9,1.6,"A F T E R S H I F T")
    for i in (-1,1):
        sign(i*2.27,5.1,.18,4.4,1.4,"08 : 59" if i<0 else "09 : 01","103A39")
    for t in (-1,1):
        group("Records",side*19,46.55*t,180 if t>0 else 0)
        box(0,3.53,-.13,5.28,6.96,2.18,ink,"Metal")
        for j in range(4):
            box(0,1.2+j*1.65,.91,5,1.5,.18,metal,"Metal")
            box(0,.72+j*1.65,1.12,1.54,.12,.26,ink,"Metal")
            sign(0,1.2+j*1.65,1.05,1.8,.65,f"06 / {j}")
        group("Rear directory",38.64*side,44*t,-90*side)
        destination={(-1,-1):"01   INDEX",(-1,1):"02   AUDIT",(1,-1):"03   ASSAY",(1,1):"04   WATCH"}[side,t]
        arrow="<   " if side*t>0 else ""
        suffix="   >" if side*t<0 else ""
        sign(0,6.6,0,6.7,1.85,arrow+destination+suffix)
        box(0,5.52,0,6.7,.13,.1,amber)
        group("Return light",side*10,44*t)
        box(0,11.5,0,4,.2,1.5,"FFD599","Light")
        group("Baffle",5.66*side,31*t,-90*side)
        for k in range(12):
            box(k*.42-2.31,6,0,.24,11.5,.22,oak,"Wood")
        sign(0,6,.19,4.9,2.6,"06  /  LIFT")
for z in (-6,-34):
    group("Cryostat",22,z,180 if z>-10 else 0)
    for i in range(-1,2):
        drum(i*3,1,0,2.8,2,ink)
        drum(i*3,4,0,2.3,4,"66A89D")
        drum(i*3,6.15,0,2.5,.3,mint)
        drum(i*3,6.7,0,2.8,.8,metal)
        sign(i*3,4,1.16,1.55,1,f"S / {3+i}")
for i in (-1,1):
    group("Audit screen",-22+i*7,20+i*2.5,180 if i>0 else 0)
    box(0,2.4,0,10,4.8,.3,teal,"Fabric")
    box(0,4.85,0,10,.15,.4,metal,"Metal")
    for j in (-1,1):
        box(4.7*j,.22,0,.4,.24,2,ink)
        box(j*2,3,.18,1.64,2.14,.04,paper)
        box(j*2,3.92,.23,.2,.15,.06,amber)
        sign(j*2,3,.25,1.44,1.52,"FORM  06\n--------\nRETURN BY\n08 : 59" if j<0 else "FORM  06\n--------\nISSUED AT\n09 : 01",paper)
        box(j*4.94,2.5,0,.13,4.7,.36,metal)
    sign(0,3.75,-.21,6,1.04,"PENDING  /  06" if i<0 else "FILED  /  06",ink,180)

def lift(side, floor):
    group(f"Lift{floor}{'N' if side<0 else 'S'}",0,48*side,180 if side>0 else 0)
    box(0,10.7,0,12,2.6,.45,oak,'Wood')
    sign(0,10.65,.27,7,1.2,f'{"NORTH" if side<0 else "SOUTH"}   /   0{floor}')
    sign(5,4,.34,1.2,2,'CALL')
    for i in (-1,1):
        box(i*5,4.7,0,2,9.4,.45,oak,'Wood')
        box(i*4.08,4.7,.24,.17,9.4,.16,ink,'Metal')
        box(i*2,4.7,-.45,4,9.4,.24,metal,'Door')
        box(i*5.7,5,-5,.36,10,10,oak,'Wood')
        box(i*5.45,3.2,-5,.19,.21,8.8,metal,'Metal')
        box(i*5.42,8.6,-5,.15,.18,9,glow,'Neon')
        for j in range(4):
            box(i*5.49,5,-2-j*2,.09,10,.045,ink)
    box(0,-.4,-5,12,.8,10,ink,'Concrete')
    box(0,.015,-.25,8,.03,.8,metal,'Metal')
    box(0,10.3,-5,12,.6,10,ink)
    box(0,9.92,-5,7,.14,6,'FFEAC0','Light')
    box(0,5,-10,12,10,.4,oak,'Wood')
    box(0,3.2,-9.7,11,.2,.2,metal,'Metal')
    for i in range(9):
        box(i*.84-3.36,6.4,-9.72,.39,6,.16,ink)
    sign(0,7.4,-9.51,6.5,1.35,'PERSONNEL  ONLY')
    sign(0,5,-9.48,4,2,'07   DOWN' if floor==6 else '06   UP','103A39')

for side in (-1,1):
    lift(side,6)
level=-24
group('Archive shell')
box(0,-.5,0,44,1,96,'586969','Concrete')
box(0,12.4,0,44,.8,96,ink)
box(0,.03,0,10,.06,96,'4D595A','Metal')
for i in (-1,1):
    lift(i,7)
    wall(i*22,0,96,90)
    for j in (-1,1):
        wall(i*14,j*48,16)
        wall(i*14,j*14,16)
    group('Signal',0,i*34,180 if i<0 else 0)
    sign(0,9.7,0,10,1.6,'07    /    RECALL')
    box(0,11,0,.12,2,.12,metal)
    group('Track',i*4.9)
    box(0,.08,0,.13,.04,96,'EE6441')
    for j in (-1,1):
        desk(i*14,j*27,180 if j>0 else 0,j<0)
        group('Recorder',i*14,j*45,180 if j>0 else 0)
        for k in range(3):
            x=3.4*(k-1)
            box(x,4,0,3.28,8,2.5,ink,'Metal')
            for row in range(6):
                box(x,1+row*1.16,1.29,3.1,1,.11,metal,'Metal')
                box(x-.4,1+row*1.16,1.37,1.9,.25,.08,ink)
                box(x+1.1,1+row*1.16,1.37,.18,.18,.08,amber if row==k else mint,'Neon')
        sign(0,8.7,0,10,1.4,'TAPE   /   0'+str(1+(2 if i>0 else 0)+(1 if j>0 else 0)))
    group('Observation',i*14,0)
    box(0,1.6,0,10,3.2,5,metal,'Metal')
    box(0,3.35,0,10.2,.3,5.2,paper)
    box(0,3.8,0,9,.64,4,teal,'Fabric')
    box(i*3,4.3,0,2,.42,3.5,paper,'Fabric')
    box(0,9,0,8,.4,3,metal,'Metal')
    box(0,8.75,0,7.6,.12,2.7,'A8FFF7','Neon')
    for k in (-3,3):
        box(k,10.5,0,.1,3,.1,metal)
    for j in (-1,1):
        group('Privacy',i*6,j*9)
        box(0,5,0,.24,10,10,teal,'Fabric')
        box(0,10,0,.36,.3,10,metal)
        for z in (-4,4):
            box(0,5,z,.32,10,.24,ink)
        group('Wayfinding',i*14,j*14,180 if j>0 else 0)
        sign(0,6,.3,11,2,'B  /  OBSERVATION')
    group("Telemetry",i*21.5,0,-90*i)
    box(0,6,0,16,9,.4,ink,'Metal')
    for k in range(-8,9):
        box(k*.88,6,.27,.66,8.7,.17,oak,'Wood')
    for j in (-1,1):
        box(j*5.8,5,.56,2.4,6.8,.4,metal,'Metal')
        for row in range(4):
            box(j*5.8,3+row*1.25,.8,2.1,1,.14,ink)
            box(j*5.8+.64,3+row*1.25,.92,.32,.28,.12,mint if row<3 else amber,'Neon')
    sign(0,9,.5,7,1.4,"RECALL   /   0"+str(i+2))
    box(0,6,.59,8,3.8,.48,paper)
    sign(0,6,.88,7.55,3.4,"PULSE     000   BPM\n__________________\nNO SUBJECT","103A39")
    group("Infusion stand",i*17,4)
    drum(0,.32,0,1.8,.35,ink)
    drum(0,4,0,.16,7.8,metal)
    box(0,7.85,0,2.3,.14,.15,metal)
    for j in (-1,1):
        drum(j*.86,7.36,0,.1,1,metal)
        box(j*.86,6.2,0,.99,1.62,.64,'ABD7D5')
        box(j*.86,6.1,0,1,.44,.66,paper)
        drum(j*.86,5.29,0,.3,.29,amber)
    group("Intake",i*14,-10,0)
    box(0,1.5,0,8,3,3,metal,'Metal')
    box(0,3.06,0,8.25,.22,3.25,paper)
    for j in (-1,1):
        box(j*2,1.58,1.55,3.9,2.8,.14,teal)
        box(j*.59,2.1,1.68,.12,1,.16,metal)
    for j in range(6):
        box(j*.48-2.7,4.25,0,.42,2.1,1.8,amber if j==3 else ink)
        box(j*.48-2.7,4.57,.93,.35,.55,.08,paper)
    box(1.8,3.27,0,2,.18,2.4,oak,'Wood')
    box(1.8,3.38,0,1.8,.06,2.15,paper)
for z in range(-42,43,12):
    group('Runway',0,z)
    box(0,11.8,0,4,.36,6,metal)
    box(0,11.55,0,3.65,.12,5.7,'CCDCD8','Light')
    for i in (-1,1):
        box(i*14,11.6,0,5,.3,2,'FFD7A2','Light' if abs(z) in (6,30) else 'Neon')
        box(i*6,11.6,0,.17,.22,12,amber,'Metal')
level=0

def tag(kind,department,**attributes):
    if department:
        attributes['Department']=department
    parts[-1].append([kind,attributes])

index,audit,assay,watch='01 INDEX','02 AUDIT','03 ASSAY','04 WATCH'
corridor='CENTRAL CORRIDOR'
group('Timekeeper',5.42,36.8,-90)
box(0,4.65,0,3,4.6,.72,ink,'Metal')
box(0,4.65,.4,2.78,4.32,.24,paper)
sign(0,5.75,.58,2.42,1.18,'SHIFT  /  06')
box(0,4.7,.6,2.3,.3,.16,ink)
box(0,4.73,.71,1.82,.08,.06,amber,'Neon')
sign(0,3.58,.58,2.3,1,'CLOCK IN',teal)
tag('ClockIn',corridor)

# Tag the Surveillance console deck once tag() and department constants exist.
out[next(k for k in out if k.startswith('Surveillance '))][-1].append(['CctvConsole',{'ConsoleId':'CCTV-04','Department':watch}])

def sentinel(x,z,r,cam_id,dept,sweep=28,rng=38):
    group('Sentinel',x,z,r)
    box(0,10.8,0,.28,2,.28,metal,'Metal')
    box(0,9.75,0,1.6,1.2,2.6,ink,'Metal')
    box(0,10.36,-.15,1.7,.16,3,paper)
    box(.52,9.46,-1.31,.14,.14,.06,'F3552D','Neon')
    box(0,9.81,-1.35,.74,.72,.17,teal,'Metal')
    tag('Camera',dept,CameraId=cam_id,Range=rng,SweepAngle=sweep)

sentinel(-3,-25,180,'CAM-01',corridor)
sentinel(3,25,0,'CAM-02',corridor)
sentinel(-9,-20,90,'CAM-03',index)
sentinel(-9,20,90,'CAM-04',audit)
sentinel(9,-20,-90,'CAM-05',assay)
sentinel(9,20,-90,'CAM-06',watch)
sentinel(3,-44,180,'CAM-07','LIFT / 06')
level=-24
sentinel(0,-28,180,'CAM-08','07 RECALL')
level=0
group('Extraction',-5,-47.6)
sign(0,4,0,1.52,2.8,'EXIT\nL3',ink)
tag('Elevator','LIFT / 06',ElevatorId='LIFT-NORTH',Role='Escape',RequiredClearance=3)

# Each item is a single movable pickup. No detached decoration after collection.
for x,z,dept,kind,identifier,title,color,attrs in [
    (-10,-11,index,'DocumentPickup','DOC-01','06   /   DOSSIER',amber,dict(DocumentId='DOC-01',Title='ANNEX-06 CONTINUITY DOSSIER')),
    (-10,11,audit,'DocumentDrop','DROP-01','AUDIT   /   IN',teal,dict(DropId='DROP-01')),
    (-10,29,assay,'ClearanceCard','CARD-L2','ASSAY  /  L2',amber,dict(CardId='CARD-L2',GrantClearance=2)),
    (10,-29,watch,'ClearanceCard','CARD-L3','WATCH  /  L3',mint,dict(CardId='CARD-L3',GrantClearance=3)),
    (-29,35,audit,'Evidence','EV-01','LOG   0589',paper,dict(EvidenceId='EV-01',SubjectCode='S-0589',LogText='The third badge was signed out in Assay. The employee number is yours.')),
    (29,-35,assay,'Evidence','EV-02','LOG   0594',paper,dict(EvidenceId='EV-02',SubjectCode='S-0594',LogText='Recording this file initiates lockdown. Watch controls the release.')),
    (10,29,watch,'OverrideConsole','OVR-04','OVERRIDE',amber,dict(ConsoleId='OVR-04',RequiredClearance=3)),
]:
    group('Plinth '+identifier,x,z,180 if z>0 else 0)
    box(0,1.45,0,1.74,2.9,2.25,ink,'Metal')
    box(0,2.92,0,1.92,.17,2.4,oak,'Wood')
    sign(0,2,1.15,1.64,.74,title)
    box(0,3.1 if kind!='OverrideConsole' else 3.33,0,1.4,.18 if kind!='OverrideConsole' else .65,1.92,color,'Neon' if 'Card' in kind else 'SmoothPlastic')
    tag(kind,dept,**attrs)

group('Calibration',10,-11)
box(0,1.5,0,1.9,3,2.5,metal,'Metal')
box(0,3.85,0,2,1.7,2.5,paper)
sign(0,4,1.31,1.83,.78,'RELAY / 1')
tag('Equipment',assay,EquipmentId='EQ-01',MinClearance=2)
box(0,3.4,1.31,1.6,.12,.08,amber,'Neon')

for name,rows in out.items():
    for row in rows:
        x,y,z,w,h,d,c,m,label,r=row[:10]
        if label.startswith('>') and x==-15 and z<-25 and y>0:
            row.append(['Terminal',dict(TerminalId='TERM-01',Department=index,MinClearance=1)])
        if label=='S / 3' and z<-30:
            row.append(['Machinery',dict(MachineId='MACH-01',Department=assay,MinClearance=2,AnomalyNote='The seal is warm. This tank was emptied yesterday.')])
        if name.startswith('Reader') and x==-17.75 and z<-25 and y>3.17 and w==1.55:
            row.append(['AnomalyProp',dict(PropId='FILE-01',AltOffset=[.35,.04,.44])])
        if m=='Light':
            row.append(['Light',{}])

for n,(x,z) in enumerate([(0,-36),(0,-18),(0,0),(0,20),(0,34),(-22,-20),(22,-20),(22,20)],1):
    group('Patrol',x,z)
    box(0,.32,0,.3,.2,.3,ink)
    tag('PatrolNode',None,Order=n)
for n,(x,z,dept,clearance) in enumerate([(-6,-20,index,1),(-6,20,audit,1),(6,-20,assay,2),(6,20,watch,3)],1):
    for rear in (False,True):
        group('Gate',33.5*(1 if x>0 else -1) if rear else x,z*2 if rear else z,0 if rear else 90)
        box(0,4.55,0,7 if rear else 7.56,9.1,.32,teal,'Metal')
        tag('Door',dept,DoorId=f'DOOR-0{n}'+('-R' if rear else ''),RequiredClearance=clearance,OpenOffset=[0,9.3,0])
# Receiver.glb silhouette, traced in X/Y/Z at one stud per source unit.
# The native part proxy keeps the phone available offline without a mesh upload.
def hotline(x,z,r):
    group("Hotline",x,z,r)
    box(0,1.53,0,3.65,3.06,2.78,teal,'Metal')
    box(0,3.1,0,3.9,.21,3.04,oak,'Wood')
    box(0,5.3,-1.32,3.65,4.2,.26,oak,'Wood')
    sign(0,6.35,-1.14,3.25,1.25,'EXT   /   000')
    group("Receiver",x,z,r)
    red='A33826'
    box(0,3.25,0,1.21,.11,1.82,ink)
    box(0,3.48,0,1.27,.41,1.86,red)
    box(0,3.74,-.31,1.2,.16,1.15,red)
    for k in range(3):
        for j in range(3):
            box((k-1)*.24,3.72 if j else 3.86,.15+j*.24,.18,.09,.16,paper)
    for i in (-1,1):
        box(i*.37,3.9,-.59,.12,.22,.5,red)
        drum(i*.61,3.98,-.59,.46,.32,red)
        drum(i*.61,3.81,-.59,.43,.06,ink)
    box(0,4.13,-.59,1.35,.23,.36,red)
    box(-.84,3.5,-.36,.09,.6,.09,ink)
    box(-.84,3.24,.12,.09,.09,1.04,ink)
    box(-.74,3.24,.62,.26,.09,.09,ink)
    sign(0,3.48,.96,.85,.23,'000')
hotline(15,2,0)
hotline(-14,-48.04,0)
# The story project spawns players in Recruitment. The standalone tour starts in Annex.
group('Atrium shell',0,175)
box(0,-.5,0,62,1,52,'9B9F94','Concrete')
box(0,19.5,0,62,1,52,ink)
for side in (-1,1):
    box(30*side,9.5,0,1,19,52,paper)
    box(0,9.5,25.5*side,60,19,1,oak,'Wood')
    for j in range(6):
        x=side*(2.4+j*4.9)
        box(x,18.6,0,4.54,.52,49,'BCC6BB')
    for z in (-18,0,18):
        box(side*27,9.5,z,2,19,2,ink,'Metal')
        box(side*27,9.5,z+1.04,.14,19,.12,amber,'Neon')
    for z in (-15,0,15):
        box(side*11,18,z,12,.3,4,'FFF1CD','Light')
    box(side*4,.03,8,.11,.05,27,amber)
    for z in (-14,7,18):
        plant(side*25,175+z)
    group('Atrium shell',0,175)
sign(0,15.65,-24.35,38,3.45,'M E R I D I A N    /    B I O T E C H')
for j in (-1,1):
    for x in range(7):
        box(j*(21+x*1.22),9.5,-24.25,.32,18.8,.45,ink,'Metal')
    box(j*10,.04,-3.8,12,.06,.16,amber)
    box(j*16,.04,-6.8,.16,.06,6,amber)
    box(j*16,.04,-9.7,6,.06,.16,amber)
    box(j*16,.04,-3.8,.6,.08,.6,ink)
for x in (-4,4):
    box(x,.06,-7,.14,.05,6,amber)
for x in (-24,24):
    box(x,8,0,1.4,16,1.4,ink,'Metal')
    box(x,8,.75,.16,15.9,.12,amber,'Neon')
sign(0,9,24.35,25,3,'PLEASE   REMAIN   AVAILABLE',ink,180)
box(0,.04,10,7.86,.08,24,teal,'Fabric')
box(0,.13,11,5,.1,5,teal,'Fabric')
tag('LobbySpawn',None)
for i,mode in enumerate(('Solo','Public','Private')):
    x=(i-1)*16
    group('Departure '+mode,x,160)
    accent=[mint,'A2CDDB',amber][i]
    box(0,5,-5,12,10,.55,ink,'Metal')
    for side in (-1,1):
        box(side*2.4,4.6,-4.65,4.75,9.2,.18,metal,'Metal')
        box(side*5.45,5,0,1,10,10,teal,'Metal')
        box(side*5.45,5,5.1,.14,9.9,.1,accent,'Neon')
    box(0,10,0,12,.45,10.3,ink)
    box(0,9.7,0,6,.12,6,glow,'Light')
    sign(0,9.2,5.22,12,2.1,f'0{i+1}   /   {mode.upper()}')
    box(0,.08,.2,9.8,.16,9.65,ink,'Metal')
    box(0,.19,4.8,9.7,.1,.22,accent,'Neon')
    box(0,.2,1,8,.08,6,teal,'Fabric')
    tag('LobbyQueuePod',None,QueueMode=mode)
group('Reception',-16,178)
box(0,1.85,0,14,3.7,3,ink)
for j in range(23):
    box(j*.6-6.6,1.9,1.54,.42,3.4,.15,oak,'Wood')
box(0,3.8,0,14.5,.22,3.5,paper)
sign(0,2.1,1.71,8,1.52,'RECEPTION')
box(3,4.85,0,3,1.9,1.7,teal)
box(3,4.9,.86,2.7,1.4,.05,ink)
drum(-4,4.09,0,.84,.4,amber)
for x in (-21,-11):
    box(x+16,5.5,-.8,.14,3.2,.14,metal)
    box(x+16,7.1,-.8,1.6,.24,1.6,paper)
    box(x+16,6.95,-.8,1.45,.08,1.45,glow,'Neon')
for j in (-1,1):
    group('Settee',16,182+j*5,180 if j>0 else 0)
    box(0,.85,0,12,1.7,3.7,oak,'Wood')
    box(0,2.6,-1.56,12,3,.76,teal,'Fabric')
    for k in (-1,0,1):
        box(k*3.68,1.86,.27,3.6,.67,3,teal,'Fabric')
    for k in (-1,1):
        box(k*5.8,2.34,0,.55,1.5,3.6,oak,'Wood')
group('Periodicals',16,182)
box(0,1.3,0,8,.25,3,paper)
for i in (-1,1):
    box(i*3,.63,0,.24,1.25,2.8,ink)
    box(i*1.9,1.49,0,1.75,.12,2.3,teal if i<0 else amber,rot=8*i)

for who,x,z in [('npc_receptionist',-16,175),('npc_security_lobby',-8,189),('npc_applicant_bg',9,183),
                ('npc_supervisor',-22,19),('npc_researcher',23,-17),
                ('coworker_1',-12,-20),('coworker_2',-23,-17),('coworker_3',-28,-22)]:
    group('Staff marker',x,z)
    box(0,.2,0,.3,.2,.3,ink)
    tag('NpcSpawn',None,NpcId=who)
for n,(x,y,z,target) in enumerate([(0,6,41,[0,7,5]),(-10,8.4,-23,[-17,4.7,-29]),(0,6,-30,[0,6,-48])],1):
    group('Shot marker',x,z)
    box(0,y,0,.3,.2,.3,ink)
    tag('CinematicCamera',None,CinematicId='Arrival' if n<3 else 'Victory',ShotIndex=n if n<3 else 1,LookAt=target)
pathlib.Path('.local/annex.json').write_text(json.dumps(out,separators=(',',':')))
