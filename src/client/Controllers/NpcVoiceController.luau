--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local DeadAirAnchors = require(Shared:WaitForChild("DeadAirAnchors"))
local DialogueCueRegistry = require(Shared:WaitForChild("DialogueCueRegistry"))
local NpcVoiceProfiles = require(Shared:WaitForChild("NpcVoiceProfiles"))
local SoundManager = require(script.Parent:WaitForChild("SoundManager"))

local NpcVoiceController = {}

export type AudioStatus = {
	profileCount: number,
	activeGraphs: number,
	lastMode: string,
	lastSpeaker: string,
	lastZone: string?,
	activePriority: number?,
	suppressedCount: number?,
	ttsSuccessCount: number,
	ttsFallbackCount: number,
	rateLimitHits: number,
	lastError: string?,
}

local MAX_TTS_CHARS = 300
local NPC_DEBOUNCE_SEC = 0.35
local LOAD_TIMEOUT_SEC = 3.5
local DEDUP_WINDOW_SEC = DialogueCueRegistry.DEFAULT_DEDUP_WINDOW_SEC
local DEDUP_PRUNE_THRESHOLD = 128
local CLIENT_PER_SEC_LIMIT = 3 -- under Roblox's 4 req/sec/user client cap
local CLIENT_PER_MIN_LIMIT = 6 -- conservative per-client budget under 1 + 6*users req/min ceiling

-- Maps legacy lineKey tokens from existing services to canonical DialogueCueRegistry IDs.
local LEGACY_LINEKEY_TO_CUE_ID: { [string]: string } = {
	Brew_intercom = "pa.arrival_followup",
	Pour_smalltalk = "office.coffee_smalltalk",
	crane_briefing = "crane.briefing",
	crane_transfer = "crane.transfer_barge_in",
	crane_escort = "crane.escort",
	crane_warn_1 = "crane.warning_1",
	crane_warn_2 = "crane.warning_2",
	crane_warn_3 = "crane.warning_3",
	crane_warning_1 = "crane.warning_1",
	crane_warning_2 = "crane.warning_2",
	crane_warning_3 = "crane.warning_3",
}

type NpcAudioRig = {
	model: Model,
	profileId: string,
	anchor: BasePart,
	tts: AudioTextToSpeech,
	sheetPlayer: AudioPlayer,
	reverb: AudioReverb,
	emitter: AudioEmitter,
	currentZone: string?,
	speechSeq: number,
	lastRequestAt: number,
}

local rigsByModel: { [Model]: NpcAudioRig } = {}
local recentSecTimestamps: { number } = {}
local recentMinTimestamps: { number } = {}
local lastPlayedMap: { [string]: number } = {}
local blipSound: Sound? = nil
local globalBlipSeq = 0
local active: NpcAudioRig? = nil
local activePriority: number? = nil
local pending = false

local duckToken = 0
local isDucking = false

local lastMode = "None"
local lastSpeaker = ""
local lastZone = "MainOffice"
local suppressedCount = 0
local ttsSuccessCount = 0
local ttsFallbackCount = 0
local rateLimitHits = 0
local lastError: string? = nil

local function beginAmbienceDuck(): number
	duckToken += 1
	isDucking = true
	SoundManager.duckAmbience(true)
	return duckToken
end

local function releaseAmbienceDuck(token: number?)
	if token ~= nil and token ~= duckToken then
		return
	end
	if isDucking then
		isDucking = false
		SoundManager.duckAmbience(false)
	end
end

local function ensureBlipSound(): Sound
	if blipSound and blipSound.Parent then
		return blipSound
	end
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local existing = playerGui:FindFirstChild("NpcVoiceBlip")
	if existing and existing:IsA("Sound") then
		blipSound = existing
		return existing
	end
	local s = Instance.new("Sound")
	s.Name = "NpcVoiceBlip"
	s.SoundId = "rbxasset://sounds/switch.wav"
	s.Volume = 0.16
	s.PlaybackSpeed = 1.0
	s.Parent = playerGui
	blipSound = s
	return s
