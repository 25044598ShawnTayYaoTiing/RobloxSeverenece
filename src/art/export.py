"""Build the one integrated AFTERSHIFT place. Never write a named variant."""
from pathlib import Path
import json, os, re, subprocess, sys, tempfile

os.chdir(Path(__file__).resolve().parents[2])
output = Path("AFTERSHIFT_InternalAlpha.rbxl")
verify = sys.argv[1:] == ["--check"]
if not verify and sys.argv[1:] not in ([], ["--integrated"], [output.name], [output.name, "--integrated"]):
    sys.exit(f"Only {output} is supported. Run python src/art/export.py")
branch = subprocess.check_output(["git", "branch", "--show-current"], text=True).strip()
if branch not in {"feature/aftershift-alpha", "feature/hank-coop-migration"}:
    sys.exit("Build only from the AFTERSHIFT alpha or co-op migration worktree.")

def ensure_safe():
    if output.is_symlink() or not output.is_file() or Path(str(output) + ".lock").exists():
        sys.exit(f"Expected the existing, closed {output}. No changes made.")
    if subprocess.run(["git", "diff", "--quiet", "HEAD", "--", str(output)]).returncode:
        sys.exit("Place has local changes. Reconcile Studio edits before rebuilding.")

if not verify:
    ensure_safe()
Path(".local").mkdir(exist_ok=True)
project = Path("default.project.json").resolve(strict=True)
contract = (project.parent / "docs/GAMEPLAY_CONTRACT.md").read_text(encoding="utf-8")
schema = {}
for line in contract.splitlines():
    if not line.startswith("| `Aftershift"):
        continue
    tag, required, optional, _ = re.split(r"(?<!\\)\|", line.strip("| "))
    def fields(column):
        return dict(re.findall(r"`(\w+): ([^\x60]+)`", column))
    schema[tag.strip(" `")] = [fields(required), fields(optional)]
if len(schema) != 20:
    raise ValueError("Review GAMEPLAY_CONTRACT.md before exporting this revision")
