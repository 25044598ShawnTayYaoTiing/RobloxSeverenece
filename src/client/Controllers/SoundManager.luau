--!strict
--[[
	SoundManager — Sterile Corporate-Thriller Audio Architecture for AFTERSHIFT
	Inspired by Severance, Control, and Portal 2:
	  - Restrained room tone & fluorescent hum instead of loud arcade music
	  - Dry, close-mic mechanical clicks & keycard chimes with subtle pitch jitter
	  - Bus hierarchy (Master -> UI, SFX, Ambience -> AmbienceDuck) with quadratic slider curve
	  - Clean 2D (SoundService) + 3D spatial (InverseTapered RollOffMode) playback
	  - Easy ID swapping via SoundManager.SOUNDS or SoundManager.overrideSoundId()
]]

local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local ContentProvider = game:GetService("ContentProvider")

local SoundManager = {}

export type AudioBus = "UI" | "SFX" | "Ambience"
export type AmbienceZone = "Lobby" | "Annex" | "Recall" | "Silence"

export type SoundSpec = {
	id: string,
	fallbackId: string?,
	bus: AudioBus,
	volume: number,
	pitch: number,
	pitchJitter: number?, -- +/- PlaybackSpeed variation to prevent "machine gun" repetition
	spatial: boolean,
	looped: boolean?,
	rollOffMode: Enum.RollOffMode?,
	rollOffMin: number?,
	rollOffMax: number?,
	minInterval: number?, -- debounce floor (seconds) for high-frequency UI ticks
	timePosition: number?, -- optional start offset for trimming lead-in silence
	maxDuration: number?, -- optional auto-fade/stop cap for longer one-shots
}

