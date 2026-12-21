--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local bindActor = require("./ActorCollision")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local MonetizationConfig = require(Shared:WaitForChild("MonetizationConfig"))
local Validate = require(Shared:WaitForChild("Validate"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local ProgressionService = require("./ProgressionService")
local LobbyService = require("./LobbyService")

local AvatarService = {}

local allowAvatarToggle, clearAvatarRate = Validate.newRateLimiter(4, 2)

local function getTorso(character: Model): BasePart?
	local upper = character:FindFirstChild("UpperTorso")
	if upper and upper:IsA("BasePart") then
		return upper
	end
	local r6 = character:FindFirstChild("Torso")
	if r6 and r6:IsA("BasePart") then
		return r6
	end
	return nil
end

local function clearanceColor(level: number): Color3
	if level >= 3 then
		return Color3.fromRGB(135, 255, 227)
	elseif level == 2 then
		return Color3.fromRGB(243, 163, 49)
	end
	return Color3.fromRGB(230, 225, 206)
end

local function resolvePaletteColor(skinId: unknown, fallback: Color3): Color3
	if typeof(skinId) ~= "string" or #skinId == 0 then
		return fallback
	end
	local item = MonetizationConfig.getItemById(skinId)
	if item and item.paletteRgb and #item.paletteRgb == 3 then
		return Color3.fromRGB(item.paletteRgb[1], item.paletteRgb[2], item.paletteRgb[3])
	end
	return fallback
end

function AvatarService.applyAppearance(player: Player)
	local char = player.Character
	if not char then
		return
	end
	local torso = getTorso(char)
	if not torso then
		return
	end

	-- Remove only our own Meridian badge/trim folder; never touch the player's Roblox avatar!
	local existing = char:FindFirstChild("AftershiftAttire")
	if existing then
		existing:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = "AftershiftAttire"
	folder.Parent = char

	local employeeId = tostring(player:GetAttribute("EmployeeId") or "M-0601")
	local clearance = tonumber(player:GetAttribute("ClearanceLevel")) or 1
	local progress = ProgressionService.get(player)
	local lanyardSkinId = player:GetAttribute("EquippedLanyardSkin")
	local suitSkinId = player:GetAttribute("EquippedSuitSkin")
	local hasCustomLanyard = typeof(lanyardSkinId) == "string"
		and #lanyardSkinId > 0
		and lanyardSkinId ~= MonetizationConfig.DEFAULT_LANYARD_SKIN
	local hasCustomSuit = typeof(suitSkinId) == "string" and #suitSkinId > 0

	-- Physical Meridian Biotech Employee ID Badge clipped to chest
	local badge = Instance.new("Part")
	badge.Name = "MeridianBadge"
	badge.Size = Vector3.new(0.46, 0.62, 0.06)
	badge.Color = Color3.fromRGB(24, 40, 49)
	badge.Material = Enum.Material.SmoothPlastic
	badge.CanCollide = false
	badge.Massless = true
	badge.CFrame = torso.CFrame * CFrame.new(0.42, 0.25, -torso.Size.Z * 0.5 - 0.04)
	badge.Parent = folder

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = torso
	weld.Part1 = badge
	weld.Parent = badge

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 120
	gui.Parent = badge

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(24, 40, 49)
	label.Font = Enum.Font.Code
	label.TextScaled = true
	label.TextColor3 = clearanceColor(clearance)
	label.Text = employeeId .. "\nL" .. tostring(clearance)
	label.Parent = gui

	-- Optional corporate lanyard / suit lapel accent (preserves original avatar clothing & head)
	if progress.preferUniform or hasCustomLanyard then
		local lanyardColor = resolvePaletteColor(lanyardSkinId, Color3.fromRGB(35, 97, 104))
		local lanyard = Instance.new("Part")
		lanyard.Name = "MeridianLanyard"
		lanyard.Size = Vector3.new(0.14, 0.72, 0.05)
		lanyard.Color = lanyardColor
		lanyard.Material = if lanyardSkinId == "lanyard_brushed_clip" then Enum.Material.Metal else Enum.Material.Fabric
		lanyard.CanCollide = false
		lanyard.Massless = true
		lanyard.CFrame = torso.CFrame * CFrame.new(0.42, 0.62, -torso.Size.Z * 0.5 - 0.03)
		lanyard.Parent = folder

		local lWeld = Instance.new("WeldConstraint")
		lWeld.Part0 = torso
		lWeld.Part1 = lanyard
		lWeld.Parent = lanyard
	end

	if progress.preferUniform or hasCustomSuit then
		local lapelColor = resolvePaletteColor(suitSkinId, Color3.fromRGB(24, 40, 49))
		local lapel = Instance.new("Part")
		lapel.Name = "MeridianCollarTrim"
		lapel.Size = Vector3.new(torso.Size.X + 0.08, 0.24, torso.Size.Z + 0.08)
		lapel.Color = lapelColor
		lapel.Material = Enum.Material.Fabric
		lapel.CanCollide = false
		lapel.Massless = true
		lapel.CFrame = torso.CFrame * CFrame.new(0, torso.Size.Y * 0.42, 0)
		lapel.Parent = folder

		local trimWeld = Instance.new("WeldConstraint")
		trimWeld.Part0 = torso
		trimWeld.Part1 = lapel
		trimWeld.Parent = lapel
	end
end

function AvatarService.start(remoteMap: Remotes.RemoteMap)
	local function bindPlayer(player: Player)
		player.CharacterAdded:Connect(function(character)
			bindActor(character)
			task.defer(function()
				AvatarService.applyAppearance(player)
			end)
		end)
		player:GetAttributeChangedSignal("ClearanceLevel"):Connect(function()
			AvatarService.applyAppearance(player)
		end)
		player:GetAttributeChangedSignal("EmployeeId"):Connect(function()
			AvatarService.applyAppearance(player)
		end)
		player:GetAttributeChangedSignal("EquippedLanyardSkin"):Connect(function()
			AvatarService.applyAppearance(player)
		end)
		player:GetAttributeChangedSignal("EquippedSuitSkin"):Connect(function()
			AvatarService.applyAppearance(player)
		end)
		if player.Character then
			bindActor(player.Character)
			task.defer(function()
				AvatarService.applyAppearance(player)
			end)
		end
	end

	Players.PlayerAdded:Connect(bindPlayer)
	Players.PlayerRemoving:Connect(function(player: Player)
		clearAvatarRate(player)
	end)
	for _, p in ipairs(Players:GetPlayers()) do
		task.spawn(bindPlayer, p)
	end

	remoteMap.AvatarOption.OnServerEvent:Connect(function(player: Player, preferUniform: unknown)
		if not allowAvatarToggle(player) then
			return
		end
		if typeof(preferUniform) ~= "boolean" then
			return
		end
		ProgressionService.setPreferUniform(player, preferUniform)
		AvatarService.applyAppearance(player)
		LobbyService.broadcastForPlayer(player)
		remoteMap.Notification:FireClient(
			player,
			if preferUniform then "MERIDIAN UNIFORM ACCENT ENABLED" else "PERSONAL ATTIRE + BADGE ONLY",
			false
		)
	end)
end

return AvatarService