Path(".local/contract.json").write_text(json.dumps(schema))
script = """
local fs=require("@lune/fs")
local rb=require("@lune/roblox")
local Instance,Enum,Vector3,Vector2,CFrame,Color3,UDim2=rb.Instance,rb.Enum,rb.Vector3,rb.Vector2,rb.CFrame,rb.Color3,rb.UDim2
local game=rb.deserializePlace(fs.readFile(".local/annex-source.rbxlx"))
local gameplay=true
local server=game:GetService("ServerScriptService").Server
assert((server:FindFirstChild("Services")~=nil)==gameplay, "Missing integrated services")
assert(server:FindFirstChild("Annex") and server:FindFirstChild("LiftController") and server:FindFirstChild("CabZone"))
local workspace=game:GetService("Workspace")
local l=game:GetService("Lighting")
l.Ambient=Color3.fromRGB(39,52,64)
l.GlobalShadows=true
l.OutdoorAmbient=Color3.fromRGB(45,54,66)
l.ExposureCompensation=-.92
l.Brightness=.35
l.TimeOfDay="00:00:00"
local spawn=Instance.new("SpawnLocation")
spawn.Anchored=true
spawn.Transparency=1
spawn.Size=Vector3.new(6,1,6)
spawn.CFrame=CFrame.new(0,.5,gameplay and 186 or 0)
spawn.Neutral=true
spawn.Parent=workspace
local data=require("@lune/serde").decode("json",fs.readFile(".local/annex.json"))
-- The integrated lobby owns its furniture. Retain only the original contract markers.
do
 for name,rows in pairs(data) do
  if rows[1][3]>120 then
   local markers={}
   for _,row in rows do if row[11] then table.insert(markers,row) end end
   data[name]=if #markers>0 then markers else nil
  end
 end
end
"""
script+=Path("src/art/install.txt").read_text().split("return #root")[0].replace("label.Font=Enum.Font.Code",'label.FontFace=rb.Font.new("rbxasset://fonts/families/Inconsolata.json")')
script+="""
for _,p in root:GetDescendants() do
 if p:IsA("Part") then
 p.TopSurface=Enum.SurfaceType.Smooth
 p.BottomSurface=Enum.SurfaceType.Smooth
 end
end
local bytes=rb.serializePlace(game)
local copy=rb.deserializePlace(bytes)
local tree=copy:GetService("Workspace").AFTERSHIFT
assert(#tree:GetDescendants()==#root:GetDescendants())
local count=0
for _,p in tree:GetDescendants() do
 if p:IsA("ProximityPrompt") then count+=1 end
end
assert(count==(gameplay and 27 or 28))
local expected={ClockIn=1,Terminal=1,DocumentPickup=1,DocumentDrop=1,Equipment=1,Machinery=1,Evidence=2,ClearanceCard=2,Elevator=1,OverrideConsole=1,CctvConsole=1,Camera=8,Light=48,AnomalyProp=1,PatrolNode=8,Door=gameplay and 8 or 0,LobbySpawn=gameplay and 1 or 0,LobbyQueuePod=gameplay and 3 or 0,NpcSpawn=gameplay and 8 or 0,CinematicCamera=gameplay and 3 or 0}
for kind,n in pairs(expected) do
 local found=0
 for _,obj in tree:GetDescendants() do
 if obj:HasTag("Aftershift"..kind) then found+=1 end
 end
 assert(found==n,kind.." tag count: "..found)
end
if gameplay then
 local schema=require("@lune/serde").decode("json",fs.readFile(".local/contract.json"))
 local names={npc_receptionist=true,npc_security_lobby=true,npc_applicant_bg=true,npc_supervisor=true,npc_researcher=true,coworker_1=true,coworker_2=true,coworker_3=true}
 local levels={["01 INDEX"]=1,["02 AUDIT"]=1,["03 ASSAY"]=2,["04 WATCH"]=3}
 local ids={}
 for kind in pairs(expected) do
  local tag="Aftershift"..kind
  local spec=assert(schema[tag],tag)
  for _,obj in tree:GetDescendants() do
   if not obj:HasTag(tag) then continue end
   assert(obj:IsA("BasePart") and obj.Anchored,tag)
   for idx,fields in ipairs(spec) do
    for field,typ in pairs(fields) do
     local value=obj:GetAttribute(field)
     if value==nil and idx==2 then continue end
     local valid=typeof(value)==typ or (type(value)=="string" and string.find(typ,string.char(34)..value..string.char(34),1,true))
     assert(valid and value~="",tag.."."..field)
     if field:sub(-2)=="Id" and field~="CinematicId" then
      assert(not ids[value],"Duplicate "..value)
      ids[value]=true
     end
    end
   end
   if kind=="Door" then assert(levels[obj:GetAttribute("Department")]==obj:GetAttribute("RequiredClearance")) end
   if kind=="NpcSpawn" then assert(names[obj:GetAttribute("NpcId")]) end
   if kind=="ClearanceCard" then assert(levels[obj:GetAttribute("Department")]==obj:GetAttribute("GrantClearance")) end
   if kind=="OverrideConsole" or kind=="Elevator" then assert(obj:GetAttribute("RequiredClearance")==3) end
  end
 end
 print("Validated 20 contract categories and attributes")
 local remaining={Solo=true,Public=true,Private=true}
 local staff={}
 for _,obj in tree:GetDescendants() do
 if obj:HasTag("AftershiftLobbyQueuePod") then
 local mode=obj:GetAttribute("QueueMode")
 assert(remaining[mode],"Unknown or duplicate queue mode")
 remaining[mode]=nil
 elseif obj:HasTag("AftershiftNpcSpawn") then
 local id=obj:GetAttribute("NpcId")
 assert(id and not staff[id],"Missing or duplicate NPC id")
 staff[id]=true
 elseif obj:HasTag("AftershiftDoor") then
 assert(obj:GetAttribute("OpenOffset").Y>obj.Size.Y,"Insufficient door clearance")
 end
 end
 assert(not next(remaining))
end
fs.writeFile(".local/validated.place.tmp",bytes)
print(#tree:GetDescendants(),count)
"""

with tempfile.TemporaryDirectory(dir=".local") as scratch:
    candidate = Path(scratch) / "validated.tmp"
    subprocess.run([sys.executable,'src/art/annex.py'],check=True)
    source = Path(scratch) / 'annex-source.rbxlx'
    subprocess.run(['rojo','build','-o',str(source)],check=True)
    # Keep intermediate place data private and remove it even after failed validation.
    script = script.replace(".local/validated.place.tmp", candidate.as_posix()).replace(".local/annex-source.rbxlx", source.as_posix())
    runner = Path(scratch) / "export.luau"
    runner.write_text(script, encoding="utf-8")
    subprocess.run(["lune", "run", str(runner)], check=True)
    if not verify:
        ensure_safe()
        candidate.replace(output)
        print("Updated", output)
    else:
        print("Validated without updating the place.")