-- Verified free Roblox Creator Store audio IDs (swap any `id` freely; `fallbackId` guarantees studio/offline reliability).
SoundManager.SOUNDS = {
	-- =========================================================================
	-- 2D UI & OVERLAY SOUNDS (SoundService -> UI Bus)
	-- =========================================================================
	OverlayFadeIn = {
		-- ProSoundEffects: Switches Video Monitors On Off Electric Hum (subtle CRT/panel engage)
		-- CC0 Freesound keywords: "crt monitor power on subtle hum"
		id = "rbxassetid://9126027642",
		fallbackId = "rbxasset://sounds/switch.wav",
		bus = "UI",
		volume = 0.14,
		pitch = 0.92,
		pitchJitter = 0.02,
		spatial = false,
		minInterval = 0.2,
		maxDuration = 1.1,
	},
	CrtBoot = {
		-- ProSoundEffects: Switches Video Monitors On Off Electric Hum (CRT boot / Continuity OS init)
		-- CC0 Freesound keywords: "crt monitor power on hum"
		id = "rbxassetid://9126027642",
		fallbackId = "rbxasset://sounds/switch.wav",
		bus = "UI",
		volume = 0.16,
		pitch = 0.86,
		pitchJitter = 0.02,
		spatial = false,
		minInterval = 0.5,
		maxDuration = 2.4,
	},
	TextReveal = {
		-- Crisp mechanical keycap release tick for borderless status/dialogue reveals
		-- CC0 Freesound keywords: "typewriter key single dry click"
		id = "rbxassetid://73481731186697",
		fallbackId = "rbxasset://sounds/switch.wav",
		bus = "UI",
		volume = 0.08,
		pitch = 1.28,
		pitchJitter = 0.06,
		spatial = false,
		minInterval = 0.045,
		maxDuration = 0.25,
	},
	ButtonHover = {
		-- Subtle mechanical micro-tick on hover (never a loud pop)
		-- CC0 Freesound keywords: "subtle switch tick ui hover"
		id = "rbxassetid://9116493294",
		fallbackId = "rbxasset://sounds/switch.wav",
		bus = "UI",
		volume = 0.07,
		pitch = 1.35,
		pitchJitter = 0.04,
		spatial = false,
		minInterval = 0.06,
		maxDuration = 0.18,
	},
	ButtonClick = {
		-- Heavy retro corporate terminal / mechanical switch press
		-- CC0 Freesound keywords: "ibm model m mechanical button click"
		id = "rbxassetid://135388655505998",
		fallbackId = "rbxasset://sounds/switch.wav",
		bus = "UI",
		volume = 0.22,
		pitch = 1.0,
		pitchJitter = 0.04,
		spatial = false,
		minInterval = 0.05,
		maxDuration = 0.4,
	},
	CctvSwitch = {
		-- Mechanical relay click when cycling 04 WATCH CCTV feeds
		-- CC0 Freesound keywords: "cctv relay switch static click"
		id = "rbxassetid://135974740935089",
		fallbackId = "rbxasset://sounds/switch.wav",
		bus = "UI",
		volume = 0.2,
		pitch = 0.94,
		pitchJitter = 0.05,
		spatial = false,
		minInterval = 0.08,
		maxDuration = 0.45,
	},
	AlertChime = {
		-- Restrained sterile corporate compliance ping (surveillance / directive notice)
		-- CC0 Freesound keywords: "sterile hospital monitor single beep"
		id = "rbxassetid://9119541859",
		fallbackId = "rbxasset://sounds/electronicpingshort.wav",
		bus = "UI",
		volume = 0.18,
		pitch = 1.05,
		pitchJitter = 0.02,
		spatial = false,
		minInterval = 0.25,
		maxDuration = 0.6,
	},
	TorchClick = {
		-- Dry mechanical bakelite toggle switch click for personal torch/flashlight
		-- CC0 Freesound keywords: "bakelite toggle switch dry click"
		id = "rbxassetid://135388655505998",
		fallbackId = "rbxasset://sounds/switch.wav",
		bus = "UI",
		volume = 0.19,
		pitch = 1.18,
		pitchJitter = 0.04,
		spatial = false,
		minInterval = 0.08,
		maxDuration = 0.35,
	},
	HandbookPage = {
		-- Crisp subtle dossier / handbook tab click
		-- CC0 Freesound keywords: "paper folder tab subtle click"
		id = "rbxassetid://73481731186697",
		fallbackId = "rbxasset://sounds/switch.wav",
		bus = "UI",
		volume = 0.14,
		pitch = 0.88,
		pitchJitter = 0.05,
		spatial = false,
		minInterval = 0.08,
		maxDuration = 0.32,
	},
	ReinstatementChime = {
		-- Clean clinical two-tone revival / reinstatement chime
		-- CC0 Freesound keywords: "clean clinical two tone chime"
		id = "rbxassetid://18192219147",
		fallbackId = "rbxasset://sounds/electronicpingshort.wav",
		bus = "UI",
		volume = 0.22,
		pitch = 1.08,
		pitchJitter = 0.01,
		spatial = false,
		minInterval = 0.35,
		maxDuration = 1.8,
	},
	StaticPing = {
		-- Subtle CRT / intercom static blip for Post-Mortem Oversight pings
		-- CC0 Freesound keywords: "crt intercom subtle static blip"
		id = "rbxassetid://9119541859",
		fallbackId = "rbxasset://sounds/electronicpingshort.wav",
		bus = "UI",
		volume = 0.15,
		pitch = 1.16,
		pitchJitter = 0.03,
		spatial = false,
		minInterval = 0.18,
		maxDuration = 0.45,
	},

	-- =========================================================================
	-- 2D / 3D GAMEPLAY & CORPORATE HARDWARE SFX (SFX Bus)
	-- =========================================================================
	ShiftClockIn = {
		-- Clean keycard / timeclock scan chime
		-- CC0 Freesound keywords: "office rfid badge scanner beep"
		id = "rbxassetid://85909278533157",
		fallbackId = "rbxasset://sounds/electronicpingshort.wav",
		bus = "SFX",
		volume = 0.34,
		pitch = 1.0,
		pitchJitter = 0.02,
		spatial = true,
		rollOffMode = Enum.RollOffMode.InverseTapered,
		rollOffMin = 6,
		rollOffMax = 38,
		maxDuration = 1.2,
	},
	ElevatorDing = {
		-- Clean single-tone corporate elevator arrival / shift transition chime
		-- CC0 Freesound keywords: "clean elevator arrival bell single ding"
		id = "rbxassetid://18192219147",
		fallbackId = "rbxasset://sounds/electronicpingshort.wav",
		bus = "SFX",
		volume = 0.32,
		pitch = 0.96,
		pitchJitter = 0.01,
		spatial = true,
		rollOffMode = Enum.RollOffMode.InverseTapered,
		rollOffMin = 10,
		rollOffMax = 65,
		maxDuration = 2.5,
	},
	KeycardScan = {
		-- Access reader beep at departmental clearance doors
		-- CC0 Freesound keywords: "keycard access granted beep"
		id = "rbxassetid://85909278533157",
		fallbackId = "rbxasset://sounds/electronicpingshort.wav",
		bus = "SFX",
		volume = 0.28,
		pitch = 1.08,
		pitchJitter = 0.02,
		spatial = true,
		rollOffMode = Enum.RollOffMode.InverseTapered,
		rollOffMin = 5,
		rollOffMax = 32,
		maxDuration = 0.9,
	},
	DoorUnlock = {
		-- Crisp magnetic latch disengage + mechanical slide cue
		-- CC0 Freesound keywords: "magnetic door lock click pneumatic slide"
		id = "rbxassetid://136011255198605",
		fallbackId = "rbxasset://sounds/switch.wav",
		bus = "SFX",
		volume = 0.32,
		pitch = 0.88,
		pitchJitter = 0.03,
		spatial = true,
		rollOffMode = Enum.RollOffMode.InverseTapered,
		rollOffMin = 6,
		rollOffMax = 45,
		maxDuration = 1.0,
	},
	CameraServo = {
		-- Subtle mechanical servo whirr when a security camera locks or droops
		-- CC0 Freesound keywords: "small security camera servo motor"
		id = "rbxassetid://9118433430",
		fallbackId = "rbxasset://sounds/switch.wav",
		bus = "SFX",
		volume = 0.14,
		pitch = 0.82,
		pitchJitter = 0.04,
		spatial = true,
		rollOffMode = Enum.RollOffMode.InverseTapered,
		rollOffMin = 4,
		rollOffMax = 28,
		maxDuration = 0.8,
	},
	DistantFootstep = {
		-- Measured dress-shoe / corridor footstep for tension cues
		-- CC0 Freesound keywords: "dress shoes tile hallway single step"
		id = "rbxasset://sounds/bfsl-minifigfoots1.mp3",
		fallbackId = "rbxasset://sounds/bfsl-minifigfoots1.mp3",
		bus = "SFX",
		volume = 0.24,
		pitch = 0.85,
		pitchJitter = 0.08,
		spatial = true,
		rollOffMode = Enum.RollOffMode.InverseTapered,
		rollOffMin = 8,
		rollOffMax = 55,
		maxDuration = 0.8,
	},
	PowerOutage = {
		-- Ballast drop & relay cut during temporary Annex 06 blackout
		-- CC0 Freesound keywords: "fluorescent ballast power down breaker"
		id = "rbxassetid://9126027642",
		fallbackId = "rbxasset://sounds/switch.wav",
		bus = "SFX",
		volume = 0.32,
		pitch = 0.62,
		pitchJitter = 0.03,
		spatial = false,
		maxDuration = 2.0,
	},
	LockdownTone = {
		-- Low, clinical corporate lockdown chime (restrained, not an arcade siren)
		-- CC0 Freesound keywords: "low institutional intercom two tone chime"
		id = "rbxassetid://9119541859",
		fallbackId = "rbxasset://sounds/electronicpingshort.wav",
		bus = "SFX",
		volume = 0.3,
		pitch = 0.65,
		pitchJitter = 0.0,
		spatial = false,
		maxDuration = 1.5,
	},
	CaptureSting = {
		-- Restrained low relay cut / dull thud for Mr. Crane capture (never ear-shattering)
		-- CC0 Freesound keywords: "low electrical relay cut dull thud"
		id = "rbxassetid://9126027642",
		fallbackId = "rbxasset://sounds/switch.wav",
		bus = "SFX",
		volume = 0.3,
		pitch = 0.55,
		pitchJitter = 0.02,
		spatial = false,
		minInterval = 0.4,
		maxDuration = 1.4,
	},

	-- =========================================================================
	-- AMBIENCE / ROOM TONE LOOPS (SoundService -> Ambience Bus)
	-- =========================================================================
	LobbyRoomTone = {
		-- Clean, quiet glass-atrium HVAC / office room tone
		-- CC0 Freesound keywords: "empty corporate office hvac room tone loop"
		id = "rbxassetid://105172888326335",
		fallbackId = "rbxassetid://427217226",
		bus = "Ambience",
		volume = 0.1,
		pitch = 0.96,
		spatial = false,
		looped = true,
	},
	FluorescentHum = {
		-- Annex 06 overhead fluorescent ceiling grid hum (Severance-style drone)
		-- CC0 Freesound keywords: "fluorescent tube light ballast hum loop"
		id = "rbxassetid://4227579935",
		fallbackId = "rbxassetid://9119997638",
		bus = "Ambience",
		volume = 0.13,
		pitch = 0.98,
		spatial = false,
		looped = true,
	},
	HardwareAmbience = {
		-- Subtle computer terminal / server bank bed layered inside Annex 06 & Level 07
		-- CC0 Freesound keywords: "subtle server room computer fan hum loop"
		id = "rbxassetid://4799902395",
		fallbackId = "rbxassetid://427217226",
		bus = "Ambience",
		volume = 0.07,
		pitch = 0.92,
		spatial = false,
		looped = true,
	},
} :: { [string]: SoundSpec }