end

local function wireInstances(parent: Instance, name: string, source: Instance, target: Instance): Wire
	local w = Instance.new("Wire")
	w.Name = name
	w.SourceInstance = source
	w.TargetInstance = target
	w.Parent = parent
	return w
end

local function getModelPosition(model: Model?, fallbackAnchor: BasePart?): Vector3
	if fallbackAnchor and fallbackAnchor.Parent then
		return fallbackAnchor.Position
	end
	if model then
		local head = model:FindFirstChild("Head")
		if head and head:IsA("BasePart") then
			return head.Position
		end
		return model:GetPivot().Position
	end
	return Vector3.new(0, 4, 0)
end

local function pruneDedupMap(now: number)
	local count = 0
	for _ in pairs(lastPlayedMap) do
		count += 1
	end
	if count < DEDUP_PRUNE_THRESHOLD then
		return
	end
	local cutoff = DEDUP_WINDOW_SEC * 2
	for key, playedAt in pairs(lastPlayedMap) do
		if (now - playedAt) > cutoff then
			lastPlayedMap[key] = nil
		end
	end
end

local function resolveCueMeta(payload: Types.DialogueCuePayload): (string?, number)
	local rawCueId = (payload :: any).cueId
	local cueId: string? = nil
	if typeof(rawCueId) == "string" and rawCueId ~= "" then
		cueId = rawCueId
	elseif typeof(payload.lineKey) == "string" and payload.lineKey ~= "" then
		cueId = LEGACY_LINEKEY_TO_CUE_ID[payload.lineKey]
	end

	local spec = DialogueCueRegistry.getCue(cueId)
	if spec then
		return spec.cueId, spec.priority
	end

	if payload.urgent == true then
		return cueId, DialogueCueRegistry.PRIORITY.Urgent
	end

	local lineKey = if typeof(payload.lineKey) == "string" then payload.lineKey:lower() else ""
	if
		lineKey:find("briefing", 1, true) ~= nil
		or lineKey:find("intercom", 1, true) ~= nil
		or lineKey:find("transfer", 1, true) ~= nil
		or lineKey:find("barge", 1, true) ~= nil
	then
		return cueId, DialogueCueRegistry.PRIORITY.Story
	end

	return cueId, DialogueCueRegistry.PRIORITY.Prompt
end

-- Balances voice volumes into a natural, non-ASMR conversational range instead of raw 2.6-3.2 spikes,
-- scaled by the active room's acoustic preset for clarity without headphones.
local function computeEffectiveVolume(
	model: Model?,
	profileId: string,
	rawVolume: number,
	zoneVolumeScale: number?
): number
	local modelName = if model then model.Name:lower() else ""
	local lowerProfile = profileId:lower()
	local scale = if typeof(zoneVolumeScale) == "number" and zoneVolumeScale > 0 then zoneVolumeScale else 1.0

	if lowerProfile == "lift_pa" or modelName:find("lift intercom", 1, true) ~= nil then
		return math.clamp(1.30 * scale, 0.90, 1.45)
	end
	if
		lowerProfile == "security_enforcer"
		or modelName:find("mrcrane", 1, true) ~= nil
		or modelName:find("mr. crane", 1, true) ~= nil
		or modelName:find("malcolm crane", 1, true) ~= nil
	then
		return math.clamp(1.65 * scale, 1.15, 1.65)
	end
	local posY = getModelPosition(model, nil).Y
	if modelName:find("sera", 1, true) ~= nil or (lowerProfile == "npc_applicant_bg" and posY <= -10) then
		return math.clamp(1.15 * scale, 0.85, 1.30)
	end

	local scaled = if rawVolume > 1.8 then rawVolume * 0.52 else rawVolume * 0.85
	return math.clamp(scaled * scale, 0.88, 1.55)
end

local NIGHT_LAYOUT_ZONE_RADIUS = 42

