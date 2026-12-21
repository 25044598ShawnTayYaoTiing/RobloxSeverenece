--!strict

export type VoiceBackend = "TTS" | "AudioSheet" | "Blip"

export type NpcVoiceProfile = {
	backend: VoiceBackend,
	voiceId: string, -- Roblox artificial voice ID ("1"-"8", "11"; never assign both "9" and "10")
	pitch: number, -- -12.0 to 12.0 semitones (independent of speed)
	speed: number, -- 0.5 to 2.0 (independent of pitch)
	volume: number, -- audible over lobby ambience
	autoLocalize: boolean,
	blipSoundId: string,
	blipPlaybackSpeed: number,
	sheetAsset: string, -- ContentId for AudioPlayer.Asset (future stitched voice sheet)
	lineRegions: { [string]: NumberRange }, -- lineKey -> NumberRange(startSec, endSec)
}

local DEFAULT_BLIP_SOUND = "rbxasset://sounds/switch.wav"

local NpcVoiceProfiles = {}

-- Canonical registry keyed by NPC id (matches StoryData / CharacterProfiles)
NpcVoiceProfiles.BY_ID = {
	lift_pa = {
		backend = "TTS",
		voiceId = "6",
		pitch = -0.65,
		speed = 0.94,
		volume = 1.35,
		autoLocalize = false,
		blipSoundId = DEFAULT_BLIP_SOUND,
		blipPlaybackSpeed = 0.85,
		sheetAsset = "",
		lineRegions = {},
	},
	-- Lobby NPCs (distinct voiceIds: "3", "4", "5", "6")
	npc_security_lobby = {
		backend = "TTS",
		voiceId = "3", -- US male #1 (slow, low, deadpan Severance security tone)
		pitch = -2.8,
		speed = 0.84,
		volume = 3.0,
		autoLocalize = false,
		blipSoundId = DEFAULT_BLIP_SOUND,
		blipPlaybackSpeed = 0.78,
		sheetAsset = "",
		lineRegions = {},
	},
	security_enforcer = {
		backend = "TTS",
		voiceId = "3", -- US male #1 (calm, deep, chillingly measured floor security tone)
		pitch = -3.8,
		speed = 0.8,
		volume = 3.2,
		autoLocalize = false,
		blipSoundId = DEFAULT_BLIP_SOUND,
		blipPlaybackSpeed = 0.72,
		sheetAsset = "",
		lineRegions = {},
	},
	npc_receptionist = {
		backend = "TTS",
		voiceId = "4", -- US female #1 (polite, clinical corporate receptionist)
		pitch = 0.4,
		speed = 0.96,
		volume = 2.8,
		autoLocalize = false,
		blipSoundId = DEFAULT_BLIP_SOUND,
		blipPlaybackSpeed = 1.12,
		sheetAsset = "",
		lineRegions = {},
	},
	npc_applicant_bg = {
		backend = "TTS",
		voiceId = "5", -- US male #2 (slightly nervous, quicker applicant)
		pitch = 1.4,
		speed = 1.08,
		volume = 2.6,
		autoLocalize = false,
		blipSoundId = DEFAULT_BLIP_SOUND,
		blipPlaybackSpeed = 1.02,
		sheetAsset = "",
		lineRegions = {},
	},
	bg_applicant_2 = {
		backend = "TTS",
		voiceId = "6", -- US female #2 (quiet, tense applicant)
		pitch = 1.8,
		speed = 1.04,
		volume = 2.6,
		autoLocalize = false,
		blipSoundId = DEFAULT_BLIP_SOUND,
		blipPlaybackSpeed = 1.22,
		sheetAsset = "",
		lineRegions = {},
	},

	-- Annex 06 Corporate Staff (distinct voiceIds: "1", "2", "7")
	npc_supervisor = {
		backend = "TTS",
		voiceId = "1", -- British male (measured, authoritarian supervisor)
		pitch = -1.6,
		speed = 0.9,
		volume = 3.0,
		autoLocalize = false,
		blipSoundId = DEFAULT_BLIP_SOUND,
		blipPlaybackSpeed = 0.84,
		sheetAsset = "",
		lineRegions = {},
	},
	npc_researcher = {
		backend = "TTS",
		voiceId = "2", -- British female (sharp, urgent researcher)
		pitch = -0.6,
		speed = 1.05,
		volume = 2.9,
		autoLocalize = false,
		blipSoundId = DEFAULT_BLIP_SOUND,
		blipPlaybackSpeed = 1.08,
		sheetAsset = "",
		lineRegions = {},
	},
	bg_archivist = {
		backend = "TTS",
		voiceId = "7", -- Australian male (dry, weary archivist)
		pitch = -1.0,
		speed = 0.92,
		volume = 2.7,
		autoLocalize = false,
		blipSoundId = DEFAULT_BLIP_SOUND,
		blipPlaybackSpeed = 0.9,
		sheetAsset = "",
		lineRegions = {},
	},

	-- Annex 06 AI Coworkers (distinct voiceIds/signatures: "8", "11", "4" low/slow)
	coworker_1 = {
		backend = "TTS",
		voiceId = "8", -- Australian female (steady Index Associate)
		pitch = 0.8,
		speed = 1.02,
		volume = 2.7,
		autoLocalize = false,
		blipSoundId = DEFAULT_BLIP_SOUND,
		blipPlaybackSpeed = 1.16,
		sheetAsset = "",
		lineRegions = {},
	},
	coworker_2 = {
		backend = "TTS",
		voiceId = "11", -- Extended male voice (brisk Audit Courier)
		pitch = -0.4,
		speed = 1.01,
		volume = 1.65,
		autoLocalize = false,
		blipSoundId = DEFAULT_BLIP_SOUND,
		blipPlaybackSpeed = 0.96,
		sheetAsset = "",
		lineRegions = {},
	},
	coworker_3 = {
		backend = "TTS",
		voiceId = "4", -- US female #1 with distinct low/calm signature
		pitch = -1.2,
		speed = 0.91,
		volume = 2.7,
		autoLocalize = false,
		blipSoundId = DEFAULT_BLIP_SOUND,
		blipPlaybackSpeed = 1.04,
		sheetAsset = "",
		lineRegions = {},
	},
} :: { [string]: NpcVoiceProfile }

