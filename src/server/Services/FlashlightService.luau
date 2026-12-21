--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MonetizationConfig = require(Shared:WaitForChild("MonetizationConfig"))
local Validate = require(Shared:WaitForChild("Validate"))

local PlayerStateService = require("./PlayerStateService")

export type FlashlightRemoteMap = {
	FlashlightToggle: RemoteEvent,
}

local DEFAULT_TORCH_SKIN = "torch_standard_bakelite"

local VALID_TORCH_SKINS: { [string]: boolean } = {}
for _, item in ipairs(MonetizationConfig.FLASHLIGHT_SKINS) do
	VALID_TORCH_SKINS[item.id] = true
end

local FlashlightService = {}

local activeRemotes: FlashlightRemoteMap? = nil
local torchOnByPlayer: { [Player]: boolean } = {}
local playerConnections: { [Player]: { RBXScriptConnection } } = {}
local allowToggle, clearToggleRate = Validate.newRateLimiter(5, 1)
local started = false

local function resolveSkinId(player: Player): string
	local attr = player:GetAttribute("EquippedTorchSkin")
	if typeof(attr) == "string" and VALID_TORCH_SKINS[attr] then
		return attr
	end
	return DEFAULT_TORCH_SKIN
end

local function isPlayerEligible(player: Player): boolean
	local rec = PlayerStateService.get(player)
	if rec then
		return rec.alive and not rec.escaped
	end
	local char = player.Character
	if char then
		if char:GetAttribute("DeadIsolated") == true then
			return false
		end
		local humanoid = char:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health <= 0 then
			return false
		end
	end
	return true
end

local function broadcastState(player: Player, isOn: boolean)
	local skinId = resolveSkinId(player)
	player:SetAttribute("FlashlightOn", isOn)
	if activeRemotes then
		activeRemotes.FlashlightToggle:FireAllClients(player.UserId, isOn, skinId)
	end
end

local function applyTorchState(player: Player, isOn: boolean, forceBroadcast: boolean?)
	local prev = torchOnByPlayer[player] == true
	torchOnByPlayer[player] = isOn
	if forceBroadcast or prev ~= isOn or player:GetAttribute("FlashlightOn") ~= isOn then
		broadcastState(player, isOn)
	end
end

local function disconnectPlayer(player: Player)
	local conns = playerConnections[player]
	if conns then
		for _, conn in ipairs(conns) do
			conn:Disconnect()
		end
		playerConnections[player] = nil
	end
end

local function bindCharacter(player: Player, character: Model)
	local conns = playerConnections[player]
	if not conns then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		local waited = character:WaitForChild("Humanoid", 5)
		if waited and waited:IsA("Humanoid") then
			humanoid = waited
		end
	end
	if not humanoid or not playerConnections[player] then
		return
	end
	table.insert(
		conns,
		humanoid.Died:Connect(function()
			FlashlightService.setForceOff(player)
		end)
	)
end

local function onPlayerAdded(player: Player)
	disconnectPlayer(player)
	local conns: { RBXScriptConnection } = {}
	playerConnections[player] = conns

	torchOnByPlayer[player] = false
	player:SetAttribute("FlashlightOn", false)

	local existingSkin = player:GetAttribute("EquippedTorchSkin")
	if typeof(existingSkin) ~= "string" or not VALID_TORCH_SKINS[existingSkin] then
		player:SetAttribute("EquippedTorchSkin", DEFAULT_TORCH_SKIN)
	end

	table.insert(
		conns,
		player:GetAttributeChangedSignal("EquippedTorchSkin"):Connect(function()
			local isOn = torchOnByPlayer[player] == true
			broadcastState(player, isOn)
		end)
	)

	table.insert(
		conns,
		player.CharacterAdded:Connect(function(character: Model)
			task.spawn(bindCharacter, player, character)
		end)
	)

	if player.Character then
		task.spawn(bindCharacter, player, player.Character)
	end
end

local function onPlayerRemoving(player: Player)
	disconnectPlayer(player)
	torchOnByPlayer[player] = nil
	clearToggleRate(player)
end

function FlashlightService.isPlayerTorchOn(player: Player): boolean
	return torchOnByPlayer[player] == true
end

function FlashlightService.setForceOff(player: Player)
	if not player.Parent then
		torchOnByPlayer[player] = nil
		return
	end
	applyTorchState(player, false, true)
end

function FlashlightService.resetAllForShift()
	for _, player in ipairs(Players:GetPlayers()) do
		applyTorchState(player, false, true)
	end
	for player in pairs(torchOnByPlayer) do
		if not player.Parent then
			torchOnByPlayer[player] = nil
		end
	end
end

function FlashlightService.start(remoteMap: FlashlightRemoteMap)
	if started then
		return
	end
	started = true
	activeRemotes = remoteMap

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)

	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(onPlayerAdded, player)
	end

	remoteMap.FlashlightToggle.OnServerEvent:Connect(function(player: Player, desiredOn: unknown)
		if not allowToggle(player) then
			return
		end

		if not isPlayerEligible(player) then
			if torchOnByPlayer[player] then
				applyTorchState(player, false, true)
			end
			return
		end

		local nextState: boolean
		if desiredOn == nil then
			nextState = not (torchOnByPlayer[player] == true)
		elseif typeof(desiredOn) == "boolean" then
			nextState = desiredOn
		else
			return
		end

		applyTorchState(player, nextState, false)
	end)
end

return FlashlightService
