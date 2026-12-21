--!strict

local CollectionService = game:GetService("CollectionService")

return function(t: any)
	local annex = workspace:FindFirstChild("AFTERSHIFT")
	if not annex or annex:GetAttribute("Annex") ~= 6 or #CollectionService:GetTagged("AftershiftDoor") == 0 then
		return
	end

	t.test("integrated map uses AFTERSHIFT root and suppresses greybox fallback", function()
		t.expect.truthy(annex ~= nil)
		t.expect.falsy(workspace:FindFirstChild("AftershiftGreybox"))
	end)

	t.test("all 20 contract tag categories are present in integrated place", function()
		local expected = {
			AftershiftClockIn = 1,
			AftershiftTerminal = 1,
			AftershiftDocumentPickup = 1,
			AftershiftDocumentDrop = 1,
			AftershiftEquipment = 1,
			AftershiftMachinery = 1,
			AftershiftEvidence = 2,
			AftershiftClearanceCard = 2,
			AftershiftElevator = 1,
			AftershiftOverrideConsole = 1,
			AftershiftCctvConsole = 1,
			AftershiftCamera = 8,
			AftershiftLight = 48,
			AftershiftAnomalyProp = 1,
			AftershiftPatrolNode = 8,
			AftershiftDoor = 8,
			AftershiftLobbySpawn = 1,
			AftershiftLobbyQueuePod = 3,
			AftershiftNpcSpawn = 8,
			AftershiftCinematicCamera = 3,
		}
		for tag, count in pairs(expected) do
			t.expect.equal(#CollectionService:GetTagged(tag), count)
		end
	end)

	t.test("Lockdown preserves a badge route from all four departments", function()
		local logic = require(game.ReplicatedStorage.Shared.ShiftLogic)
		local exits: { [string]: boolean } = {}
		local sealed = 0
		for _, door in CollectionService:GetTagged("AftershiftDoor") do
			if logic.isLockdownBulkhead(tostring(door:GetAttribute("DoorId"))) then
				sealed += 1
			else
				t.expect.truthy(door:IsA("BasePart") and math.abs(door.Position.X) <= 7)
				exits[tostring(door:GetAttribute("Department"))] = true
			end
		end
		t.expect.equal(sealed, 4)
		for _, dept in { "01 INDEX", "02 AUDIT", "03 ASSAY", "04 WATCH" } do
			t.expect.truthy(exits[dept])
		end
	end)

	t.test("actors pass each other but still collide with the building", function()
		local physics = game:GetService("PhysicsService")
		t.expect.falsy(physics:CollisionGroupsAreCollidable("MeridianActors", "MeridianActors"))
		t.expect.truthy(physics:CollisionGroupsAreCollidable("MeridianActors", "Default"))
		for _, m in workspace:WaitForChild("AftershiftNPCs"):GetChildren() do
			local root = m:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				t.expect.equal(root.CollisionGroup, "MeridianActors")
			end
		end
	end)

	t.test("Level 06 and Level 07 personnel lift cabins exist for two-floor travel", function()
		local found = { ["6N"] = false, ["6S"] = false, ["7N"] = false, ["7S"] = false }
		for _, child in ipairs(annex:GetChildren()) do
			local code = child.Name:match("^Lift([67][NS]) ")
			if code then
				found[code] = true
			end
		end
		t.expect.truthy(found["6N"])
		t.expect.truthy(found["6S"])
		t.expect.truthy(found["7N"])
		t.expect.truthy(found["7S"])
	end)

	t.test("employees have articulated joints and readable portraits", function()
		local npcs = workspace:FindFirstChild("AftershiftNPCs")
		t.expect.truthy(npcs ~= nil)
		if npcs then
			t.expect.truthy(#npcs:GetChildren() >= 7)
			for _, model in ipairs(npcs:GetChildren()) do
				local hum = model:FindFirstChildOfClass("Humanoid")
				t.expect.truthy(hum ~= nil)
				if hum then
					t.expect.equal(hum.RigType, Enum.HumanoidRigType.R6)
				end
				t.expect.truthy(model:FindFirstChild("Torso") ~= nil)
				for _, name in { "Neck", "LeftKnee", "RightKnee", "LeftAnkle", "RightAnkle", "LeftElbow", "RightElbow" } do
					local joint = model:FindFirstChild(name, true)
					t.expect.truthy(joint and joint:IsA("Motor6D") and joint.Part0 and joint.Part1)
				end
				t.expect.truthy(model:FindFirstChild("Mouth") ~= nil)
				t.expect.falsy(model:FindFirstChildOfClass("BillboardGui") or model:FindFirstChild("Nameplate", true))
			end
		end
	end)

	t.test("only active encounters have one R6 Mr. Crane", function()
		local phase = workspace:GetAttribute("ProctorPhase")
		t.expect.truthy(typeof(phase) == "string")
		local active = phase == "Anomalies" or phase == "Investigation" or phase == "Lockdown" or phase == "Escape"
		local count = 0
		for _, child in workspace:GetChildren() do
			if child.Name == "MrCrane" then
				count += 1
			end
		end
		t.expect.equal(count, if active then 1 else 0)
		local crane = workspace:FindFirstChild("MrCrane")
		if crane then
			local hum = crane:FindFirstChildOfClass("Humanoid")
			t.expect.truthy(hum ~= nil)
			if hum then
				t.expect.equal(hum.RigType, Enum.HumanoidRigType.R6)
			end
			t.expect.truthy(crane:FindFirstChild("Torso") ~= nil)
			t.expect.truthy(crane:FindFirstChild("Head") ~= nil)
			t.expect.falsy(crane:FindFirstChild("Visor") ~= nil)
		end
	end)

	t.test("open glass horror atrium and four recessed elevator queue bays exist", function()
		local atrium = workspace:FindFirstChild("AftershiftLobbyAtrium")
		t.expect.truthy(atrium ~= nil)
		if atrium then
			t.expect.truthy(atrium:FindFirstChild("TerrazzoFloor") ~= nil)
			t.expect.truthy(atrium:FindFirstChild("GlassCurtainWalls") ~= nil)
			t.expect.truthy(atrium:FindFirstChild("ReceptionDesk") ~= nil)
		end

		local boxesFolder = workspace:FindFirstChild("AftershiftLobbyBoxes")
		t.expect.truthy(boxesFolder ~= nil)
		if boxesFolder then
			for _, id in ipairs({ "Box_1P", "Box_2P", "Box_3P", "Box_4P" }) do
				local box = boxesFolder:FindFirstChild(id)
				t.expect.truthy(box ~= nil)
				t.expect.truthy(box and box:FindFirstChild("SignBoard") ~= nil)
				t.expect.truthy(box and box:FindFirstChild("DoorLeft") ~= nil)
			end
		end
	end)

	t.test("NpcVoiceProfiles assigns unique voice signatures without duplicate 9/10", function()
		local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
		local NpcVoiceProfiles = require(Shared:WaitForChild("NpcVoiceProfiles"))
		t.expect.truthy(NpcVoiceProfiles.validate())
		local rook = NpcVoiceProfiles.resolve("Officer Gideon Rook")
		t.expect.equal(rook.backend, "TTS")
		t.expect.truthy(rook.pitch < 0 and rook.speed < 0.95)
	end)

	t.test("AdminConfig enforces permanent Owner UserId and strict role hierarchy", function()
		local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
		local AdminConfig = require(Shared:WaitForChild("AdminConfig"))
		t.expect.equal(AdminConfig.OWNER_USER_ID, 440329949)
		t.expect.truthy(AdminConfig.isPermanentOwner(440329949))
		t.expect.falsy(AdminConfig.isPermanentOwner(1))
		-- Hierarchy checks
		t.expect.truthy(AdminConfig.canExecute(100, "GrantRole"))
		t.expect.falsy(AdminConfig.canExecute(50, "GrantRole"))
		t.expect.falsy(AdminConfig.canExecute(0, "Heal"))
		t.expect.truthy(AdminConfig.canAssignRole(100, "HeadAdmin"))
		t.expect.falsy(AdminConfig.canAssignRole(75, "Admin"))
		t.expect.truthy(AdminConfig.canAssignRole(75, "Moderator"))
		t.expect.falsy(AdminConfig.canTarget(75, 100, false, false))
		t.expect.falsy(AdminConfig.canTarget(50, 50, false, false))
		t.expect.truthy(AdminConfig.canTarget(100, 75, false, false))
	end)

	t.test("Wave 1 remotes exist under ReplicatedStorage.AftershiftRemotes", function()
		local ReplicatedStorage = game:GetService("ReplicatedStorage")
		local remotesFolder = ReplicatedStorage:FindFirstChild("AftershiftRemotes")
		t.expect.truthy(remotesFolder ~= nil)
		for _, remoteName in ipairs({
			"FlashlightToggle",
			"MonetizationAction",
			"MonetizationSnapshot",
			"HandbookSync",
			"OversightPing",
		}) do
			local remote = remotesFolder and remotesFolder:FindFirstChild(remoteName)
			t.expect.truthy(remote ~= nil and remote:IsA("RemoteEvent"))
		end
	end)

	t.test(
		"MonetizationService validates mock purchase, Scrip balance, reinstatement cap, and self-gift rejection",
		function()
			local Players = game:GetService("Players")
			local ReplicatedStorage = game:GetService("ReplicatedStorage")
			local ServerScriptService = game:GetService("ServerScriptService")

			local Shared = ReplicatedStorage:WaitForChild("Shared")
			local MonetizationConfig = require(Shared:WaitForChild("MonetizationConfig"))

			local serverRoot = ServerScriptService:FindFirstChild("Server")
			local servicesFolder = serverRoot and serverRoot:FindFirstChild("Services")
			local serviceModule = servicesFolder and servicesFolder:FindFirstChild("MonetizationService")
			t.expect.truthy(serviceModule ~= nil and serviceModule:IsA("ModuleScript"))

			local okReq, serviceOrErr = pcall(require, serviceModule)
			t.expect.truthy(okReq and typeof(serviceOrErr) == "table")
			local MonetizationService: any = serviceOrErr

			-- Verify shared 1-per-shift cap and self-gift invariants directly.
			t.expect.equal(MonetizationConfig.canPurchaseReinstatement("Lockdown", false, false, 0), true)
			t.expect.equal(MonetizationConfig.canPurchaseReinstatement("Lockdown", false, false, 1), false)
			t.expect.equal(MonetizationConfig.isValidGiftTarget(100, 100), false)

			local testPlayer = Players:GetPlayers()[1]
			if testPlayer and typeof(MonetizationService) == "table" then
				t.expect.equal(MonetizationConfig.isValidGiftTarget(testPlayer.UserId, testPlayer.UserId), false)

				-- Verify snapshot and non-mutating Scrip award rejection on invalid amounts.
				if typeof(MonetizationService.getPlayerSnapshot) == "function" then
					local beforeSnap = MonetizationService.getPlayerSnapshot(testPlayer)
					t.expect.truthy(typeof(beforeSnap) == "table" and typeof(beforeSnap.scrip) == "number")
					if typeof(MonetizationService.awardScrip) == "function" then
						MonetizationService.awardScrip(testPlayer, 0, "unit_test_zero")
						MonetizationService.awardScrip(testPlayer, -50, "unit_test_negative")
						MonetizationService.awardScrip(testPlayer, 0 / 0, "unit_test_nan")
						local afterSnap = MonetizationService.getPlayerSnapshot(testPlayer)
						t.expect.equal(afterSnap.scrip, beforeSnap.scrip)
					end
				end

				-- Safe Studio mock purchase validation: invalid item and self-gift must both be rejected cleanly.
				if typeof(MonetizationService.mockPurchaseForTest) == "function" then
					local invalidOk =
						MonetizationService.mockPurchaseForTest(testPlayer, "__invalid_unit_test_item__", nil)
					t.expect.falsy(invalidOk)

					local selfGiftOk = MonetizationService.mockPurchaseForTest(
						testPlayer,
						"gift_continuity_reinstatement",
						testPlayer.UserId
					)
					t.expect.falsy(selfGiftOk)
				end
			end
		end
	)

	t.test("FlashlightService exists and player flashlight attributes are sane", function()
		local Players = game:GetService("Players")
		local ReplicatedStorage = game:GetService("ReplicatedStorage")
		local ServerScriptService = game:GetService("ServerScriptService")

		local Shared = ReplicatedStorage:WaitForChild("Shared")
		local MonetizationConfig = require(Shared:WaitForChild("MonetizationConfig"))

		local serverRoot = ServerScriptService:FindFirstChild("Server")
		local servicesFolder = serverRoot and serverRoot:FindFirstChild("Services")
		local serviceModule = servicesFolder and servicesFolder:FindFirstChild("FlashlightService")
		t.expect.truthy(serviceModule ~= nil and serviceModule:IsA("ModuleScript"))

		local okReq, serviceOrErr = pcall(require, serviceModule)
		t.expect.truthy(okReq and typeof(serviceOrErr) == "table")

		for _, player in ipairs(Players:GetPlayers()) do
			local flashlightOn = player:GetAttribute("FlashlightOn")
			if flashlightOn ~= nil then
				t.expect.equal(typeof(flashlightOn), "boolean")
			end
			local equippedSkin = player:GetAttribute("EquippedTorchSkin")
			if equippedSkin ~= nil then
				t.expect.truthy(typeof(equippedSkin) == "string" and #equippedSkin > 0)
				t.expect.truthy(MonetizationConfig.getItemById(equippedSkin) ~= nil)
			end
		end
	end)

	t.test("Level 07 recall log discovery prompts are attached dynamically when Level 07 geometry exists", function()
		local hasLevel07Models = false
		local recallPromptCount = 0
		for _, desc in ipairs(annex:GetDescendants()) do
			if desc:IsA("BasePart") and desc.Position.Y < -10 then
				hasLevel07Models = true
			elseif desc:IsA("ProximityPrompt") then
				local action = desc.ActionText
				if action == "Play Tape" or action == "Inspect Log" then
					local parent = desc.Parent
					local posY: number? = nil
					if parent and parent:IsA("BasePart") then
						posY = parent.Position.Y
					elseif parent and parent:IsA("Attachment") then
						posY = parent.WorldPosition.Y
					end
					if posY and posY < -10 then
						recallPromptCount += 1
					end
				end
			end
		end

		if hasLevel07Models then
			t.expect.truthy(recallPromptCount >= 1)
		end
	end)

	t.test("SoundManager exposes required sound keys with valid id, fallbackId, and bus", function()
		local StarterPlayer = game:GetService("StarterPlayer")
		local starterScripts = StarterPlayer:FindFirstChild("StarterPlayerScripts")
		local clientFolder = starterScripts and starterScripts:FindFirstChild("Client")
		local controllers = clientFolder and clientFolder:FindFirstChild("Controllers")
		local soundManagerModule = controllers and controllers:FindFirstChild("SoundManager")
		t.expect.truthy(soundManagerModule ~= nil and soundManagerModule:IsA("ModuleScript"))

		local okReq, soundManagerOrErr = pcall(require, soundManagerModule)
		t.expect.truthy(okReq and typeof(soundManagerOrErr) == "table")
		local soundManager: any = soundManagerOrErr
		t.expect.truthy(typeof(soundManager.SOUNDS) == "table")

		local validBuses: { [string]: boolean } = {
			UI = true,
			SFX = true,
			Ambience = true,
		}
		for _, key in ipairs({
			"TorchClick",
			"HandbookPage",
			"ReinstatementChime",
			"StaticPing",
			"CaptureSting",
			"CrtBoot",
			"ElevatorDing",
			"KeycardScan",
			"FluorescentHum",
			"LobbyRoomTone",
			"HardwareAmbience",
		}) do
			local spec = soundManager.SOUNDS[key]
			t.expect.truthy(spec ~= nil)
			if spec then
				t.expect.truthy(typeof(spec.id) == "string" and #spec.id > 0)
				t.expect.truthy(typeof(spec.fallbackId) == "string" and #spec.fallbackId > 0)
				t.expect.truthy(validBuses[spec.bus] == true)
			end
		end
	end)
end