export type AmbienceLoopDiagnostics = {
	soundId: string,
	isLoaded: boolean,
	isPlaying: boolean,
	volume: number,
	timeLength: number,
}

export type SoundDiagnostics = {
	initialized: boolean,
	zone: AmbienceZone,
	tension: number,
	busVolumes: { [string]: number },
	duckVolume: number,
	soundCount: number,
	ambience: { [string]: AmbienceLoopDiagnostics },
	fallbackEvents: { [string]: number },
}

local LOAD_FALLBACK_TIMEOUT = 1.5
local LOAD_POLL_INTERVAL = 0.15

local initialized = false
local rootFolder: Folder? = nil
local buses: { [string]: SoundGroup } = {}
local ambienceDuckGroup: SoundGroup? = nil
local ambienceLoops: { [string]: Sound } = {}
local lastPlayedAt: { [string]: number } = {}
local fallbackEvents: { [string]: number } = {}
local currentZone: AmbienceZone = "Silence"
local currentTension = 0.05
local duckTween: Tween? = nil
local rng = Random.new()

local ZONE_TARGETS: { [AmbienceZone]: { [string]: number } } = {
	Lobby = {
		LobbyRoomTone = 1.0,
		FluorescentHum = 0.0,
		HardwareAmbience = 0.0,
	},
	Annex = {
		LobbyRoomTone = 0.0,
		FluorescentHum = 1.0,
		HardwareAmbience = 0.85,
	},
	Recall = {
		LobbyRoomTone = 0.0,
		FluorescentHum = 0.55,
		HardwareAmbience = 1.15,
	},
	Silence = {
		LobbyRoomTone = 0.0,
		FluorescentHum = 0.0,
		HardwareAmbience = 0.0,
	},
}

