--!strict
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local zone = require(script.Parent.CabZone)
type Cab = {
	panel: BasePart,
	display: TextLabel,
	doors: { [BasePart]: CFrame },
	open: boolean,
}
local travel = TweenInfo.new(0.85, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)

local function setOpen(cab: Cab, open: boolean)
	if cab.open == open then
		return
	end
	cab.open = open
	for door, closed in cab.doors do
		local dx = if open then math.sign(closed.X) * 4 else 0
		TweenService:Create(door, travel, { CFrame = closed + Vector3.new(dx, 0, 0) }):Play()
	end
end

-- The back panel faces the entrance. Its local positive Z points into the lobby.
local function occupants(cab: Cab): ({ Model }, boolean)
	local riders: { Model } = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local hum = character and character:FindFirstChildOfClass("Humanoid")
		if not character or not hum or hum.Health <= 0 or character:GetAttribute("DeadIsolated") == true then
			continue
		end
		local pos = cab.panel.CFrame:PointToObjectSpace(character:GetPivot().Position)
		local state = zone(pos.X, pos.Y, pos.Z)
		if state == "doorway" then
			return {}, true
		elseif state == "aboard" then
			table.insert(riders, character)
		end
	end
	return riders, false
end

local function findCab(model: Instance): Cab?
	local panel = model:FindFirstChild("Travel")
	if not panel or not panel:IsA("BasePart") then
		return nil
	end
	local display = panel:FindFirstChildWhichIsA("TextLabel", true)
	if not display then
		return nil
	end
	local doors: { [BasePart]: CFrame } = {}
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") and child.Name == "Door" then
			doors[child] = child.CFrame
		end
	end
	return { panel = panel, display = display, doors = doors, open = false }
end

local function connect(annex: Instance)
	local cabs: { [string]: Cab } = {}
	local locked: { [string]: boolean } = {}
	for _, model in annex:GetChildren() do
		if model.Name:match("^Lift[67][NS] ") then
			local cab = findCab(model)
			if cab then
				cabs[model.Name:sub(5, 6)] = cab
			end
		end
	end
	return function(panel: BasePart, player: Player)
		local caller = player.Character
		if not caller then
			return
		end
		local model = panel.Parent
		if not model then
			return
		end
		local key = model.Name:sub(5, 6)
		local side = key:sub(2)
		local cab = cabs[key]
		local other = cabs[(if key:sub(1, 1) == "6" then "7" else "6") .. side]
		if not cab or not other or locked[side] then
			return
		end
		if panel.Name == "Lift" then
			setOpen(cab, true)
			return
		end
		local riders, blocked = occupants(cab)
		local waiting, obstruction = occupants(other)
		if not table.find(riders, caller) then
			return
		end
		locked[side] = true
		local message = cab.display.Text
		if blocked or obstruction or #waiting > 0 then
			cab.display.Text = "WAIT / CLEAR"
			task.wait(1.2)
		else
			setOpen(cab, false)
			setOpen(other, false)
			cab.display.Text = "IN TRANSIT"
			task.wait(1.4)
			local aboard, unsafe = occupants(cab)
			local arrivals, occupied = occupants(other)
			if not unsafe and not occupied and #arrivals == 0 and table.find(aboard, caller) then
				local delta = other.panel.Position - cab.panel.Position
				for _, character in aboard do
					if table.find(riders, character) then
						character:PivotTo(character:GetPivot() + delta)
					end
				end
			end
			setOpen(other, true)
			setOpen(cab, true)
			task.wait(0.95)
		end
		cab.display.Text = message
		locked[side] = nil
	end
end
return connect
