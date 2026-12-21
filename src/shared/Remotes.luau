--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require("./Constants")

local Remotes = {}

export type RemoteMap = {
	NightWire: RemoteEvent,
	MovementState: RemoteEvent,
	SubmitTerminal: RemoteEvent,
	SubmitRepair: RemoteEvent,
	RequestReset: RemoteEvent,
	LobbyAction: RemoteEvent,
	AvatarOption: RemoteEvent,
	SkipCinematic: RemoteEvent,
	ReturnToLobby: RemoteEvent,
	ShiftSnapshot: RemoteEvent,
	TaskPrompt: RemoteEvent,
	HorrorCue: RemoteEvent,
	DisruptionCue: RemoteEvent,
	Notification: RemoteEvent,
	SurveillanceAlert: RemoteEvent,
	LobbySnapshot: RemoteEvent,
	DialogueCue: RemoteEvent,
	CinematicCue: RemoteEvent,
	ModeChanged: RemoteEvent,
	AdminAction: RemoteEvent,
	AdminSnapshot: RemoteEvent,
	CctvAction: RemoteEvent,
	CctvState: RemoteEvent,
	SpectateAction: RemoteEvent,
	PlayerCaptured: RemoteEvent,
	EncounterCue: RemoteEvent,
	FlashlightToggle: RemoteEvent,
	MonetizationAction: RemoteEvent,
	MonetizationSnapshot: RemoteEvent,
	HandbookSync: RemoteEvent,
	OversightPing: RemoteEvent,
}

local REMOTE_NAMES = {
	"NightWire",
	"MovementState",
	"SubmitTerminal",
	"SubmitRepair",
	"RequestReset",
	"LobbyAction",
	"AvatarOption",
	"SkipCinematic",
	"ReturnToLobby",
	"ShiftSnapshot",
	"TaskPrompt",
	"HorrorCue",
	"DisruptionCue",
	"Notification",
	"SurveillanceAlert",
	"LobbySnapshot",
	"DialogueCue",
	"CinematicCue",
	"ModeChanged",
	"AdminAction",
	"AdminSnapshot",
	"CctvAction",
	"CctvState",
	"SpectateAction",
	"PlayerCaptured",
	"EncounterCue",
	"FlashlightToggle",
	"MonetizationAction",
	"MonetizationSnapshot",
	"HandbookSync",
	"OversightPing",
}

function Remotes.createServerRemotes(): RemoteMap
	local folder = ReplicatedStorage:FindFirstChild(Constants.REMOTES.FolderName)
	if not folder or not folder:IsA("Folder") then
		local created = Instance.new("Folder")
		created.Name = Constants.REMOTES.FolderName
		created.Parent = ReplicatedStorage
		folder = created
	end

	local map: { [string]: RemoteEvent } = {}
	for _, name in ipairs(REMOTE_NAMES) do
		local existing = folder:FindFirstChild(name)
		if existing and existing:IsA("RemoteEvent") then
			map[name] = existing
		else
			local ev = Instance.new("RemoteEvent")
			ev.Name = name
			ev.Parent = folder
			map[name] = ev
		end
	end

	return map :: any
end

function Remotes.waitForClientRemotes(): RemoteMap
	local folder = ReplicatedStorage:WaitForChild(Constants.REMOTES.FolderName)
	local map: { [string]: RemoteEvent } = {}
	for _, name in ipairs(REMOTE_NAMES) do
		map[name] = folder:WaitForChild(name) :: RemoteEvent
	end
	return map :: any
end

return Remotes
