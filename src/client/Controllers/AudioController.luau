--!strict

local SoundManager = require("./SoundManager")

local AudioController = {}

-- Maps legacy AudioController cue names onto the centralized SoundManager registry
local LEGACY_CUE_MAP: { [string]: string } = {
	AmbientHum = "FluorescentHum",
	Click = "ButtonClick",
	Alert = "AlertChime",
	Footsteps = "DistantFootstep",
	PowerDown = "PowerOutage",
	Lockdown = "LockdownTone",
}

local currentTension = 0.05

function AudioController.start()
	SoundManager.init()
	SoundManager.setAmbienceZone("Lobby", 1.2)
end

function AudioController.setTension(tension: number)
	currentTension = math.clamp(tension, 0, 1)
	SoundManager.setTension(currentTension)
end

function AudioController.setAmbienceZone(zone: SoundManager.AmbienceZone, fadeSeconds: number?)
	SoundManager.setAmbienceZone(zone, fadeSeconds)
end

function AudioController.playCue(cueName: string, volume: number?, pitch: number?)
	local mapped = LEGACY_CUE_MAP[cueName] or cueName
	local spec = SoundManager.SOUNDS[mapped]
	if not spec then
		return
	end
	local volScale = if volume then (volume / math.max(spec.volume, 0.01)) * (0.85 + currentTension * 0.25) else 1
	volScale = math.clamp(volScale, 0.1, 1.5)
	if spec.bus == "UI" then
		SoundManager.playUI(mapped, volScale, pitch)
	else
		SoundManager.play2D(mapped, volScale, pitch)
	end
end

return AudioController