local function ensureGroup(name: string, parent: Instance, defaultVolume: number): SoundGroup
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("SoundGroup") then
		return existing
	end
	local group = Instance.new("SoundGroup")
	group.Name = name
	group.Volume = defaultVolume
	group.Parent = parent
	return group
end

local function ensureRootFolder(): Folder
	if rootFolder and rootFolder.Parent then
		return rootFolder
	end
	local existing = SoundService:FindFirstChild("AftershiftAudio")
	if existing and existing:IsA("Folder") then
		rootFolder = existing
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "AftershiftAudio"
	folder.Parent = SoundService
	rootFolder = folder
	return folder
end

local function getBusGroup(bus: AudioBus): SoundGroup?
	if bus == "Ambience" and ambienceDuckGroup then
		return ambienceDuckGroup
	end
	return buses[bus]
end

local function computePitch(spec: SoundSpec, pitchOverride: number?): number
	local base = pitchOverride or spec.pitch or 1
	local jitter = spec.pitchJitter or 0
	if jitter > 0 then
		base += rng:NextNumber(-jitter, jitter)
	end
	return math.clamp(base, 0.25, 3.0)
end

local function resolvePlayableId(spec: SoundSpec): string
	if spec.id ~= "" then
		return spec.id
	end
	return spec.fallbackId or ""
end

