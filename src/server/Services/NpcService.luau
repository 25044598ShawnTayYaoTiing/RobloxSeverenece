--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local StoryData = require(Shared:WaitForChild("StoryData"))
local CharacterProfiles = require(Shared:WaitForChild("CharacterProfiles"))
local DeadAirAnchors = require(Shared:WaitForChild("DeadAirAnchors"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local PlayerStateService = require("./PlayerStateService")
local ShiftService = require("./ShiftService")
local LobbyService = require("./LobbyService")
local CharacterRigBuilder = require("./CharacterRigBuilder")
local NpcAnimator = require("./NpcAnimator")
local NpcRoutinePlanner = require("./NpcRoutinePlanner")
local EnemyAIService = require("./EnemyAIService")

local NpcService = {}
local recent: { [Player]: number } = {}
local dialogueTurns: { [Player]: { [string]: number } } = {}
local lastBanterAt: { [Player]: number } = {}
local banterTurns: { [Player]: { [string]: number } } = {}
local lastPhaseChangedAt = 0

local deadAirMode = false
local shiftToken = 0
local introIntercomFired = false
local coffeeTalkFired = false
local nightPhaseConn: RBXScriptConnection? = nil
local nightLayoutWatcherConn: RBXScriptConnection? = nil
local nightLayoutChildConn: RBXScriptConnection? = nil
local watchedNpcFolders: { [Instance]: { RBXScriptConnection } } = {}
local nightLayoutBound = false
local heartbeatConn: RBXScriptConnection? = nil
local seraLinModel: Model? = nil
local hookedExternalModels: { [Model]: boolean } = {}
local lastObservedNoiseAt = 0
local lastObservedNoisePos: Vector3? = nil
local SOUND_REACT_RADIUS = 18.0
local SOUND_REACT_DURATION = 1.8
local TURN_STEP_RAD = 0.65

Players.PlayerRemoving:Connect(function(player: Player)
	recent[player] = nil
	dialogueTurns[player] = nil
	lastBanterAt[player] = nil
	banterTurns[player] = nil
end)

type RoutineWaypoint = {
	pos: Vector3,
	mode: string,
	lookAt: Vector3?,
}

type DeadAirSmallTalkEntry = {
	npcId: string,
	speaker: string,
	role: string,
	text: string,
}

local DEAD_AIR_URGENT_PHASES: { [string]: boolean } = {
	Printer = true,
	Bin = true,
	Fuse = true,
	Drawer = true,
	Patch = true,
	Recall = true,
	Lock = true,
	Split = true,
	Shutter = true,
	Drain = true,
	Exit = true,
}

local DEAD_AIR_INTERCOM_FALLBACK =
	"Please step into the 01 INDEX galley for your complimentary morning pour. Quiet focus makes for gentle afternoons."

local DEAD_AIR_COFFEE_FALLBACK: { DeadAirSmallTalkEntry } = {
	{
		npcId = "coworker_1",
		speaker = "Elena Park",
		role = "Index Associate",
		text = "Funny—the carafe is always warm before the lift doors open. Try not to inhale the steam near the back vent.",
	},
	{
		npcId = "coworker_3",
		speaker = "Daria Sato",
		role = "Continuity Analyst",
		text = "Enjoy the first sip before your desk starts remembering your initials. Mornings move quickly down here.",
	},
	{
		npcId = "bg_archivist",
		speaker = "Hollis Grant",
		role = "Records Archivist",
		text = "Ben always says the machine runs quieter if you let it finish sputtering. Good luck convincing the rest of the floor.",
	},
}

local DEAD_AIR_B2_INJURED_FALLBACK: { string } = {
	"Don't talk loud—they route the desk mics straight back through the relay wall.",
	"Those two at the terminals stopped blinking twenty minutes ago. They're listening to the carrier, not us.",
	"If you break the broadcast circuit in the south bay, use the outfall hatch before the light sweeps back.",
}

local DEAD_AIR_BEN_FALLBACK: { [string]: { string } } = {
	Brew = {
		"Morning. Coffee machine's in 01 INDEX—give it a second after the red light settles.",
		"I put a fresh mug out by the galley counter. Don't worry about the hum; it always quiets down after pour.",
	},
	Pour = {
		"Almost there. I've stopped listening to the way the pipes answer when it boils.",
		"Keep your voice down near the south lift. The intercom picks up whispers right after opening chime.",
	},
	Pickup = {
		"Take the mug and grab any open green terminal in 01 INDEX. Same routine, gentle pace.",
	},
	Quota = {
		"Four clean passes and we're done for the morning. Don't linger on any sequence that sounds familiar.",
		"Funny thing—my own keyboard typed half a sentence before I sat down. Probably static.",
	},
	Transfer = {
		"I didn't ask for a promotion. Did the intercom say Night Records?",
	},
	Exit = {
		"Keep moving to the far grate—I'm right behind you. Don't look back into the light.",
	},
	default = {
		"Keep moving and stick to your station. Something on this floor repeats what we say.",
		"If my name comes off the printer, don't wait for an explanation. Pulp the duplicate.",
	},
}

local DEAD_AIR_OFFICE_FALLBACK: { [string]: { [string]: { string } } } = {
	coworker_1 = {
		Brew = {
			"First morning down? The galley coffee's in 01 INDEX—tastes like copper, but it wakes your hands up.",
			"Glad to see another badge on the floor. Ben's already waiting by the south lift.",
		},
		Pour = {
			"The brewer hums in two keys now. I've stopped asking maintenance why.",
		},
		Quota = {
			"Pick any green console in 01 INDEX. Four channels and we're clear to breathe.",
			"If a line repeats your own cadence, just mark it and keep your eyes on the desk.",
		},
		Printer = {
			"Ben's chair's still warm. Whatever came out of the 02 AUDIT printer, don't read it aloud.",
		},
		Bin = {
			"Get that transcript to the pulp bin before the next inspection pass.",
		},
		Recall = {
			"Sign back in at 01 INDEX—everybody needs to answer the roll call before the sweep catches up.",
		},
		default = {
			"Keep your posture steady along the central aisle. Floor Security listens for hurried shoes.",
			"Nobody gets promoted to Night Records without leaving their desk cold first.",
		},
	},
	coworker_3 = {
		Brew = {
			"Morning, associate. Take a breath before you grab coffee—the lift chime always lingers.",
			"Notice how the fluorescents match your pulse for the first five seconds? Perfectly normal.",
		},
		Quota = {
			"Walk, don't run between stations. Quiet mornings stay quiet when we keep our rhythm.",
		},
		Transfer = {
			"They never announce transfers during active hours. Keep your hands off the intercom.",
		},
		Watch = {
			"Check camera 08 in 04 WATCH before touching the B2 route. Count the chairs if you have to.",
		},
		default = {
			"The lower hum means the floor is listening. Wait a beat before crossing the spine.",
			"I asked where Night Records sits on the map. Everyone stared at the air vent.",
		},
	},
	bg_archivist = {
		Brew = {
			"Coffee's fresh in 01 INDEX. Enjoy it while the printers are still asleep.",
		},
		Quota = {
			"02 AUDIT is quiet this hour. That's usually a good sign—or a very polite warning.",
		},
		Printer = {
			"A misrouted print just landed in 02 AUDIT. It has Ben's voice timestamped for tomorrow.",
			"Don't leave duplicates sitting out. The pulp bin's right along the east return.",
		},
		Drawer = {
			"Try the archive drawer on the west wall. Just know the lock echoes all the way down the spine.",
		},
		Shelf = {
			"The rolling archive runs on floor tracks. Slide it clear to uncover the return-air conduit.",
		},
		Vent = {
			"One runner through the conduit—only one. Somebody has to stay ready to sign in at 01 INDEX.",
		},
		default = {
			"Half these folders carry tomorrow's stamp. I stopped correcting the dates months ago.",
			"Stay behind the walnut returns if you hear hard-soled shoes on the tile.",
		},
	},
	npc_researcher = {
		Brew = {
			"Good morning. Drink the coffee fast before it cools to room temperature—like everything else in 03 ASSAY.",
		},
		Quota = {
			"Finish your Index passes first. Once the floor shifts, you'll want to know where the receiver sits.",
		},
		Fuse = {
			"The receiver in 03 ASSAY is already humming on an open carrier. Take it carefully.",
		},
		Rack = {
			"Trace the receiver at the far rack. It's looping a recording of people who haven't called yet.",
		},
		Watch = {
			"Inspect camera 08 in 04 WATCH. There are nine open channels and only eight names on the roster.",
		},
		default = {
			"The relay equipment stays warm even on idle. Somebody keeps feeding it from below.",
			"Don't answer a broadcast that knows your voice. Cut the carrier instead.",
		},
	},
}

-- Phase-reactive ambient micro-banter across Annex 06 (weaponized politeness & quiet dread)
local PHASE_MICRO_BANTER: { [string]: { [string]: { string } } } = {
	ClockIn = {
		coworker_1 = {
			"The chime sounds softer on Mondays. Or maybe every morning is Monday down here.",
			"Did the handbook say nine tenets or ten? I only remember nine.",
		},
		coworker_2 = {
			"Tie straight, lanyard flat. Thorne notices collars before badges.",
			"Timekeeper's green light takes half a beat longer than it used to.",
		},
		coworker_3 = {
			"Please enjoy the corridor lighting equally, as orientation recommends.",
			"Notice how the air smells faintly of fresh paper right after the lift closes.",
		},
		npc_supervisor = {
			"Punctuality is the quietest form of gratitude, associates.",
			"Your Outside-Self would be pleased to see such orderly arrival posture.",
		},
		npc_researcher = {
			"Clock in cleanly. Keep your eyes on the tiles until Thorne steps back.",
		},
	},
	Routine = {
		coworker_1 = {
			"Cluster four felt heavier than the others today. I quarantined it anyway.",
			"One mineral lozenge per quarter. Somehow they still make it sound generous.",
		},
		coworker_2 = {
			"Sealed envelopes only. If the wax feels warm, don't mention it on the log.",
			"Keep your footsteps even. Tile carries straight into 04 WATCH.",
		},
		coworker_3 = {
			"Five minutes of Quiet Appreciation after quota. I picked 'Reflective' again.",
			"The lower fluorescent hum is steady. That usually means the hall is clear.",
		},
		npc_supervisor = {
			"Remember Tenet Two: enjoy each department equally. Comparison invites drift.",
			"Quarterly Mineral Lozenges are available in 02 AUDIT for compliant teams.",
		},
		npc_researcher = {
			"Finish your L1 duties so the routine log looks spotless. Then look for L2.",
		},
	},
	Anomalies = {
		coworker_1 = {
			"My terminal auto-completed my employee number before I touched the keys.",
			"Check the date stamp in 02 AUDIT. Four hundred and nineteen days isn't a typo.",
		},
		coworker_2 = {
			"I could swear that filing cabinet was two inches further left at nine o'clock.",
			"If the wall clock ticks backward again, I'm not filing a maintenance slip.",
		},
		coworker_3 = {
			"The hum just dropped half a step. Did anyone else feel the floor shift?",
			"Don't ask Thorne about Floor 09. He smiles wider when you say the number.",
		},
		npc_supervisor = {
			"Minor chronometer variance is purely subjective. Return to your assigned desk.",
			"Curiosity is merely paperwork that has not yet been filed, associate.",
		},
		npc_researcher = {
			"The Assay tanks are warm again. Get L2 clearance and calibrate EQ-01.",
			"Look at the bench logs when you reach 03 ASSAY—not the cover sheet, the margins.",
		},
		security_enforcer = {
			"Good morning, associate. Please maintain a measured pace along the spine.",
		},
	},
	Investigation = {
		coworker_1 = {
			"Subject S-0589's handwriting loops the exact way I sign my own initials.",
			"If the lifts answer down to Level 07, somebody has to check those tape banks.",
		},
		coworker_2 = {
			"Both transcripts together won't stay quiet for long. Grab L3 before moving.",
			"I checked the roster binder—half our shift numbers were scrubbed back to 01.",
		},
		coworker_3 = {
			"Dr. Kestrel's right. The Recall Ward isn't archiving files; it's archiving us.",
			"Keep an ear on the corridor tile. Floor Security never runs.",
		},
		npc_supervisor = {
			"Those sealed resignation denials are private correspondence. Leave them untouched.",
			"Your Outside-Self signed a gracious covenant. Do not embarrass them now.",
		},
		npc_researcher = {
			"Take both transcripts and ride either lift to Level 07. The reels are still intact.",
			"Once you pull the second record, Mr. Crane logs in under PROCTOR-06. Be ready.",
		},
		security_enforcer = {
			"Floor Security is conducting a routine corridor inspection. Remain visible.",
		},
	},
	Lockdown = {
		coworker_1 = {
			"Protocol 06-Omega is active. Crouch behind the walnut partitions if you hear shoes.",
			"Keep off the camera cones in the spine—PROCTOR-06 checks 04 WATCH relays first.",
		},
		coworker_2 = {
			"Mr. Crane's walking the central corridor. Loop the cameras from 04 WATCH if you can.",
			"Rear bulkheads are sealed, but the main doors still open to L3 clearance.",
		},
		coworker_3 = {
			"Steady breath. Pull OVR-04 in 04 WATCH and watch the doorway while it cycles.",
			"Wait for the footsteps to fade past the corner before crossing the spine.",
		},
		npc_supervisor = {
			"Protocol 06-Omega has been lovingly enacted. Please wait calmly for Mr. Crane.",
			"Resisting recalibration only makes tomorrow's orientation more tiring.",
		},
		npc_researcher = {
			"He doesn't pursue below Annex 06. If you're cornered, use the lifts to reset.",
			"Get to 04 WATCH and pull the Exterior Override. I'll keep the terminal open.",
		},
		security_enforcer = {
			"Associate, please step into the light. Reconditioning is painless when you hold still.",
			"PROCTOR-06 logging corridor sweep. There is no need to hurry.",
		},
	},
	Escape = {
		coworker_1 = {
			"North Lift 06 is cycling open. Stay together and clear the corner cleanly.",
		},
		coworker_2 = {
			"Exterior Override confirmed. Move to the north spine—don't look back.",
		},
		coworker_3 = {
			"Lift 06 doors are holding. Step inside before Thorne resets the shaft.",
		},
		npc_supervisor = {
			"Associate, step away from Lift 06. You have not been cleared for daylight.",
		},
		npc_researcher = {
			"Take the ledger up. Don't let your Outside-Self sign another Shift 01.",
		},
		security_enforcer = {
			"Please pause at the threshold. The lift is not scheduled for surface transit.",
		},
	},
}

type NpcAgent = {
	id: string,
	employeeId: string?,
	name: string,
	promptName: string,
	role: string,
	zone: string, -- "Lobby" | "Story"
	isCoworker: boolean,
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	waypoints: { Vector3 },
	routine: { RoutineWaypoint }?,
	routineState: NpcRoutinePlanner.RoutineState?,
	soundReactUntil: number?,
	walkSpeed: number?,
	waypointIdx: number,
	nextMoveAt: number,
	moveDeadline: number?,
	arrivedAtWaypoint: boolean?,
	lines: { [string]: string },
	altLines: { [string]: { string } }?,
}

local npcFolder: Folder? = nil
local staffAgents: { NpcAgent } = {}
local coworkerAgents: { NpcAgent } = {}
local officeAgents: { NpcAgent } = {}
local remotes: Remotes.RemoteMap? = nil
local coffeeTalkIdx = 0

local function getDeadAirDialogue(): any
	return (StoryData :: any).DEAD_AIR_DIALOGUE
end

local function extractStringList(entry: any, phase: string): { string }?
	if entry == nil then
		return nil
	end
	if typeof(entry) == "string" then
		return { entry }
	end
	if typeof(entry) ~= "table" then
		return nil
	end
	if typeof(entry[1]) == "string" then
		local out: { string } = {}
		for _, v in ipairs(entry) do
			if typeof(v) == "string" and #v > 0 then
				table.insert(out, v)
			end
		end
		if #out > 0 then
			return out
		end
		return nil
	end
	local phased = entry[phase] or entry["default"] or entry["Default"] or entry["lines"]
	if phased ~= nil then
		return extractStringList(phased, phase)
	end
	return nil
end

local function getDeadAirLobbyLines(agentId: string, phase: string): { string }?
	local deadAir = getDeadAirDialogue()
	if typeof(deadAir) ~= "table" or typeof(deadAir.lobby) ~= "table" then
		return nil
	end
	return extractStringList(deadAir.lobby[agentId], phase)
end

local function getDeadAirBenLines(phase: string): { string }
	local deadAir = getDeadAirDialogue()
	if typeof(deadAir) == "table" then
		local raw = deadAir.benVale or deadAir.ben
		if raw == nil and typeof(deadAir.coworkers) == "table" then
			raw = deadAir.coworkers.coworker_2 or deadAir.coworkers.benVale
		end
		if raw == nil and typeof(deadAir.office) == "table" then
			raw = deadAir.office.coworker_2
		end
		local list = extractStringList(raw, phase)
		if list then
			return list
		end
	end
	return DEAD_AIR_BEN_FALLBACK[phase] or DEAD_AIR_BEN_FALLBACK.default
end

local function getDeadAirOfficeLines(agentId: string, phase: string): { string }
	local deadAir = getDeadAirDialogue()
	if typeof(deadAir) == "table" then
		local raw: any = nil
		if typeof(deadAir.coworkers) == "table" then
			raw = deadAir.coworkers[agentId]
		end
		if raw == nil and typeof(deadAir.office) == "table" then
			raw = deadAir.office[agentId]
		end
		local list = extractStringList(raw, phase)
		if list then
			return list
		end
	end
	local fallbackMap = DEAD_AIR_OFFICE_FALLBACK[agentId]
	if fallbackMap then
		return fallbackMap[phase] or fallbackMap.default
	end
	return { "Stay on schedule and keep your voice low near the central spine." }
end

local function getDeadAirB2InjuredLines(phase: string): { string }
	local deadAir = getDeadAirDialogue()
	if typeof(deadAir) == "table" and typeof(deadAir.b2Injured) == "table" then
		local list = extractStringList(deadAir.b2Injured.lines or deadAir.b2Injured, phase)
		if list then
			return list
		end
	end
	return DEAD_AIR_B2_INJURED_FALLBACK
end

local function getDeadAirIntroIntercom(): string
	local deadAir = getDeadAirDialogue()
	if typeof(deadAir) == "table" then
		if typeof(deadAir.intercom) == "table" and typeof(deadAir.intercom.arrivalFollowup) == "string" then
			return deadAir.intercom.arrivalFollowup
		end
		local raw = deadAir.brewIntercom or deadAir.introIntercom or deadAir.arrivalIntercom or deadAir.intercom
		local list = extractStringList(raw, "Brew")
		if list and list[1] then
			return list[1]
		end
	end
	return DEAD_AIR_INTERCOM_FALLBACK
end

local function getDeadAirCoffeeSmallTalk(): DeadAirSmallTalkEntry
	coffeeTalkIdx += 1
	local deadAir = getDeadAirDialogue()
	if typeof(deadAir) == "table" and typeof(deadAir.coffeeSmallTalk) == "table" then
		local pool = deadAir.coffeeSmallTalk
		if #pool > 0 then
			local entry = pool[((coffeeTalkIdx - 1) % #pool) + 1]
			if typeof(entry) == "string" and #entry > 0 then
				local fallback = DEAD_AIR_COFFEE_FALLBACK[((coffeeTalkIdx - 1) % #DEAD_AIR_COFFEE_FALLBACK) + 1]
				return {
					npcId = fallback.npcId,
					speaker = fallback.speaker,
					role = fallback.role,
					text = entry,
				}
			elseif typeof(entry) == "table" and typeof(entry.text) == "string" and #entry.text > 0 then
				local fallback = DEAD_AIR_COFFEE_FALLBACK[((coffeeTalkIdx - 1) % #DEAD_AIR_COFFEE_FALLBACK) + 1]
				return {
					npcId = if typeof(entry.npcId) == "string" then entry.npcId else fallback.npcId,
					speaker = if typeof(entry.speaker) == "string" then entry.speaker else fallback.speaker,
					role = if typeof(entry.role) == "string" then entry.role else fallback.role,
					text = entry.text,
				}
			end
		end
	end
	return DEAD_AIR_COFFEE_FALLBACK[((coffeeTalkIdx - 1) % #DEAD_AIR_COFFEE_FALLBACK) + 1]
end

local function getLivingStoryPlayers(): { Player }
	local out: { Player } = {}
	for _, rec in ipairs(PlayerStateService.getAll()) do
		if
			rec.player.Parent == Players
			and not LobbyService.isPlayerInLobby(rec.player)
			and rec.alive
			and not rec.escaped
		then
			table.insert(out, rec.player)
		end
	end
	return out
end

local function ensureNpcFolder(): Folder
	if npcFolder and npcFolder.Parent then
		return npcFolder
	end
	local existing = workspace:FindFirstChild("AftershiftNPCs")
	if existing and existing:IsA("Folder") then
		npcFolder = existing
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = "AftershiftNPCs"
	f.Parent = workspace
	npcFolder = f
	return f
end

local function findTaggedSpawn(npcId: string, fallback: Vector3): Vector3
	for _, inst in ipairs(CollectionService:GetTagged(Constants.TAGS.NpcSpawn)) do
		if inst:IsA("BasePart") and tostring(inst:GetAttribute("NpcId") or "") == npcId then
			return inst.Position + Vector3.new(0, 3.2, 0)
		end
	end
	return fallback
end

local function resolveDialoguePool(agent: NpcAgent, phase: string): { string }
	if deadAirMode then
		if agent.zone == "Lobby" then
			local override = getDeadAirLobbyLines(agent.id, phase)
			if override and #override > 0 then
				return override
			end
		elseif agent.id == "b2_injured_sera" then
			return getDeadAirB2InjuredLines(phase)
		elseif agent.id == "coworker_2" then
			return getDeadAirBenLines(phase)
		elseif agent.zone == "Story" then
			return getDeadAirOfficeLines(agent.id, phase)
		end
	end

	local baseLine = agent.lines[phase] or agent.lines["Routine"] or agent.lines["Lobby"] or "Stay on schedule."
	local pool: { string } = { baseLine }
	if agent.altLines then
		local extras = agent.altLines[phase]
		if extras then
			for _, extra in ipairs(extras) do
				table.insert(pool, extra)
			end
		end
	end
	return pool
end

local function hasSpeakPrompt(rootPart: BasePart): boolean
	if rootPart:FindFirstChild("NpcDialoguePrompt") then
		return true
	end
	for _, child in ipairs(rootPart:GetChildren()) do
		if child:IsA("ProximityPrompt") and child.ActionText == "Speak" then
			return true
		end
	end
	return false
end

-- Clean ProximityPrompt only ("E" · "Officer Rook" · "Speak"); zero floating BillboardGui nameplates
local function attachDialoguePrompt(
	agent: NpcAgent,
	forceCustom: boolean?,
	customLinesFn: ((phase: string) -> { string })?
)
	if hasSpeakPrompt(agent.root) then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "NpcDialoguePrompt"
	prompt.ActionText = "Speak"
	if forceCustom or deadAirMode or agent.zone == "Lobby" then
		prompt.Style = Enum.ProximityPromptStyle.Custom
	end
	prompt.ObjectText = agent.promptName
	prompt.HoldDuration = 0.08
	if agent.zone == "Lobby" then
		prompt.MaxActivationDistance = 10
		prompt.RequiresLineOfSight = false
	elseif deadAirMode then
		prompt.MaxActivationDistance = 9
		prompt.RequiresLineOfSight = false
	else
		prompt.MaxActivationDistance = 6
		prompt.RequiresLineOfSight = true
	end
	prompt.Parent = agent.root

	prompt.Triggered:Connect(function(player: Player)
		if not remotes then
			return
		end
		local waiting = LobbyService.isPlayerInLobby(player)
		if waiting ~= (agent.zone == "Lobby") then
			return
		end
		local phase: string
		if waiting then
			phase = "Lobby"
		elseif deadAirMode then
			phase = tostring(workspace:GetAttribute("NightPhase") or "Lobby")
		else
			phase = ShiftService.getPhase()
		end
		local rec = PlayerStateService.get(player)
		if not waiting and (not rec or not rec.alive or rec.escaped) then
			return
		end

		local pool = if customLinesFn then customLinesFn(phase) else resolveDialoguePool(agent, phase)
		if #pool == 0 then
			return
		end

		local perPlayer = dialogueTurns[player]
		if not perPlayer then
			perPlayer = {}
			dialogueTurns[player] = perPlayer
		end
		local turnKey = agent.id .. "_" .. phase
		local nextTurn = (perPlayer[turnKey] or 0) + 1
		perPlayer[turnKey] = nextTurn
		local line = pool[((nextTurn - 1) % #pool) + 1]

		local char = player.Character
		local pRoot = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local now = os.clock()
		if
			not pRoot
			or not hum
			or hum.Health <= 0
			or not prompt.Enabled
			or agent.humanoid.Health <= 0
			or (pRoot.Position - agent.root.Position).Magnitude > prompt.MaxActivationDistance + 1
			or now - (recent[player] or -10) < 2.5
		then
			return
		end
		recent[player] = now
		agent.model:SetAttribute("LookAt", pRoot.Position)
		if agent.id ~= "b2_injured_sera" then
			NpcAnimator.triggerTemporaryMode(agent.model, "Talk", 4.5)
		end

		local urgent = if deadAirMode
			then (DEAD_AIR_URGENT_PHASES[phase] == true)
			else (phase == "Lockdown" or phase == "Escape")

		remotes.DialogueCue:FireClient(player, {
			speaker = agent.name,
			role = agent.role,
			text = line,
			duration = 5.2,
			urgent = urgent,
			npcId = agent.id,
			lineKey = phase,
		})
	end)
end

local function isWiredDeskWorker(model: Model): boolean
	return string.find(model.Name, "Listener ", 1, true) ~= nil
end

local function hookExternalNpcModel(inst: Instance)
	if not inst:IsA("Model") or hookedExternalModels[inst] then
		return
	end
	if isWiredDeskWorker(inst) then
		hookedExternalModels[inst] = true
		inst:SetAttribute("WiredDeskWorker", true)
		NpcAnimator.setBaseMode(inst, "Work")
		return
	end
	local profileId = tostring(inst:GetAttribute("ProfileId") or "")
	if inst.Name == "NPC_Ben Vale" or inst.Name == "Ben Vale" or profileId == "coworker_2" then
		local root = inst:FindFirstChild("HumanoidRootPart")
		local hum = inst:FindFirstChildOfClass("Humanoid")
		if not root or not root:IsA("BasePart") or not hum then
			return
		end
		hookedExternalModels[inst] = true
		if hasSpeakPrompt(root) then
			return
		end
		local benAgent: NpcAgent = {
			id = "coworker_2",
			employeeId = "M-0602",
			name = "Ben Vale",
			promptName = "Ben Vale",
			role = "Index Associate",
			zone = "Story",
			isCoworker = true,
			model = inst,
			humanoid = hum,
			root = root,
			waypoints = {},
			routine = nil,
			walkSpeed = nil,
			waypointIdx = 1,
			nextMoveAt = 0,
			arrivedAtWaypoint = true,
			lines = {},
			altLines = nil,
		}
		attachDialoguePrompt(benAgent, true, function(phase: string): { string }
			return getDeadAirBenLines(phase)
		end)
	end
end

local function wrapAngle(angle: number): number
	return math.atan2(math.sin(angle), math.cos(angle))
end

local function stepRootYawToward(root: BasePart, targetPos: Vector3, maxStepRad: number)
	local toTarget = targetPos - root.Position
	local flatSq = toTarget.X * toTarget.X + toTarget.Z * toTarget.Z
	if flatSq < 0.04 then
		return
	end
	local look = root.CFrame.LookVector
	local curYaw = math.atan2(-look.X, -look.Z)
	local goalYaw = math.atan2(-toTarget.X, -toTarget.Z)
	local delta = wrapAngle(goalYaw - curYaw)
	if math.abs(delta) < 0.05 then
		return
	end
	local step = math.clamp(delta, -maxStepRad, maxStepRad)
	root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, curYaw + step, 0)
end

local function cleanupDuplicateModels(folder: Folder, names: { [string]: boolean })
	for _, child in ipairs(folder:GetChildren()) do
		if child:IsA("Model") then
			local stripped = string.gsub(child.Name, "^NPC_", "")
			if names[child.Name] or names[stripped] then
				child:Destroy()
			end
		end
	end
end

local function resolveAnchorCFrame(anchorId: string, fallbackPos: Vector3, fallbackLook: Vector3?): CFrame
	local pos, look = DeadAirAnchors.resolveAnchor(anchorId)
	local usePos = pos or fallbackPos
	local useLook = look or fallbackLook
	if useLook then
		local flat = Vector3.new(useLook.X, usePos.Y, useLook.Z)
		if (flat - usePos).Magnitude > 0.05 then
			return CFrame.lookAt(usePos, flat)
		end
	end
	return CFrame.new(usePos)
end

local function hasPopulatedNightLayout(): boolean
	local layout = workspace:FindFirstChild("NightLayout")
	return layout ~= nil and layout:FindFirstChild("Recall.SeraBench") ~= nil
end

local function watchNpcFolder(folder: Instance)
	if watchedNpcFolders[folder] then
		return
	end
	local conns: { RBXScriptConnection } = {}
	table.insert(
		conns,
		folder.ChildAdded:Connect(function(child: Instance)
			task.defer(function()
				hookExternalNpcModel(child)
			end)
		end)
	)
	table.insert(
		conns,
		folder.Destroying:Connect(function()
			local existing = watchedNpcFolders[folder]
			if existing then
				for _, conn in ipairs(existing) do
					conn:Disconnect()
				end
				watchedNpcFolders[folder] = nil
			end
		end)
	)
	watchedNpcFolders[folder] = conns
	for _, child in ipairs(folder:GetChildren()) do
		hookExternalNpcModel(child)
	end
end

local function spawnDeadAirOfficeAndB2()
	for _, agent in ipairs(officeAgents) do
		if agent.model.Parent then
			agent.model:Destroy()
		end
	end
	table.clear(officeAgents)

	if seraLinModel and seraLinModel.Parent then
		seraLinModel:Destroy()
	end
	seraLinModel = nil

	nightLayoutBound = hasPopulatedNightLayout()
	local folder = ensureNpcFolder()
	cleanupDuplicateModels(folder, {
		["Elena Park"] = true,
		["Daria Sato"] = true,
		["Hollis Grant"] = true,
		["Dr. Nadia Kestrel"] = true,
		["Sera Lin"] = true,
	})

	local defaultRoutines = NpcRoutinePlanner.buildDefaultRoutines()
	local now = os.clock()

	-- Level 06 interactive coworkers (Ben Vale is owned by NightFloor and hooked dynamically below)
	local orderedIds = { "coworker_1", "coworker_3", "bg_archivist", "npc_researcher" }
	for _, npcId in ipairs(orderedIds) do
		local spec = defaultRoutines[npcId]
		if not spec or #spec.waypoints == 0 then
			continue
		end
		local first = spec.waypoints[1]
		local startPos = NpcRoutinePlanner.toVector3(first.pos)
		local startLook = if first.lookAt then NpcRoutinePlanner.toVector3(first.lookAt) else nil

		local built = CharacterRigBuilder.buildCorporateR6(spec.name, spec.npcId, startPos, folder)
		if startLook then
			built.model:PivotTo(CFrame.lookAt(startPos, Vector3.new(startLook.X, startPos.Y, startLook.Z)))
		end
		built.humanoid.WalkSpeed = spec.speed
		NpcAnimator.setBaseMode(built.model, first.mode)
		if startLook then
			built.model:SetAttribute("LookAt", startLook)
		end

		local waypoints: { Vector3 } = {}
		local compatRoutine: { RoutineWaypoint } = {}
		for _, wp in ipairs(spec.waypoints) do
			local wpPos = NpcRoutinePlanner.toVector3(wp.pos)
			local wpLook = if wp.lookAt then NpcRoutinePlanner.toVector3(wp.lookAt) else nil
			table.insert(waypoints, wpPos)
			table.insert(compatRoutine, {
				pos = wpPos,
				mode = wp.mode :: string,
				lookAt = wpLook,
			})
		end

		local state = NpcRoutinePlanner.createState(spec, now)
		local agent: NpcAgent = {
			id = spec.npcId,
			employeeId = spec.employeeId,
			name = spec.name,
			promptName = spec.name,
			role = spec.role,
			zone = "Story",
			isCoworker = true,
			model = built.model,
			humanoid = built.humanoid,
			root = built.root,
			waypoints = waypoints,
			routine = compatRoutine,
			routineState = state,
			soundReactUntil = nil,
			walkSpeed = spec.speed,
			waypointIdx = 1,
			nextMoveAt = state.nextMoveAt,
			moveDeadline = nil,
			arrivedAtWaypoint = true,
			lines = {},
			altLines = nil,
		}
		attachDialoguePrompt(agent, true)
		table.insert(officeAgents, agent)
	end

	-- B2 injured coworker Sera Lin seated on the west observation bench facing +X
	local seraCf = resolveAnchorCFrame("Recall.SeraBench", Vector3.new(-14, -19.8, 0), Vector3.new(0, -19.8, 0))
	local seraBuilt = CharacterRigBuilder.buildCorporateR6("Sera Lin", "npc_applicant_bg", seraCf.Position, folder)
	seraBuilt.root.Anchored = true
	seraBuilt.model:PivotTo(seraCf)
	seraBuilt.model:SetAttribute("Posture", "Injured")
	NpcAnimator.setBaseMode(seraBuilt.model, "Injured")
	seraLinModel = seraBuilt.model

	local deadAir = getDeadAirDialogue()
	local b2Role = "Relay Technician"
	if
		typeof(deadAir) == "table"
		and typeof(deadAir.b2Injured) == "table"
		and typeof(deadAir.b2Injured.role) == "string"
	then
		b2Role = deadAir.b2Injured.role
	end
	local seraAgent: NpcAgent = {
		id = "b2_injured_sera",
		employeeId = nil,
		name = "Sera Lin",
		promptName = "Sera Lin",
		role = b2Role,
		zone = "Story",
		isCoworker = false,
		model = seraBuilt.model,
		humanoid = seraBuilt.humanoid,
		root = seraBuilt.root,
		waypoints = { seraCf.Position },
		routine = nil,
		routineState = nil,
		soundReactUntil = nil,
		walkSpeed = nil,
		waypointIdx = 1,
		nextMoveAt = 0,
		arrivedAtWaypoint = true,
		lines = {},
		altLines = nil,
	}
	attachDialoguePrompt(seraAgent, true, function(phase: string): { string }
		return getDeadAirB2InjuredLines(phase)
	end)

	-- Tag wired B2 desk workers (Listener 1/2) silent and attach Ben Vale's Custom prompt
	watchNpcFolder(folder)
end

local function bindNightLayoutWatcher()
	if nightLayoutWatcherConn then
		nightLayoutWatcherConn:Disconnect()
		nightLayoutWatcherConn = nil
	end
	if nightLayoutChildConn then
		nightLayoutChildConn:Disconnect()
		nightLayoutChildConn = nil
	end

	local function rebindWhenReady(layout: Instance)
		if hasPopulatedNightLayout() then
			if nightLayoutChildConn then
				nightLayoutChildConn:Disconnect()
				nightLayoutChildConn = nil
			end
			if not nightLayoutBound then
				spawnDeadAirOfficeAndB2()
			end
			return
		end
		if nightLayoutChildConn then
			nightLayoutChildConn:Disconnect()
		end
		nightLayoutChildConn = layout.ChildAdded:Connect(function(anchor: Instance)
			if anchor.Name == "Recall.SeraBench" then
				task.defer(function()
					if layout.Parent == workspace and hasPopulatedNightLayout() then
						if nightLayoutChildConn then
							nightLayoutChildConn:Disconnect()
							nightLayoutChildConn = nil
						end
						spawnDeadAirOfficeAndB2()
					end
				end)
			end
		end)
	end

	local existingLayout = workspace:FindFirstChild("NightLayout")
	if existingLayout and not nightLayoutBound then
		rebindWhenReady(existingLayout)
	end

	nightLayoutWatcherConn = workspace.ChildAdded:Connect(function(child: Instance)
		if child.Name == "AftershiftNPCs" then
			task.defer(function()
				if child.Parent == workspace then
					watchNpcFolder(child)
				end
			end)
		elseif child.Name == "NightLayout" then
			nightLayoutBound = false
			task.defer(function()
				if child.Parent == workspace then
					rebindWhenReady(child)
				end
			end)
		end
	end)
end

local function bindDeadAirPhaseBeats()
	if nightPhaseConn then
		nightPhaseConn:Disconnect()
		nightPhaseConn = nil
	end

	local function onPhase(phase: string)
		if phase == "Lobby" or phase == "Lift" then
			shiftToken += 1
			introIntercomFired = false
			coffeeTalkFired = false
			table.clear(dialogueTurns)
			local resetNow = os.clock()
			for _, agent in ipairs(officeAgents) do
				agent.soundReactUntil = nil
				agent.model:SetAttribute("Turning", false)
				agent.model:SetAttribute("TurnTarget", nil)
				if agent.routineState then
					NpcRoutinePlanner.resetRoutine(agent.routineState, resetNow)
					NpcAnimator.setBaseMode(agent.model, agent.routineState.activeMode)
					if agent.routineState.targetLookAt then
						agent.model:SetAttribute("LookAt", NpcRoutinePlanner.toVector3(agent.routineState.targetLookAt))
					end
				end
			end
			return
		end
		if phase == "Won" or phase == "Lost" then
			shiftToken += 1
			return
		end

		if phase == "Brew" and not introIntercomFired then
			introIntercomFired = true
			local token = shiftToken
			task.delay(4.8, function()
				if token ~= shiftToken or not remotes then
					return
				end
				if tostring(workspace:GetAttribute("NightPhase") or "") ~= "Brew" then
					return
				end
				local text = getDeadAirIntroIntercom()
				for _, player in ipairs(getLivingStoryPlayers()) do
					remotes.DialogueCue:FireClient(
						player,
						(
								{
									speaker = "Lift intercom",
									role = "Intercom",
									text = text,
									duration = 5.4,
									urgent = false,
									npcId = "lift_pa",
									lineKey = "Brew_intercom",
									cueId = "pa.arrival_followup",
								} :: any
							) :: Types.DialogueCuePayload
					)
				end
			end)
		elseif phase == "Pour" and not coffeeTalkFired then
			coffeeTalkFired = true
			local token = shiftToken
			task.delay(3.2, function()
				if token ~= shiftToken or not remotes then
					return
				end
				local currentPhase = tostring(workspace:GetAttribute("NightPhase") or "")
				if currentPhase ~= "Pour" and currentPhase ~= "Pickup" then
					return
				end
				local living = getLivingStoryPlayers()
				if #living == 0 then
					return
				end
				local entry = getDeadAirCoffeeSmallTalk()
				local speakerAgent: NpcAgent? = nil
				for _, agent in ipairs(officeAgents) do
					if agent.id == entry.npcId and agent.model.Parent and agent.humanoid.Health > 0 then
						speakerAgent = agent
						break
					end
				end
				if speakerAgent then
					local lookTarget = select(1, DeadAirAnchors.resolveAnchor("Index.Galley"))
					local nearestDist = math.huge
					for _, p in ipairs(living) do
						local char = p.Character
						local pRoot = char and char:FindFirstChild("HumanoidRootPart")
						if pRoot and pRoot:IsA("BasePart") then
							local d = (pRoot.Position - speakerAgent.root.Position).Magnitude
							if d < nearestDist then
								nearestDist = d
								lookTarget = pRoot.Position
							end
						end
					end
					speakerAgent.model:SetAttribute("LookAt", lookTarget)
					NpcAnimator.triggerTemporaryMode(speakerAgent.model, "Talk", 4.5)
				end
				for _, player in ipairs(living) do
					remotes.DialogueCue:FireClient(
						player,
						(
								{
									speaker = entry.speaker,
									role = entry.role,
									text = entry.text,
									duration = 5.0,
									urgent = false,
									npcId = entry.npcId,
									lineKey = "Pour_smalltalk",
									cueId = "office.coffee_smalltalk",
								} :: any
							) :: Types.DialogueCuePayload
					)
				end
			end)
		end
	end

	nightPhaseConn = workspace:GetAttributeChangedSignal("NightPhase"):Connect(function()
		onPhase(tostring(workspace:GetAttribute("NightPhase") or "Lobby"))
	end)
end

local function spawnCorporateStaff(lobbyOnly: boolean?)
	for _, agent in ipairs(staffAgents) do
		if agent.model.Parent then
			agent.model:Destroy()
		end
	end
	table.clear(staffAgents)

	local folder = ensureNpcFolder()
	local cleanupNames: { [string]: boolean } = {}
	for _, spec in ipairs(StoryData.CORPORATE_NPCS) do
		if not lobbyOnly or spec.zone == "Lobby" then
			cleanupNames[spec.name] = true
		end
	end
	cleanupDuplicateModels(folder, cleanupNames)

	local defaultRoutines = NpcRoutinePlanner.buildDefaultRoutines()
	local now = os.clock()

	for _, spec in ipairs(StoryData.CORPORATE_NPCS) do
		if lobbyOnly and spec.zone ~= "Lobby" then
			continue
		end
		local fallback = Vector3.new(spec.position[1], spec.position[2], spec.position[3])
		local pos = findTaggedSpawn(spec.id, fallback)
		local profile = CharacterProfiles.BY_ID[spec.id]
		local idlePose = if profile then profile.idlePose else "Idle"
		local promptName = if profile then profile.promptName else spec.name

		-- Position Lobby staff cleanly inside the soaring Open Glass Atrium via DeadAirAnchors
		local initialCf: CFrame
		if spec.id == "npc_receptionist" then
			-- Clara Vance behind the minimalist dark-slate reception desk facing incoming arrivals (+Z)
			initialCf = resolveAnchorCFrame("Lobby.Clara", Vector3.new(0, 4.1, 177.2), Vector3.new(0, 4.1, 198))
		elseif spec.id == "npc_security_lobby" then
			-- Officer Gideon Rook standing guard in the open atrium left of reception
			initialCf = resolveAnchorCFrame("Lobby.Rook", Vector3.new(-14.5, 4.1, 185.0), Vector3.new(-2, 4.1, 198))
		elseif spec.id == "npc_applicant_bg" then
			-- Toby Mercer standing quietly near the east glass curtain wall
			initialCf = resolveAnchorCFrame("Lobby.Toby", Vector3.new(22.0, 4.1, 176.0), Vector3.new(0, 4.1, 176.0))
		elseif spec.id == "bg_applicant_2" then
			-- Mina Cho waiting near the east glass wall
			initialCf = resolveAnchorCFrame("Lobby.Mina", Vector3.new(25.5, 4.1, 188), Vector3.new(0, 4.1, 188))
		else
			initialCf = CFrame.new(pos)
		end

		local built = CharacterRigBuilder.buildCorporateR6(spec.name, spec.id, initialCf.Position, folder)
		built.model:PivotTo(initialCf)
		NpcAnimator.setBaseMode(built.model, idlePose)

		local waypoints = { initialCf.Position }
		local routineState: NpcRoutinePlanner.RoutineState? = nil
		local walkSpeed: number? = nil
		if spec.id == "npc_supervisor" then
			waypoints = {
				pos,
				pos + Vector3.new(3.2, 0, -2.5),
				pos + Vector3.new(-3.0, 0, 2.5),
			}
		elseif spec.id == "npc_security_lobby" then
			local rookRoutine = defaultRoutines["npc_security_lobby"]
			if rookRoutine then
				routineState = NpcRoutinePlanner.createState(rookRoutine, now)
				walkSpeed = rookRoutine.speed
				built.humanoid.WalkSpeed = rookRoutine.speed
				table.clear(waypoints)
				for _, wp in ipairs(rookRoutine.waypoints) do
					table.insert(waypoints, NpcRoutinePlanner.toVector3(wp.pos))
				end
			else
				waypoints = {
					Vector3.new(-14.5, 4.1, 185.0),
					Vector3.new(-16.5, 4.1, 175.0),
				}
			end
		elseif spec.id == "npc_researcher" then
			waypoints = {
				pos,
				pos + Vector3.new(-2.8, 0, 2.2),
			}
		end

		local agent: NpcAgent = {
			id = spec.id,
			employeeId = nil,
			name = spec.name,
			promptName = promptName,
			role = spec.role,
			zone = spec.zone,
			isCoworker = false,
			model = built.model,
			humanoid = built.humanoid,
			root = built.root,
			waypoints = waypoints,
			routine = nil,
			routineState = routineState,
			soundReactUntil = nil,
			walkSpeed = walkSpeed,
			waypointIdx = 1,
			nextMoveAt = if routineState then routineState.nextMoveAt else (os.clock() + math.random(4, 8)),
			lines = spec.lines,
			altLines = spec.altLines,
		}
		attachDialoguePrompt(agent)
		table.insert(staffAgents, agent)
	end
end

function NpcService.reconcileDepartment()
	local activeHumans = ShiftService.getActiveHumanCount()
	local neededAi = if ShiftService.getMode() == "Story"
		then math.max(0, Constants.DEPARTMENT_SIZE - activeHumans)
		else 0

	while #coworkerAgents > neededAi do
		local removed = table.remove(coworkerAgents)
		if removed then
			if removed.model.Parent then
				removed.model:Destroy()
			end
		end
	end

	local folder = ensureNpcFolder()
	while #coworkerAgents < neededAi do
		local idx = #coworkerAgents + 1
		local spec = StoryData.AI_COWORKERS[idx]
		if not spec then
			break
		end
		local profileId = "coworker_" .. tostring(idx)
		local fallback = Vector3.new(spec.homePos[1], spec.homePos[2], spec.homePos[3])
		local pos = findTaggedSpawn(profileId, fallback)
		local profile = CharacterProfiles.BY_ID[profileId]
		local idlePose = if profile then profile.idlePose else "Work"
		local promptName = if profile then profile.promptName else spec.name

		local built = CharacterRigBuilder.buildCorporateR6(spec.name, profileId, pos, folder)
		NpcAnimator.setBaseMode(built.model, idlePose)

		local waypoints = {
			pos,
			pos + Vector3.new(2.5, 0, 2.5),
			pos + Vector3.new(-2.5, 0, -2.0),
		}

		local agent: NpcAgent = {
			id = profileId,
			employeeId = spec.employeeId,
			name = spec.name,
			promptName = promptName,
			role = spec.role,
			zone = "Story",
			isCoworker = true,
			model = built.model,
			humanoid = built.humanoid,
			root = built.root,
			waypoints = waypoints,
			waypointIdx = 1,
			nextMoveAt = os.clock() + math.random(3, 7),
			lines = spec.lines,
			altLines = spec.altLines,
		}
		attachDialoguePrompt(agent)
		table.insert(coworkerAgents, agent)
	end
end

function NpcService.buildDepartmentRoster(): { Types.DepartmentMemberView }
	local roster: { Types.DepartmentMemberView } = {}
	for _, rec in ipairs(PlayerStateService.getAll()) do
		if not LobbyService.isPlayerInLobby(rec.player) then
			table.insert(roster, {
				employeeId = rec.employeeId,
				displayName = rec.player.DisplayName,
				clearance = rec.clearance,
				alive = rec.alive,
				escaped = rec.escaped,
				isAi = false,
			})
		end
	end
	for _, ai in ipairs(coworkerAgents) do
		table.insert(roster, {
			employeeId = ai.employeeId or "M-06AI",
			displayName = ai.name .. " [AI]",
			clearance = 1,
			alive = ai.humanoid.Health > 0,
			escaped = ShiftService.getPhase() == "Victory",
			isAi = true,
		})
	end
	return roster
end

local function pickNextBanterLine(player: Player, phase: string, speakerId: string, lines: { string }): string?
	if #lines == 0 then
		return nil
	end
	local perPlayer = banterTurns[player]
	if not perPlayer then
		perPlayer = {}
		banterTurns[player] = perPlayer
	end
	local key = speakerId .. "_" .. phase
	local nextTurn = (perPlayer[key] or 0) + 1
	perPlayer[key] = nextTurn
	return lines[((nextTurn - 1) % #lines) + 1]
end

local function tryEmitAmbientBanter(now: number, phase: string)
	if not remotes then
		return
	end
	if ShiftService.getMode() ~= "Story" then
		return
	end
	-- Keep a quiet window after phase transitions so PHASE_BEATS / Arrival speech stay uncrowded
	if now - lastPhaseChangedAt < 12.0 then
		return
	end
	local phasePool = PHASE_MICRO_BANTER[phase]
	if not phasePool then
		return
	end

	local craneModel = workspace:FindFirstChild("MrCrane")
	local craneRoot: BasePart? = if craneModel and craneModel:IsA("Model")
		then craneModel:FindFirstChild("HumanoidRootPart") :: BasePart?
		else nil

	for _, rec in ipairs(PlayerStateService.getAll()) do
		local player = rec.player
		if
			not LobbyService.isPlayerInLobby(player)
			and rec.alive
			and not rec.escaped
			and now - (lastBanterAt[player] or 0) >= 28.0
			and now - (recent[player] or -10) >= 9.0
		then
			local char = player.Character
			local pRoot = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if pRoot then
				local bestDist = 34.0
				local bestSpeakerId: string? = nil
				local bestSpeakerName = ""
				local bestRole = ""
				local bestAgent: NpcAgent? = nil

				local function considerAgent(agent: NpcAgent)
					if agent.zone ~= "Story" or not agent.model.Parent or agent.humanoid.Health <= 0 then
						return
					end
					if not phasePool[agent.id] then
						return
					end
					local dist = (agent.root.Position - pRoot.Position).Magnitude
					if dist <= bestDist then
						bestDist = dist
						bestSpeakerId = agent.id
						bestSpeakerName = agent.name
						bestRole = agent.role
						bestAgent = agent
					end
				end

				for _, agent in ipairs(coworkerAgents) do
					considerAgent(agent)
				end
				for _, agent in ipairs(staffAgents) do
					considerAgent(agent)
				end

				-- Mr. Crane (PROCTOR-06) calm corridor micro-banter when physically nearby in active phases
				if craneRoot and phasePool["security_enforcer"] then
					local craneDist = (craneRoot.Position - pRoot.Position).Magnitude
					if craneDist <= 38.0 and craneDist < bestDist then
						bestDist = craneDist
						bestSpeakerId = "security_enforcer"
						bestSpeakerName = Constants.SECURITY_LEAD
						bestRole = "Floor Security (" .. Constants.SECURITY_DESIGNATION .. ")"
						bestAgent = nil
					end
				end

				if bestSpeakerId then
					local lines = phasePool[bestSpeakerId]
					local line = if lines then pickNextBanterLine(player, phase, bestSpeakerId, lines) else nil
					if line then
						lastBanterAt[player] = now
						if bestAgent then
							bestAgent.model:SetAttribute("LookAt", pRoot.Position)
							NpcAnimator.triggerTemporaryMode(bestAgent.model, "Talk", 3.6)
						end
						remotes.DialogueCue:FireClient(player, {
							speaker = bestSpeakerName,
							role = bestRole,
							text = line,
							duration = 4.6,
							urgent = phase == "Lockdown" or phase == "Escape",
							npcId = bestSpeakerId,
							lineKey = phase .. "_banter",
						})
					end
				end
			end
		end
	end
end

function NpcService.notifySound(worldPos: Vector3)
	local now = os.clock()
	lastObservedNoisePos = worldPos
	for _, agent in ipairs(officeAgents) do
		if not agent.model.Parent or agent.humanoid.Health <= 0 or agent.id == "b2_injured_sera" then
			continue
		end
		if agent.routineState and agent.routineState.phase == "PauseCrane" then
			continue
		end
		local offset = worldPos - agent.root.Position
		if math.abs(offset.Y) <= 6.0 and offset.Magnitude <= SOUND_REACT_RADIUS then
			agent.soundReactUntil = now + SOUND_REACT_DURATION
			agent.model:SetAttribute("LookAt", worldPos)
			NpcAnimator.setBaseMode(agent.model, "ReactSound")
		end
	end
end

function NpcService.start(remoteMap: Remotes.RemoteMap, lobbyOnly: boolean?)
	remotes = remoteMap
	deadAirMode = lobbyOnly == true
	spawnCorporateStaff(lobbyOnly)

	if lobbyOnly then
		spawnDeadAirOfficeAndB2()
		bindNightLayoutWatcher()
		bindDeadAirPhaseBeats()
		if typeof((EnemyAIService :: any).startDeadAirPresence) == "function" then
			(EnemyAIService :: any).startDeadAirPresence(remoteMap)
		end
	else
		ShiftService.setRosterProvider(NpcService.buildDepartmentRoster)

		ShiftService.onPhaseChanged(function(newPhase, _oldPhase)
			lastPhaseChangedAt = os.clock()
			NpcService.reconcileDepartment()
			for _, agent in ipairs(staffAgents) do
				if agent.id == "npc_supervisor" and (newPhase == "Lockdown" or newPhase == "Escape") then
					NpcAnimator.triggerTemporaryMode(agent.model, "Talk", 6.0)
				end
			end
		end)

		ShiftService.onRosterChanged(NpcService.reconcileDepartment)
		ShiftService.onShiftReset(function()
			table.clear(dialogueTurns)
			table.clear(lastBanterAt)
			table.clear(banterTurns)
			lastPhaseChangedAt = os.clock()
		end)
	end

	-- Lightweight staggered routine & navigation loop (2 Hz)
	if heartbeatConn then
		heartbeatConn:Disconnect()
		heartbeatConn = nil
	end
	local accum = 0
	heartbeatConn = RunService.Heartbeat:Connect(function(dt: number)
		accum += dt
		if accum < 0.5 then
			return
		end
		accum = 0
		local now = os.clock()
		local phase = if lobbyOnly
			then tostring(workspace:GetAttribute("NightPhase") or "Lobby")
			else ShiftService.getPhase()
		local officePaused = lobbyOnly and (phase == "Lobby" or phase == "Won" or phase == "Lost")

		-- Sample Mr. Crane once per tick (never per NPC).
		local cranePos: Vector3? = nil
		if lobbyOnly then
			local craneModel = workspace:FindFirstChild("MrCrane")
			local craneRoot = if craneModel and craneModel:IsA("Model")
				then craneModel:FindFirstChild("HumanoidRootPart")
				else nil
			if craneRoot and craneRoot:IsA("BasePart") then
				cranePos = craneRoot.Position
			end

			local noiseAtAttr = workspace:GetAttribute("LastNoiseAt")
			local noisePosAttr = workspace:GetAttribute("LastNoisePos")
			if
				typeof(noiseAtAttr) == "number"
				and typeof(noisePosAttr) == "Vector3"
				and noiseAtAttr > lastObservedNoiseAt
			then
				lastObservedNoiseAt = noiseAtAttr
				lastObservedNoisePos = noisePosAttr
				NpcService.notifySound(noisePosAttr)
			end
		end

		local function stepAgent(agent: NpcAgent)
			if not agent.model.Parent or agent.humanoid.Health <= 0 then
				return
			end
			if #agent.waypoints <= 1 then
				return
			end

			local state = agent.routineState
			if state then
				if officePaused and agent.zone == "Story" then
					agent.model:SetAttribute("Turning", false)
					agent.model:SetAttribute("TurnTarget", nil)
					return
				end

				-- Pause office NPCs when Mr. Crane is within 16 studs on the same floor.
				local nearCrane = agent.zone == "Story"
					and NpcRoutinePlanner.shouldPauseForCrane(agent.root.Position, cranePos)
				local pauseChanged = NpcRoutinePlanner.setCranePause(state, nearCrane, now, cranePos)
				if nearCrane or state.phase == "PauseCrane" then
					agent.humanoid:MoveTo(agent.root.Position)
					agent.model:SetAttribute("Turning", false)
					agent.model:SetAttribute("TurnTarget", nil)
					NpcAnimator.setBaseMode(agent.model, "PauseCrane")
					if cranePos then
						agent.model:SetAttribute("LookAt", cranePos)
						stepRootYawToward(agent.root, cranePos, TURN_STEP_RAD)
					end
					return
				elseif pauseChanged then
					NpcAnimator.setBaseMode(agent.model, state.activeMode)
				end

				-- Brief sound reaction (head turn toward nearby noise/footstep) when idle/working.
				if agent.soundReactUntil ~= nil then
					if now < agent.soundReactUntil then
						if state.phase == "Dwell" then
							NpcAnimator.setBaseMode(agent.model, "ReactSound")
							if lastObservedNoisePos then
								agent.model:SetAttribute("LookAt", lastObservedNoisePos)
							end
							return
						end
					else
						agent.soundReactUntil = nil
						NpcAnimator.setBaseMode(agent.model, state.activeMode)
					end
				end

				agent.humanoid.WalkSpeed = agent.walkSpeed or 8.0
				local targetVec = state.targetPos or state.waypoints[state.waypointIdx].pos
				local targetPos = NpcRoutinePlanner.toVector3(targetVec)
				local flatDist = NpcRoutinePlanner.computeFlatDistance(agent.root.Position, targetVec)
				local result = NpcRoutinePlanner.advanceRoutine(state, now, flatDist)
				agent.waypointIdx = result.waypointIdx
				agent.nextMoveAt = state.nextMoveAt

				local resTargetPos = if result.targetPos
					then NpcRoutinePlanner.toVector3(result.targetPos)
					else targetPos
				local resLookPos = if result.targetLookAt
					then NpcRoutinePlanner.toVector3(result.targetLookAt)
					else resTargetPos

				if result.action == "Turn" then
					agent.humanoid:MoveTo(agent.root.Position)
					agent.model:SetAttribute("Turning", true)
					agent.model:SetAttribute("TurnTarget", resTargetPos)
					agent.model:SetAttribute("LookAt", resLookPos)
					NpcAnimator.setBaseMode(agent.model, "Idle")
					stepRootYawToward(agent.root, resTargetPos, TURN_STEP_RAD)
				elseif result.action == "Move" or result.action == "Recover" then
					agent.model:SetAttribute("Turning", false)
					agent.model:SetAttribute("TurnTarget", nil)
					agent.model:SetAttribute("LookAt", resLookPos)
					NpcAnimator.setBaseMode(agent.model, result.mode)
					agent.humanoid:MoveTo(resTargetPos)
				elseif result.action == "Arrive" or result.action == "Skip" then
					agent.model:SetAttribute("Turning", false)
					agent.model:SetAttribute("TurnTarget", nil)
					NpcAnimator.setBaseMode(agent.model, result.mode)
					agent.model:SetAttribute("LookAt", resLookPos)
					stepRootYawToward(agent.root, resLookPos, TURN_STEP_RAD)
				else
					-- "Hold" at current station
					agent.model:SetAttribute("Turning", false)
					agent.model:SetAttribute("TurnTarget", nil)
					NpcAnimator.setBaseMode(agent.model, result.mode)
					if result.targetLookAt then
						agent.model:SetAttribute("LookAt", resLookPos)
					end
				end
				return
			end

			if agent.routine then
				if officePaused then
					return
				end
				agent.humanoid.WalkSpeed = agent.walkSpeed or 8.0
				local wp = agent.routine[agent.waypointIdx]
				local distance = ((agent.root.Position - wp.pos) * Vector3.new(1, 0, 1)).Magnitude
				if agent.arrivedAtWaypoint then
					if now >= agent.nextMoveAt then
						agent.waypointIdx = (agent.waypointIdx % #agent.routine) + 1
						agent.arrivedAtWaypoint = false
						agent.moveDeadline = now + 12
						agent.humanoid:MoveTo(agent.routine[agent.waypointIdx].pos)
					end
				elseif distance < 1.25 or now >= (agent.moveDeadline or 0) then
					agent.arrivedAtWaypoint = true
					agent.nextMoveAt = now + math.random(5, 11)
					agent.moveDeadline = nil
					NpcAnimator.setBaseMode(agent.model, wp.mode)
					if wp.lookAt then
						agent.model:SetAttribute("LookAt", wp.lookAt)
					end
				else
					agent.humanoid:MoveTo(wp.pos)
				end
				return
			end

			if agent.isCoworker and phase == "Escape" then
				agent.humanoid.WalkSpeed = 13.5
				agent.humanoid:MoveTo(Vector3.new(0, 4.6, -42))
				return
			elseif agent.isCoworker and phase == "Lockdown" then
				agent.humanoid.WalkSpeed = 11.5
			else
				agent.humanoid.WalkSpeed = 8.5
			end

			local target = agent.waypoints[agent.waypointIdx]
			local distance = ((agent.root.Position - target) * Vector3.new(1, 0, 1)).Magnitude
			if distance < 1.15 or now > agent.nextMoveAt + 6 then
				if now >= agent.nextMoveAt then
					agent.waypointIdx = (agent.waypointIdx % #agent.waypoints) + 1
					agent.nextMoveAt = now + math.random(5, 10)
				end
			else
				agent.humanoid:MoveTo(target)
			end
		end

		for _, agent in ipairs(staffAgents) do
			stepAgent(agent)
		end
		for _, agent in ipairs(coworkerAgents) do
			stepAgent(agent)
		end
		for _, agent in ipairs(officeAgents) do
			stepAgent(agent)
		end
		if not lobbyOnly then
			tryEmitAmbientBanter(now, phase)
		end
	end)
end

return NpcService
