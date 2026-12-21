--!strict
if not game:GetService("RunService"):IsStudio() then
	return
end
local service = game:GetService("StudioTestService")
local players = game:GetService("Players")
local probe = Instance.new("RemoteEvent")
probe.Name = "DuoProbe"
local seen: { [Player]: string } = {}
probe.OnServerEvent:Connect(function(player, key)
	if type(key) == "string" then
		seen[player] = key
	end
end)
probe.Parent = game:GetService("ReplicatedStorage")
local function check(name: string, predicate: () -> boolean, limit: number)
	local deadline = os.clock() + limit
	while not predicate() do
		if os.clock() >= deadline then
			local report = { name }
			for p, key in seen do
				table.insert(report, p.Name .. "=" .. key)
			end
			error(table.concat(report, " "))
		end
		task.wait(0.2)
	end
	print("Duo passed", name)
end
local function run()
	check("two clients ready", function()
		local list = players:GetPlayers()
		return #list == 2 and seen[list[1]] ~= nil and seen[list[2]] ~= nil
	end, 65)
	local a, b = table.unpack(players:GetPlayers())
	local function move(p: Player, x: number)
		local char = assert(p.Character, "missing character")
		char:PivotTo(CFrame.new(x, 4.2, 147))
	end
	move(a, -10)
	move(b, -6)
	check("duo queue and two replicated coworkers", function()
		return seen[a] == "Story/ClockIn/2/2" and seen[b] == seen[a]
	end, 22)
	probe:FireClient(b, "leave")
	check("return and AI replacement", function()
		return seen[a] == "Story/ClockIn/1/3" and string.sub(seen[b], 1, 5) == "Lobby"
	end, 12)
	task.wait(2)
	move(b, -24)
	task.wait(7)
	assert(seen[a] == "Story/ClockIn/1/3" and string.sub(seen[b], 1, 5) == "Lobby", "queue overwrote shift")
	probe:FireClient(a, "disconnect")
	check("disconnect releases queued solo", function()
		return #players:GetPlayers() == 1 and seen[b] == "Story/ClockIn/1/3"
	end, 20)
	return "PASS duo launch, roster, return, exclusion, disconnect, solo relaunch"
end
local ok, result = pcall(run)
local report = if ok then result else "FAIL " .. tostring(result)
print(report)
service:EndTest(report)
