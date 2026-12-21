--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local sharedFolder = ReplicatedStorage:WaitForChild("Shared")
local WelcomeMessage = require(sharedFolder:WaitForChild("WelcomeMessage"))
local Remotes = require(sharedFolder:WaitForChild("Remotes"))

local servicesFolder = script.Parent:WaitForChild("Services")
local ProgressionService = require(servicesFolder:WaitForChild("ProgressionService"))
local GreyboxHarness = require(servicesFolder:WaitForChild("GreyboxHarness"))
local PlayerStateService = require(servicesFolder:WaitForChild("PlayerStateService"))
local LobbyService = require(servicesFolder:WaitForChild("LobbyService"))
local AvatarService = require(servicesFolder:WaitForChild("AvatarService"))
local AccessSurveillanceService = require(servicesFolder:WaitForChild("AccessSurveillanceService"))
local FlashlightService = require(servicesFolder:WaitForChild("FlashlightService"))

-- Keep starter greeting remote intact for existing test harness compatibility
local remotesFolder: Folder
local existingFolder = ReplicatedStorage:FindFirstChild("Remotes")
if existingFolder and existingFolder:IsA("Folder") then
	remotesFolder = existingFolder
else
	local newFolder = Instance.new("Folder")
	newFolder.Name = "Remotes"
	newFolder.Parent = ReplicatedStorage
	remotesFolder = newFolder
end

local greetingRemote: RemoteFunction
local existingRemote = remotesFolder:FindFirstChild("GetGreeting")
if existingRemote and existingRemote:IsA("RemoteFunction") then
	greetingRemote = existingRemote
else
	local newRemote = Instance.new("RemoteFunction")
	newRemote.Name = "GetGreeting"
	newRemote.Parent = remotesFolder
	greetingRemote = newRemote
end

local lastRequestAt: { [Player]: number } = {}
greetingRemote.OnServerInvoke = function(player: Player): string
	local now = os.clock()
	local lastRequest = lastRequestAt[player]
	if lastRequest and now - lastRequest < 1 then
		return "Please wait a moment and try again."
	end
	lastRequestAt[player] = now
	return WelcomeMessage.response()
end

Players.PlayerRemoving:Connect(function(player: Player)
	lastRequestAt[player] = nil
end)

-- Boot AFTERSHIFT gameplay services in dependency order
local remoteMap = Remotes.createServerRemotes()
ProgressionService.start()
GreyboxHarness.ensureTestFacility()
PlayerStateService.start(remoteMap)
LobbyService.start(remoteMap)
AvatarService.start(remoteMap)
FlashlightService.start(remoteMap)
require(servicesFolder:WaitForChild("DeadAir")).start(remoteMap)
require(servicesFolder:WaitForChild("NpcService")).start(remoteMap, true)
AccessSurveillanceService.start(remoteMap)