-- Resolves the acoustic zone for an NPC model, preferring explicit instance/ancestor
-- AcousticZone attributes, then nearest same-floor workspace.NightLayout anchor
-- (skipping Recovery.* sockets so room zones stay accurate), and finally
-- DeadAirAnchors position fallbacks.
local function resolveAcousticZone(pos: Vector3, model: Model, profileId: string?): string
	local current: Instance? = model
	while current ~= nil do
		local attr = current:GetAttribute(DeadAirAnchors.ZONE_ATTR)
		if typeof(attr) == "string" and DeadAirAnchors.isValidZone(attr) then
			return attr
		end
		current = current.Parent
	end
	if model.Name == "Lift intercom" or profileId == "lift_pa" then
		return "Elevator"
	end
	if pos.Z <= 100 then
		local layout = workspace:FindFirstChild("NightLayout")
		if layout then
			local isLowerFloor = pos.Y <= -10
			local bestZone: string? = nil
			local bestDist = NIGHT_LAYOUT_ZONE_RADIUS
			for _, child in layout:GetChildren() do
				if child:IsA("BasePart") and string.sub(child.Name, 1, 9) ~= "Recovery." then
					local childLower = child.Position.Y <= -10
					if childLower == isLowerFloor then
						local attr = child:GetAttribute(DeadAirAnchors.ZONE_ATTR)
						if typeof(attr) == "string" and DeadAirAnchors.isValidZone(attr) then
							local dist = (child.Position - pos).Magnitude
							if dist < bestDist then
								bestDist = dist
								bestZone = attr
							end
						end
					end
				end
			end
			if bestZone then
				return bestZone
			end
		end
	end
	return DeadAirAnchors.resolveZone(pos, model)
end

-- Updates AudioReverb and distance attenuation dynamically via NightLayout + DeadAirAnchors
-- + DialogueCueRegistry across all 8 acoustic zones without reallocating audio graph instances.
local function applyRoomReverb(rig: NpcAudioRig, model: Model): (string, number)
	local pos = getModelPosition(model, rig.anchor)
	local zoneId = resolveAcousticZone(pos, model, rig.profileId)
	local preset = DialogueCueRegistry.getZoneAcoustics(zoneId)

	lastZone = zoneId
	if rig.currentZone == zoneId then
		return zoneId, preset.volumeScale
	end

	rig.currentZone = zoneId
	rig.reverb.DryLevel = preset.dryLevel
	rig.reverb.WetLevel = preset.wetLevel
	rig.reverb.DecayTime = preset.decayTime
	rig.reverb.EarlyDelayTime = preset.earlyDelay
	rig.reverb.LateDelayTime = preset.lateDelay
	rig.reverb.HighCutFrequency = preset.highCutHz
	rig.emitter:SetDistanceAttenuation(preset.attenuation)

	return zoneId, preset.volumeScale
end