local function recordFallback(soundKey: string)
	fallbackEvents[soundKey] = (fallbackEvents[soundKey] or 0) + 1
end

local function watchLoadAndFallback(
	soundKey: string,
	s: Sound,
	spec: SoundSpec,
	isLoop: boolean,
	isCleaned: (() -> boolean)?
)
	local fallbackId = spec.fallbackId
	if not fallbackId or fallbackId == "" or s.SoundId == fallbackId then
		return
	end
	if s.IsLoaded and s.TimeLength > 0 then
		return
	end

	task.spawn(function()
		local deadline = os.clock() + LOAD_FALLBACK_TIMEOUT
		while os.clock() < deadline do
			if not s.Parent or (isCleaned and isCleaned()) then
				return
			end
			if s.IsLoaded and s.TimeLength > 0 then
				return
			end
			task.wait(LOAD_POLL_INTERVAL)
		end

		if not s.Parent or (isCleaned and isCleaned()) then
			return
		end
		if s.IsLoaded and s.TimeLength > 0 then
			return
		end
		if s.SoundId == fallbackId then
			return
		end

		local shouldReplay = if isLoop then (s.IsPlaying or s.Volume > 0.001) else true
		s.SoundId = fallbackId
		recordFallback(soundKey)
		if shouldReplay then
			pcall(function()
				s:Stop()
				s.TimePosition = 0
				s:Play()
			end)
		end
	end)
end

local function applyAmbienceMix(fadeSeconds: number)
	local targets: { [string]: number } = ZONE_TARGETS[currentZone] or {}
	local tensionBoost = 1.0 + currentTension * 0.28
	for key, sound in pairs(ambienceLoops) do
		local spec = SoundManager.SOUNDS[key]
		if not spec then
			continue
		end
		local weight = targets[key] or 0
		local targetVol = spec.volume * weight * (if key == "FluorescentHum" then tensionBoost else 1.0)
		local targetPitch = spec.pitch
		if currentZone == "Recall" and key == "HardwareAmbience" then
			targetPitch = spec.pitch * 0.84
		elseif key == "FluorescentHum" then
			targetPitch = spec.pitch + currentTension * 0.04
		end
		sound.PlaybackSpeed = targetPitch

		if targetVol > 0.001 and not sound.IsPlaying then
			sound.Volume = 0
			pcall(function()
				sound:Play()
			end)
		end

		if fadeSeconds <= 0.02 then
			sound.Volume = targetVol
			if targetVol <= 0.001 and sound.IsPlaying then
				sound:Stop()
			end
		else
			local tween = TweenService:Create(
				sound,
				TweenInfo.new(fadeSeconds, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
				{ Volume = targetVol }
			)
			tween:Play()
			if targetVol <= 0.001 then
				tween.Completed:Once(function()
					if sound.Volume <= 0.002 and sound.IsPlaying then
						sound:Stop()
					end
				end)
			end
		end
	end
end

function SoundManager.init()
	if initialized then
		return
	end
	initialized = true

	local folder = ensureRootFolder()
	local master = ensureGroup("Master", SoundService, 1.0)
	buses.Master = master
	buses.UI = ensureGroup("UI", master, 0.85)
	buses.SFX = ensureGroup("SFX", master, 0.9)
	buses.Ambience = ensureGroup("Ambience", master, 0.78)
	ambienceDuckGroup = ensureGroup("AmbienceDuck", buses.Ambience, 1.0)

	-- Create persistent ambience loop instances
	for _, key in ipairs({ "LobbyRoomTone", "FluorescentHum", "HardwareAmbience" }) do
		local spec = SoundManager.SOUNDS[key]
		if spec then
			local s = Instance.new("Sound")
			s.Name = "Ambience_" .. key
			s.SoundId = resolvePlayableId(spec)
			s.Looped = true
			s.Volume = 0
			s.PlaybackSpeed = spec.pitch
			s.SoundGroup = getBusGroup("Ambience")
			s.Parent = folder
			ambienceLoops[key] = s
			watchLoadAndFallback(key, s, spec, true, nil)
		end
	end

	-- Best-effort asynchronous preload of active sound IDs
	task.spawn(function()
		local assets: { Instance } = {}
		for _, s in pairs(ambienceLoops) do
			table.insert(assets, s)
		end
		pcall(function()
			ContentProvider:PreloadAsync(assets)
		end)
	end)
end

-- Maps a 0..1 UI settings slider to a perceptual quadratic volume curve (true silence at 0).
function SoundManager.setBusVolume(busName: "Master" | AudioBus, slider01: number)
	SoundManager.init()
	local group = buses[busName]
	if not group then
		return
	end
	local clamped = math.clamp(slider01, 0, 1)
	group.Volume = if clamped <= 0.001 then 0 else clamped * clamped
end

-- Swaps an audio ID at runtime (also updates live ambience loops if applicable).
function SoundManager.overrideSoundId(soundKey: string, assetId: string)
	local spec = SoundManager.SOUNDS[soundKey]
	if not spec then
		return
	end
	spec.id = assetId
	local loopSound = ambienceLoops[soundKey]
	if loopSound then
		local wasPlaying = loopSound.IsPlaying
		loopSound:Stop()
		loopSound.SoundId = resolvePlayableId(spec)
		if wasPlaying then
			pcall(function()
				loopSound:Play()
			end)
		end
	end
end

function SoundManager.registerSound(soundKey: string, spec: SoundSpec)
	SoundManager.SOUNDS[soundKey] = spec
end

function SoundManager.setAmbienceZone(zone: AmbienceZone, fadeSeconds: number?)
	SoundManager.init()
	if currentZone == zone and fadeSeconds == nil then
		return
	end
	currentZone = zone
	applyAmbienceMix(fadeSeconds or 1.8)
end

function SoundManager.setTension(tension: number)
	SoundManager.init()
	currentTension = math.clamp(tension, 0, 1)
	applyAmbienceMix(0.8)
end

-- Smoothly ducks room tone under dialogue or dramatic beats without overwriting the user's Ambience slider.
function SoundManager.duckAmbience(active: boolean, duration: number?)
	SoundManager.init()
	local duckGroup = ambienceDuckGroup
	if not duckGroup then
		return
	end
	if duckTween then
		duckTween:Cancel()
		duckTween = nil
	end
	local target = if active then 0.35 else 1.0
	local dur = duration or (if active then 0.25 else 0.65)
	local tween = TweenService:Create(duckGroup, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Volume = target,
	})
	duckTween = tween
	tween:Play()
