--!nonstrict
-- Sessions hold the authoritative simulation. Only a key and its session number cross back.
local Shared = game:GetService("ReplicatedStorage").Shared
local Puzzles = require(Shared.DeadAirPuzzles)
local Recovery = require("./DeadAirCoopRecovery")
local Console = {}
function Console.canWire(count: number, monitor: boolean, operator: boolean): boolean
	return count == 1 or monitor == operator
end
function Console.nextChannel(finished: { [string]: boolean }, inUse: { [string]: boolean }): string?
	for _, kind in { "Stack", "Float", "Merge", "Echo" } do
		if not finished[kind] and not inUse[kind] then
			return kind
		end
	end
	return nil
end
local names = {
	Stack = "SignalStack",
	Float = "Polarity",
	Merge = "WeightMerge",
	Echo = "EchoPattern",
	Meter = "VaultLock",
	Pulse = "OperatorSync",
	Pairs = "FieldCable",
	Memory = "MemoryRelease",
}
local options = {
	Stack = { targetLayers = 4, initialWidth = 0.49, baseSpeed = 0.46, speedStep = 0.08 },
	Float = { targetGates = 3, gravityAccel = 0.85, scrollSpeed = 0.36, minGapHeight = 0.6 },
	Merge = { targetWeight = 8 },
	Echo = { roundLengths = { 3, 4 }, symbolDuration = 0.65 },
	Memory = { sequenceLength = 5, previewDuration = 2, responseWindow = 5 },
	Pulse = { syncTolerance = 0.68 },
}
local nextId = 0
local function create(g, now)
	g.state = Puzzles.create(names[g.kind], math.random(1, 10000000), options[g.kind])
	g.nextTick = now + 0.65
	g.cursor = 1
end
function Console.start(r, p, station, kind, now)
	nextId += 1
	local ok = Recovery.reserveStation(r.coop, r.ids[p], station, kind, tostring(nextId), now)
	if not ok then
		return nil
	end
	local g = { kind = kind, id = nextId, station = station, started = now, lastSent = 0 }
	create(g, now)
	r.sessions[p] = g
	return g
end
function Console.view(wire, p, g, now)
	g.lastSent = now
	local s = table.clone(g.state)
	s.moveHistory = nil
	s.completionToken = nil
	if s.kind == "OperatorSync" then
		s.cursor = g.cursor
	end
	wire:FireClient(p, "game", { id = g.id, kind = g.kind, state = s, tickAt = g.nextTick, retry = g.retry })
end
function Console.update(g, now, key)
	local s = g.state
	local kind = s.kind
	if now >= g.nextTick then
		Puzzles.step(kind, s, math.min(now - g.nextTick, 0.25))
		g.nextTick = now
	end
	if key and s.status ~= "Failed" then
		local input = key
		if kind == "OperatorSync" then
			if key <= 2 then
				input = { action = "sync", button = key }
			elseif key == 3 then
				input = { action = "sector", sector = g.cursor }
			else
				g.cursor = g.cursor % 4 + 1
				input = nil
			end
		elseif kind == "FieldCable" then
			input = { from = s.ports[s.lockedCount + 1], to = s.ports[key] }
		elseif kind == "WeightMerge" then
			input = if key == 1 then "left" elseif key == 2 then "right" else nil
		elseif kind == "Polarity" then
			input = "flip"
		elseif kind == "SignalStack" or kind == "VaultLock" then
			input = "lock"
		end
		if input then
			Puzzles.applyInput(kind, s, input, now)
		end
		if kind == "OperatorSync" and s.unlockedSectors[g.cursor] then
			for i = 1, 4 do
				if not s.unlockedSectors[i] then
					g.cursor = i
					break
				end
			end
		end
	end
	if s.status == "Failed" then
		create(g, now)
		g.retry = now + 0.64
		return false
	end
	return Puzzles.isSolved(s) and Puzzles.verifyCompletion(kind, s)
end
return Console