-- Name lookup aliases so callers can resolve by either NPC id or display name
NpcVoiceProfiles.NAME_TO_ID = {
	["Officer Gideon Rook"] = "npc_security_lobby",
	["Officer Rook"] = "npc_security_lobby",
	["Mr. Crane"] = "security_enforcer",
	["Malcolm Crane"] = "security_enforcer",
	["Clara Vance"] = "npc_receptionist",
	["Toby Mercer"] = "npc_applicant_bg",
	["Mina Cho"] = "bg_applicant_2",
	["Director Aris Thorne"] = "npc_supervisor",
	["Dr. Nadia Kestrel"] = "npc_researcher",
	["Hollis Grant"] = "bg_archivist",
	["Elena Park"] = "coworker_1",
	["Elena Park (M-0602)"] = "coworker_1",
	["Marcus Bell"] = "coworker_2",
	["Marcus Bell (M-0603)"] = "coworker_2",
	["Daria Sato"] = "coworker_3",
	["Daria Sato (M-0604)"] = "coworker_3",
} :: { [string]: string }

NpcVoiceProfiles.FALLBACK = {
	backend = "TTS",
	voiceId = "3",
	pitch = -0.5,
	speed = 0.95,
	volume = 2.5,
	autoLocalize = false,
	blipSoundId = DEFAULT_BLIP_SOUND,
	blipPlaybackSpeed = 1.0,
	sheetAsset = "",
	lineRegions = {},
} :: NpcVoiceProfile

function NpcVoiceProfiles.resolve(npcIdOrName: string?): (NpcVoiceProfile, string)
	if not npcIdOrName or npcIdOrName == "" then
		return NpcVoiceProfiles.FALLBACK, "fallback"
	end
	local cleaned = string.gsub(npcIdOrName, "^NPC_", "")
	local direct = NpcVoiceProfiles.BY_ID[cleaned]
	if direct then
		return direct, cleaned
	end
	local mapped = NpcVoiceProfiles.NAME_TO_ID[cleaned]
	if mapped and NpcVoiceProfiles.BY_ID[mapped] then
		return NpcVoiceProfiles.BY_ID[mapped], mapped
	end
	return NpcVoiceProfiles.FALLBACK, cleaned
end

-- Startup validation: warns in Output if any two NPCs share the exact same voiceId + pitch + speed signature
-- or if both "9" and "10" are assigned to separate NPCs.
function NpcVoiceProfiles.validate(): boolean
	local seenSignatures: { [string]: string } = {}
	local hasVoice9: string? = nil
	local hasVoice10: string? = nil
	local ok = true

	for npcId, prof in pairs(NpcVoiceProfiles.BY_ID) do
		local sig = string.format("%s|%.2f|%.2f", prof.voiceId, prof.pitch, prof.speed)
		if seenSignatures[sig] then
			warn(
				string.format(
					"[NpcVoiceProfiles] Duplicate voice signature (%s) shared by '%s' and '%s'",
					sig,
					seenSignatures[sig],
					npcId
				)
			)
			ok = false
		else
			seenSignatures[sig] = npcId
		end

		if prof.voiceId == "9" then
			hasVoice9 = npcId
		elseif prof.voiceId == "10" then
			hasVoice10 = npcId
		end
	end

	if hasVoice9 and hasVoice10 then
		warn(
			string.format(
				"[NpcVoiceProfiles] Avoid assigning both voiceId '9' (%s) and '10' (%s) to separate NPCs",
				hasVoice9,
				hasVoice10
			)
		)
		ok = false
	end

	return ok
end

return NpcVoiceProfiles