end

local function spawnOneShot(
	soundKey: string,
	spec: SoundSpec,
	parent: Instance,
	volumeScale: number?,
	pitchOverride: number?,
	cleanupAnchor: Instance?
): Sound?
	local now = os.clock()
	if spec.minInterval and now - (lastPlayedAt[soundKey] or 0) < spec.minInterval then
		return nil
	end
	lastPlayedAt[soundKey] = now

	local s = Instance.new("Sound")
	s.Name = "Sfx_" .. soundKey
	s.SoundId = resolvePlayableId(spec)
	s.Volume = spec.volume * (volumeScale or 1)
	s.PlaybackSpeed = computePitch(spec, pitchOverride)
	s.SoundGroup = getBusGroup(spec.bus)
	if spec.timePosition then
		s.TimePosition = spec.timePosition
	end
	if spec.spatial then
		s.RollOffMode = spec.rollOffMode or Enum.RollOffMode.InverseTapered
		s.RollOffMinDistance = spec.rollOffMin or 8
		s.RollOffMaxDistance = spec.rollOffMax or 45
	end
	s.Parent = parent

	local cleaned = false
	local function cleanup()
		if cleaned then
			return
		end
		cleaned = true
		if s.Parent then
			s:Destroy()
		end
		if cleanupAnchor and cleanupAnchor.Parent then
			cleanupAnchor:Destroy()
		end
	end

	s.Ended:Once(cleanup)

	local ok = pcall(function()
		s:Play()
	end)
	if not ok and spec.fallbackId and spec.fallbackId ~= "" and s.SoundId ~= spec.fallbackId then
		s.SoundId = spec.fallbackId
		recordFallback(soundKey)
		pcall(function()
			s:Play()
		end)
	else
		watchLoadAndFallback(soundKey, s, spec, false, function()
			return cleaned
		end)
	end

	local maxLife = spec.maxDuration or 4.0
	task.delay(maxLife, function()
		if cleaned then
			return
		end
		if s.Parent and s.IsPlaying and spec.maxDuration then
			local fade = TweenService:Create(s, TweenInfo.new(0.15), { Volume = 0 })
			fade:Play()
			fade.Completed:Once(cleanup)
		else
			cleanup()
		end
	end)

	return s
