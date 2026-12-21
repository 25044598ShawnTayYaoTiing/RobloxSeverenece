--!strict
-- Only mapped by the temporary multiplayer Rojo project.
if not game:GetService("RunService"):IsStudio() then
	return
end
local replicated = game:GetService("ReplicatedStorage")
local remotes = replicated:WaitForChild("AftershiftRemotes")
local probe = replicated:WaitForChild("DuoProbe") :: RemoteEvent
local player = game:GetService("Players").LocalPlayer
local snapshots = remotes:WaitForChild("ShiftSnapshot") :: RemoteEvent
local last = ""
snapshots.OnClientEvent:Connect(function(s)
	if s.selfState.userId ~= player.UserId then
		return
	end
	local hud = player.PlayerGui:FindFirstChild("AftershiftHud")
	local staff = workspace:FindFirstChild("AftershiftNPCs")
	if not hud or not staff then
		return
	end
	local ai = 0
	for _, m in s.roster do
		if m.isAi and staff:FindFirstChild("NPC_" .. (m.displayName:gsub(" %[%s*AI%]$", ""))) then
			ai += 1
		end
	end
	local key = s.mode .. "/" .. s.phase .. "/" .. s.humanCount .. "/" .. ai
	if key ~= last then
		last = key
		probe:FireServer(key)
	end
end)
probe.OnClientEvent:Connect(function(command)
	if command == "leave" then
		(remotes:WaitForChild("ReturnToLobby") :: RemoteEvent):FireServer()
	elseif command == "disconnect" then
		game:GetService("StudioTestService"):LeaveTest()
	end
end)