-- Creates or reuses ONE spatial 3D audio chain inside the NPC's Head:
-- AudioTextToSpeech -> Wire -> AudioReverb (dynamic room acoustics) -> Wire -> AudioEmitter
-- plus AudioPlayer ("AudioSheet") -> Wire -> AudioReverb for future external voice recordings.
local function getOrCreateNpcRig(
	model: Model,
	profile: NpcVoiceProfiles.NpcVoiceProfile,
	profileId: string
): NpcAudioRig?
	local existing = rigsByModel[model]
	if existing and existing.anchor.Parent and existing.tts.Parent then
		existing.profileId = profileId
		return existing
	end

	local head = model:FindFirstChild("Head")
	local anchor: BasePart? = if head and head:IsA("BasePart")
		then head
		else model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not anchor then
		return nil
	end

	-- Clean up any stale partial instances on this anchor
	for _, oldName in ipairs({
		"NpcVoiceTTS",
		"NpcVoiceSheet",
		"NpcVoiceReverb",
		"NpcVoiceEmitter",
		"NpcTtsToReverb",
		"NpcSheetToReverb",
		"NpcReverbToEmitter",
	}) do
		local old = anchor:FindFirstChild(oldName)
		if old then
			old:Destroy()
		end
	end

	local initialZone = resolveAcousticZone(getModelPosition(model, anchor), model, profileId)
	local initialPreset = DialogueCueRegistry.getZoneAcoustics(initialZone)
	local effectiveVolume = computeEffectiveVolume(model, profileId, profile.volume, initialPreset.volumeScale)

	local tts = Instance.new("AudioTextToSpeech")
	tts.Name = "NpcVoiceTTS"
	tts.VoiceId = profile.voiceId
	tts.Pitch = math.clamp(profile.pitch, -12, 12)
	tts.Speed = math.clamp(profile.speed, 0.5, 2.0)
	tts.Volume = effectiveVolume
	tts.AutoLocalize = profile.autoLocalize
	tts.Parent = anchor

	local sheetPlayer = Instance.new("AudioPlayer")
	sheetPlayer.Name = "NpcVoiceSheet"
	sheetPlayer.Volume = effectiveVolume
	sheetPlayer.Looping = false
	sheetPlayer.Parent = anchor

	local reverb = Instance.new("AudioReverb")
	reverb.Name = "NpcVoiceReverb"
	reverb.Parent = anchor

	local emitter = Instance.new("AudioEmitter")
	emitter:SetDistanceAttenuation(initialPreset.attenuation)
	emitter.Name = "NpcVoiceEmitter"
	emitter.Parent = anchor

	wireInstances(anchor, "NpcTtsToReverb", tts, reverb)
	wireInstances(anchor, "NpcSheetToReverb", sheetPlayer, reverb)
	wireInstances(anchor, "NpcReverbToEmitter", reverb, emitter)

	local rig: NpcAudioRig = {
		model = model,
		profileId = profileId,
		anchor = anchor,
		tts = tts,
		sheetPlayer = sheetPlayer,
		reverb = reverb,
		emitter = emitter,
		currentZone = nil,
		speechSeq = 0,
		lastRequestAt = -math.huge,
	}
	applyRoomReverb(rig, model)
	rigsByModel[model] = rig

	model.AncestryChanged:Connect(function(_, newParent)
		if newParent == nil then
			rigsByModel[model] = nil
			if active == rig then
				active = nil
				activePriority = nil
				pending = false
				releaseAmbienceDuck(nil)
			end
		end
	end)

	return rig
end

local function stopRigAudio(rig: NpcAudioRig)
	pcall(function()
		rig.tts:Pause()
		rig.tts.TimePosition = 0
	end)
	pcall(function()
		rig.sheetPlayer:Stop()
		rig.sheetPlayer.TimePosition = 0
	end)
end

local function consumeTtsBudget(now: number): boolean
	-- Prune sliding windows
	while #recentSecTimestamps > 0 and (now - recentSecTimestamps[1]) > 1.0 do
		table.remove(recentSecTimestamps, 1)
	end
	while #recentMinTimestamps > 0 and (now - recentMinTimestamps[1]) > 60.0 do
		table.remove(recentMinTimestamps, 1)
	end
	if #recentSecTimestamps >= CLIENT_PER_SEC_LIMIT or #recentMinTimestamps >= CLIENT_PER_MIN_LIMIT then
		return false
	end
	table.insert(recentSecTimestamps, now)
	table.insert(recentMinTimestamps, now)
	return true
end