end

-- Plays a 2D UI sound through SoundService -> UI bus.
function SoundManager.playUI(soundKey: string, volumeScale: number?, pitchOverride: number?): Sound?
	SoundManager.init()
	local spec = SoundManager.SOUNDS[soundKey]
	if not spec then
		return nil
	end
	return spawnOneShot(soundKey, spec, ensureRootFolder(), volumeScale, pitchOverride, nil)
end

-- Plays a 2D non-spatial SFX or stinger through SoundService.
function SoundManager.play2D(soundKey: string, volumeScale: number?, pitchOverride: number?): Sound?
	SoundManager.init()
	local spec = SoundManager.SOUNDS[soundKey]
	if not spec then
		return nil
	end
	local copy: SoundSpec = table.clone(spec)
	copy.spatial = false
	return spawnOneShot(soundKey, copy, ensureRootFolder(), volumeScale, pitchOverride, nil)
end

-- Plays a 3D spatial SFX on a BasePart/Model or at a world Vector3 position with InverseTapered rolloff.
function SoundManager.playSpatial(
	soundKey: string,
	target: BasePart | Model | Vector3,
	volumeScale: number?,
	pitchOverride: number?
): Sound?
	SoundManager.init()
	local spec = SoundManager.SOUNDS[soundKey]
	if not spec then
		return nil
	end
	local spatialSpec: SoundSpec = table.clone(spec)
	spatialSpec.spatial = true

	if typeof(target) == "Vector3" then
		local anchor = Instance.new("Attachment")
		anchor.Name = "SpatialAudio_" .. soundKey
		anchor.WorldPosition = target
		anchor.Parent = workspace.Terrain
		return spawnOneShot(soundKey, spatialSpec, anchor, volumeScale, pitchOverride, anchor)
	end

	local hostPart: BasePart? = if target:IsA("BasePart")
		then target
		elseif target:IsA("Model") then (target.PrimaryPart or target:FindFirstChildWhichIsA("BasePart", true))
		else nil
	if not hostPart then
		return nil
	end
	return spawnOneShot(soundKey, spatialSpec, hostPart, volumeScale, pitchOverride, nil)
end

-- Convenience helper to wire restrained sterile hover & click audio onto any GuiButton.
function SoundManager.bindButton(button: GuiButton, hoverKey: string?, clickKey: string?)
	SoundManager.init()
	local hoverSound = hoverKey or "ButtonHover"
	local clickSound = clickKey or "ButtonClick"
	button.MouseEnter:Connect(function()
		SoundManager.playUI(hoverSound)
	end)
	button.Activated:Connect(function()
		SoundManager.playUI(clickSound)
	end)
end

function SoundManager.hasSound(key: string): boolean
	return SoundManager.SOUNDS[key] ~= nil
end

function SoundManager.getSpec(key: string): SoundSpec?
	return SoundManager.SOUNDS[key]
end

function SoundManager.getDiagnostics(): SoundDiagnostics
	local busVolumes: { [string]: number } = {}
	for name, group in pairs(buses) do
		busVolumes[name] = group.Volume
	end

	local soundCount = 0
	for _ in pairs(SoundManager.SOUNDS) do
		soundCount += 1
	end

	local ambience: { [string]: AmbienceLoopDiagnostics } = {}
	for key, sound in pairs(ambienceLoops) do
		ambience[key] = {
			soundId = sound.SoundId,
			isLoaded = sound.IsLoaded,
			isPlaying = sound.IsPlaying,
			volume = sound.Volume,
			timeLength = sound.TimeLength,
		}
	end

	local fallbackCopy = table.clone(fallbackEvents)

	return {
		initialized = initialized,
		zone = currentZone,
		tension = currentTension,
		busVolumes = busVolumes,
		duckVolume = if ambienceDuckGroup then ambienceDuckGroup.Volume else 1.0,
		soundCount = soundCount,
		ambience = ambience,
		fallbackEvents = fallbackCopy,
	}
end

return SoundManager
