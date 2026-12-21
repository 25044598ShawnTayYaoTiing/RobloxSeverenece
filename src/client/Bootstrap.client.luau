--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))

local controllers = script.Parent:WaitForChild("Controllers")
local AudioController = require(controllers:WaitForChild("AudioController"))
local SoundManager = require(controllers:WaitForChild("SoundManager"))
local PlayerController = require(controllers:WaitForChild("PlayerController"))
local CctvController = require(controllers:WaitForChild("CctvController"))
local NpcVoiceController = require(controllers:WaitForChild("NpcVoiceController"))
local NpcAnimatorClient = require(controllers:WaitForChild("NpcAnimatorClient"))
local FlashlightController = require(controllers:WaitForChild("FlashlightController"))

local remoteMap = Remotes.waitForClientRemotes()

AudioController.start()
remoteMap.ModeChanged.OnClientEvent:Connect(function(mode: string)
	if mode == "Story" then
		AudioController.setAmbienceZone("Annex", 2.0)
	else
		AudioController.setAmbienceZone("Lobby", 1.5)
	end
end)
remoteMap.PlayerCaptured.OnClientEvent:Connect(function()
	SoundManager.play2D("CaptureSting")
end)
PlayerController.start(remoteMap)
FlashlightController.start(remoteMap)
CctvController.start(remoteMap)
NpcVoiceController.start(remoteMap)
NpcAnimatorClient.start()
require(controllers:WaitForChild("NightDesk")).start(remoteMap)