-- Enforce Roblox's 300-character limit on AudioTextToSpeech.Text by splitting into sequential chunks
local function splitIntoTtsChunks(rawText: string): { string }
	local trimmed = string.gsub(rawText, "^%s*(.-)%s*$", "%1")
	if #trimmed == 0 then
		return {}
	end
	if #trimmed <= MAX_TTS_CHARS then
		return { trimmed }
	end

	warn(
		string.format(
			"[NpcVoiceController] Line exceeds %d chars (%d); splitting into sequential TTS chunks.",
			MAX_TTS_CHARS,
			#trimmed
		)
	)

	local chunks: { string } = {}
	local remaining = trimmed
	while #remaining > MAX_TTS_CHARS do
		local slice = string.sub(remaining, 1, MAX_TTS_CHARS)
		local cutPos: number? = nil
		-- Prefer cutting at sentence punctuation, then space
		for i = #slice, math.floor(MAX_TTS_CHARS * 0.5), -1 do
			local ch = string.sub(slice, i, i)
			if ch == "." or ch == "!" or ch == "?" or ch == ";" then
				cutPos = i
				break
			end
		end
		if not cutPos then
			for i = #slice, 1, -1 do
				if string.sub(slice, i, i) == " " then
					cutPos = i
					break
				end
			end
		end
		local idx = cutPos or ((utf8.offset(remaining, 0, MAX_TTS_CHARS + 1) or (MAX_TTS_CHARS + 1)) - 1)
		local part = string.gsub(string.sub(remaining, 1, idx), "^%s*(.-)%s*$", "%1")
		if #part > 0 then
			table.insert(chunks, part)
		end
		remaining = string.gsub(string.sub(remaining, idx + 1), "^%s*(.-)%s*$", "%1")
	end
	if #remaining > 0 then
		table.insert(chunks, remaining)
	end
	return chunks
end

local function playTypewriterBlip(
	profile: NpcVoiceProfiles.NpcVoiceProfile,
	text: string,
	rig: NpcAudioRig?,
	seq: number
)
	local s = ensureBlipSound()
	globalBlipSeq += 1
	local myBlipSeq = globalBlipSeq

	if profile.blipSoundId ~= "" then
		s.SoundId = profile.blipSoundId
	end

	local blipCount = math.clamp(math.floor(#text / 11), 3, 14)
	local cadence = math.clamp(0.085 / math.max(0.5, profile.speed), 0.05, 0.14)

	task.spawn(function()
		for i = 1, blipCount do
			if globalBlipSeq ~= myBlipSeq then
				return
			end
			if rig and rig.speechSeq ~= seq then
				return
			end
			local jitter = ((i % 3) - 1) * 0.025
			s.PlaybackSpeed = math.clamp(profile.blipPlaybackSpeed + jitter, 0.5, 2.0)
			s.Volume = 0.14
			pcall(function()
				s:Play()
			end)
			task.wait(cadence)
		end
		if rig and active == rig and rig.speechSeq == seq then
			activePriority = nil
		end
	end)
end

-- Future AudioSheet playback using AudioPlayer.Asset (NOT deprecated .AssetId) + PlaybackRegion
local function playAudioSheet(
	rig: NpcAudioRig,
	profile: NpcVoiceProfiles.NpcVoiceProfile,
	lineKey: string?,
	seq: number,
	zoneVolumeScale: number
): boolean
	if profile.sheetAsset == "" then
		return false
	end

	local region: NumberRange? = if lineKey then profile.lineRegions[lineKey] else nil
	local effectiveVolume = computeEffectiveVolume(rig.model, rig.profileId, profile.volume, zoneVolumeScale)
	local ok = pcall(function()
		rig.sheetPlayer.Asset = profile.sheetAsset
		rig.sheetPlayer.Volume = effectiveVolume
		if region then
			rig.sheetPlayer.PlaybackRegion = region
			rig.sheetPlayer.TimePosition = region.Min
		else
			rig.sheetPlayer.TimePosition = 0
		end
		rig.sheetPlayer:Play()
	end)

	if not ok then
		return false
	end

	lastMode = "AudioSheet"
	local myDuck = beginAmbienceDuck()

	if region then
		local clipLen = math.max(0.1, region.Max - region.Min)
		task.delay(clipLen + 0.05, function()
			if rig.speechSeq == seq then
				pcall(function()
					rig.sheetPlayer:Stop()
				end)
				if active == rig then
					activePriority = nil
				end
			end
			releaseAmbienceDuck(myDuck)
		end)
	else
		rig.sheetPlayer.Ended:Once(function()
			if active == rig and rig.speechSeq == seq then
				activePriority = nil
			end
			releaseAmbienceDuck(myDuck)
		end)
		task.delay(15.0, function()
			if rig.speechSeq == seq then
				if active == rig then
					activePriority = nil
				end
				releaseAmbienceDuck(myDuck)
			end
		end)
	end
	return true
end

local function loadTtsWithTimeout(tts: AudioTextToSpeech): (boolean, Enum.AssetFetchStatus?)
	local done = false
	local okResult = false
	local statusResult: Enum.AssetFetchStatus? = nil

	task.spawn(function()
		local ok, status = pcall(function()
			return tts:LoadAsync()
		end)
		okResult = ok
		if ok and typeof(status) == "EnumItem" then
			statusResult = status :: Enum.AssetFetchStatus
		end
		done = true
	end)

	local deadline = os.clock() + LOAD_TIMEOUT_SEC
	while not done and os.clock() < deadline do
		task.wait(0.05)
	end
	if not done then
		return false, nil
	end
	return okResult, statusResult
end

local function speakTtsChunks(
	rig: NpcAudioRig,
	profile: NpcVoiceProfiles.NpcVoiceProfile,
	chunks: { string },
	seq: number,
	zoneVolumeScale: number
)
	local myDuck: number? = nil
	local function finishDuck()
		if myDuck ~= nil then
			releaseAmbienceDuck(myDuck)
			myDuck = nil
		end
	end

	for _, chunk in ipairs(chunks) do
		if rig.speechSeq ~= seq or not rig.tts.Parent then
			finishDuck()
			return
		end

		local now = os.clock()
		if not consumeTtsBudget(now) then
			rateLimitHits += 1
			ttsFallbackCount += 1
			lastError = "TTS rate limit"
			lastMode = "Blip"
			finishDuck()
			playTypewriterBlip(profile, chunk, rig, seq)
			return
		end

		local effectiveVolume = computeEffectiveVolume(rig.model, rig.profileId, profile.volume, zoneVolumeScale)
		local setOk = pcall(function()
			rig.tts.VoiceId = profile.voiceId
			rig.tts.Pitch = math.clamp(profile.pitch, -12, 12)
			rig.tts.Speed = math.clamp(profile.speed, 0.5, 2.0)
			rig.tts.Volume = effectiveVolume
			rig.tts.AutoLocalize = profile.autoLocalize
			rig.tts.Text = chunk
			rig.tts.TimePosition = 0
		end)
		if not setOk then
			ttsFallbackCount += 1
			lastError = "TTS set properties failed"
			lastMode = "Blip"
			finishDuck()
			playTypewriterBlip(profile, chunk, rig, seq)
			return
		end

		local loadOk, fetchStatus = loadTtsWithTimeout(rig.tts)
		if rig.speechSeq ~= seq or not rig.tts.Parent then
			finishDuck()
			return
		end

		if loadOk and fetchStatus == Enum.AssetFetchStatus.Success then
			local playOk = pcall(function()
				rig.tts.TimePosition = 0
				rig.tts:Play()
			end)
			if not playOk then
				ttsFallbackCount += 1
				lastError = "TTS play failed"
				lastMode = "Blip"
				finishDuck()
				playTypewriterBlip(profile, chunk, rig, seq)
				return
			end
			ttsSuccessCount += 1
			lastMode = "TTS"
			if myDuck == nil then
				myDuck = beginAmbienceDuck()
			end
			-- Wait for chunk completion so multi-chunk lines stay sequential and ambience ducking releases cleanly
			local waitLimit = os.clock() + math.clamp(#chunk * 0.085 / math.max(0.5, profile.speed), 1.2, 16.0)
			task.wait(0.15)
			while rig.speechSeq == seq and rig.tts.Parent and rig.tts.IsPlaying and os.clock() < waitLimit do
				task.wait(0.1)
			end
		else
			ttsFallbackCount += 1
			lastError = if not loadOk then "TTS load timeout" else "TTS fetch status: " .. tostring(fetchStatus)
			lastMode = "Blip"
			finishDuck()
			playTypewriterBlip(profile, chunk, rig, seq)
			return
		end
	end

	finishDuck()
end

local function findNpcModel(speakerName: string, npcId: string?): Model?
	local cleanName = string.gsub(string.gsub(speakerName, "%s*%b()$", ""), "^%s*(.-)%s*$", "%1")
	local lowerClean = cleanName:lower()

	-- Resolve Mr. Crane (Floor Security enforcer spawned directly under workspace)
	if
		npcId == "security_enforcer"
		or lowerClean == "mr. crane"
		or lowerClean == "malcolm crane"
		or lowerClean == "proctor-06"
	then
		local crane = workspace:FindFirstChild("MrCrane")
		if crane and crane:IsA("Model") then
			return crane
		end
	end

	local npcsFolder = workspace:FindFirstChild("AftershiftNPCs")
	if not npcsFolder then
		return nil
	end

	-- Exact name checks first (avoids Sera Lin colliding with Toby Mercer on shared ProfileId "npc_applicant_bg")
	local exactDirect = npcsFolder:FindFirstChild(cleanName)
	if exactDirect and exactDirect:IsA("Model") then
		return exactDirect
	end
	local named = npcsFolder:FindFirstChild("NPC_" .. cleanName)
	if named and named:IsA("Model") then
		return named
	end
	if lowerClean == "lift intercom" or npcId == "lift_pa" then
		local intercom = npcsFolder:FindFirstChild("Lift intercom")
		if intercom and intercom:IsA("Model") then
			return intercom
		end
	end

	local byNameMatch: Model? = nil
	local byProfileMatch: Model? = nil
	for _, found in npcsFolder:GetChildren() do
		if found:IsA("Model") then
			local stripped = found.Name:gsub("^NPC_", ""):lower()
			if stripped == lowerClean then
				byNameMatch = found
				break
			end
			if npcId and byProfileMatch == nil and found:GetAttribute("ProfileId") == npcId then
				byProfileMatch = found
			end
		end
	end
	return byNameMatch or byProfileMatch
end

function NpcVoiceController.busy(): boolean
	local rig = active
	return rig ~= nil and rig.tts.Parent ~= nil and (pending or rig.tts.IsPlaying or rig.sheetPlayer.IsPlaying)
end

function NpcVoiceController.getAudioStatus(): AudioStatus
	local profileCount = 0
	for _ in pairs(NpcVoiceProfiles.BY_ID) do
		profileCount += 1
	end

	local activeGraphs = 0
	for _, rig in pairs(rigsByModel) do
		if rig.anchor.Parent ~= nil and rig.tts.Parent ~= nil then
			activeGraphs += 1
		end
	end

	return {
		profileCount = profileCount,
		activeGraphs = activeGraphs,
		lastMode = lastMode,
		lastSpeaker = lastSpeaker,
		lastZone = lastZone,
		activePriority = activePriority,
		suppressedCount = suppressedCount,
		ttsSuccessCount = ttsSuccessCount,
		ttsFallbackCount = ttsFallbackCount,
		rateLimitHits = rateLimitHits,
		lastError = lastError,
	}
end

function NpcVoiceController.speak(payload: Types.DialogueCuePayload)
	local now = os.clock()
	pruneDedupMap(now)

	local cueId, incomingPriority = resolveCueMeta(payload)
	-- Keep npc.prompt deduplicated by speaker|text so clicking two different NPCs back-to-back works cleanly.
	local dedupCueId: string? = if cueId == "npc.prompt" then nil else cueId
	local textKey = payload.speaker .. "|" .. payload.text
	if DialogueCueRegistry.shouldSuppressDuplicate(lastPlayedMap, dedupCueId, textKey, now, DEDUP_WINDOW_SEC) then
		suppressedCount += 1
		return
	end

	-- Respect active priority: never let lower-priority speech interrupt higher-priority speech.
	if NpcVoiceController.busy() and activePriority ~= nil then
		if incomingPriority < activePriority then
			suppressedCount += 1
			return
		end
		if DialogueCueRegistry.shouldCancelActive(activePriority, incomingPriority) then
			globalBlipSeq += 1
			local higherTarget = active
			if higherTarget then
				higherTarget.speechSeq += 1
				stopRigAudio(higherTarget)
			end
			active = nil
			activePriority = nil
			pending = false
			releaseAmbienceDuck(nil)
		end
	end

	globalBlipSeq += 1
	lastSpeaker = payload.speaker
	local previous = active
	if previous then
		previous.speechSeq += 1
		stopRigAudio(previous)
		active = nil
		activePriority = nil
		pending = false
		releaseAmbienceDuck(nil)
	end
	local model = findNpcModel(payload.speaker, payload.npcId)
	local profile, profileId = NpcVoiceProfiles.resolve(
		if model then (model:GetAttribute("ProfileId") :: string?) or model.Name else (payload.npcId or payload.speaker)
	)
	local rig = if model then getOrCreateNpcRig(model, profile, profileId) else nil

	if not rig or not model then
		-- Off-screen / intercom announcement: subtle local blip fallback
		ttsFallbackCount += 1
		lastMode = "Blip"
		playTypewriterBlip(profile, payload.text, nil, 0)
		return
	end

	active = rig
	activePriority = incomingPriority
	if (now - rig.lastRequestAt) < NPC_DEBOUNCE_SEC then
		rateLimitHits += 1
		ttsFallbackCount += 1
		lastError = "NPC debounce"
		lastMode = "Blip"
		activePriority = nil
		playTypewriterBlip(profile, payload.text, rig, rig.speechSeq)
		return
	end
	rig.lastRequestAt = now

	-- Refresh acoustics before every line since NPCs move between rooms/floors
	local _, zoneVolumeScale = applyRoomReverb(rig, model)

	-- Cancel any overlapping speech cleanly before starting the new line
	rig.speechSeq += 1
	local seq = rig.speechSeq
	stopRigAudio(rig)

	if profile.backend == "Blip" then
		lastMode = "Blip"
		activePriority = nil
		playTypewriterBlip(profile, payload.text, rig, seq)
		return
	end

	if profile.backend == "AudioSheet" then
		if playAudioSheet(rig, profile, payload.lineKey, seq, zoneVolumeScale) then
			return
		end
		-- Graceful fallback if AudioSheet asset is not yet configured
		ttsFallbackCount += 1
		lastMode = "Blip"
		activePriority = nil
		playTypewriterBlip(profile, payload.text, rig, seq)
		return
	end

	local chunks = splitIntoTtsChunks(payload.text)
	if #chunks == 0 then
		if active == rig and rig.speechSeq == seq then
			activePriority = nil
		end
		return
	end

	pending = true
	task.spawn(function()
		local ok, err = pcall(function(): any
			speakTtsChunks(rig, profile, chunks, seq, zoneVolumeScale)
			return nil
		end)
		if not ok then
			lastError = tostring(err)
			releaseAmbienceDuck(nil)
		end
		if active == rig and rig.speechSeq == seq then
			pending = false
			activePriority = nil
		end
	end)
end

function NpcVoiceController.start(remoteMap: Remotes.RemoteMap)
	-- Configure character-attached spatial AudioListener + AudioDeviceOutput
	pcall(function()
		(SoundService :: any).DefaultListenerLocation = Enum.ListenerLocation.Character
	end)

	NpcVoiceProfiles.validate()
	ensureBlipSound()
	remoteMap.DialogueCue.OnClientEvent:Connect(function(payload: Types.DialogueCuePayload)
		NpcVoiceController.speak(payload)
	end)
end

return NpcVoiceController
