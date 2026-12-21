--!strict
-- DeadAirPuzzles: Unified factory, stepper, input router, and completion verifier for DEAD AIR puzzles.
-- Pure Luau, zero Roblox Instance dependencies (runs in Lune & Roblox Studio).

local SignalStack = require("@self/SignalStack")
local Polarity = require("@self/Polarity")
local WeightMerge = require("@self/WeightMerge")
local EchoPattern = require("@self/EchoPattern")
local VaultLock = require("@self/VaultLock")
local FieldCable = require("@self/FieldCable")
local OperatorSync = require("@self/OperatorSync")
local MemoryRelease = require("@self/MemoryRelease")

export type PuzzleStatus = "Active" | "Solved" | "Failed"

export type StepResult = {
	status: PuzzleStatus,
	changed: boolean,
	events: { string },
	reason: string?,
}

export type PuzzleKind =
	"SignalStack"
	| "Polarity"
	| "WeightMerge"
	| "EchoPattern"
	| "VaultLock"
	| "FieldCable"
	| "OperatorSync"
	| "MemoryRelease"

export type Rng = {
	state: number,
	next: (self: Rng) -> number,
	nextInt: (self: Rng, minVal: number, maxVal: number) -> number,
	shuffle: <T>(self: Rng, list: { T }) -> { T },
}

export type PuzzleModule = {
	create: (seed: number, opts: { [string]: any }?) -> any,
	reset: (state: any) -> any,
	step: (state: any, dt: number) -> StepResult,
	applyInput: (state: any, input: any, nowSec: number?) -> StepResult,
	isSolved: (state: any) -> boolean,
	verifyCompletion: (state: any, claimedToken: string?) -> boolean,
}

local MODULES: { [string]: PuzzleModule } = {
	SignalStack = SignalStack :: any,
	Polarity = Polarity :: any,
	WeightMerge = WeightMerge :: any,
	EchoPattern = EchoPattern :: any,
	VaultLock = VaultLock :: any,
	FieldCable = FieldCable :: any,
	OperatorSync = OperatorSync :: any,
	MemoryRelease = MemoryRelease :: any,
}

local DeadAirPuzzles = {
	SignalStack = SignalStack,
	Polarity = Polarity,
	WeightMerge = WeightMerge,
	EchoPattern = EchoPattern,
	VaultLock = VaultLock,
	FieldCable = FieldCable,
	OperatorSync = OperatorSync,
	MemoryRelease = MemoryRelease,
}

local function normalizeSeed(seed: number): number
	if type(seed) ~= "number" or seed ~= seed or math.abs(seed) == math.huge then
		return 0x6D2B79F5
	end
	local s = bit32.band(math.floor(math.abs(seed)), 0xFFFFFFFF)
	return if s == 0 then 0x6D2B79F5 else s
end

-- Deterministic seeded xorshift32 RNG (reproducible across server & Lune tests).
function DeadAirPuzzles.newRng(seed: number): Rng
	local rng: Rng = {
		state = normalizeSeed(seed),
		next = function(self: Rng): number
			local x = normalizeSeed(self.state)
			x = bit32.bxor(x, bit32.lshift(x, 13))
			x = bit32.bxor(x, bit32.rshift(x, 17))
			x = bit32.bxor(x, bit32.lshift(x, 5))
			x = bit32.band(x, 0xFFFFFFFF)
			self.state = x
			return x / 4294967296
		end,
		nextInt = function(self: Rng, minVal: number, maxVal: number): number
			local lo = math.floor(minVal)
			local hi = math.floor(maxVal)
			if hi <= lo then
				return lo
			end
			local span = hi - lo + 1
			return lo + math.floor(self:next() * span) % span
		end,
		shuffle = function<T>(self: Rng, list: { T }): { T }
			for i = #list, 2, -1 do
				local j = self:nextInt(1, i)
				list[i], list[j] = list[j], list[i]
			end
			return list
		end,
	}
	return rng
end

function DeadAirPuzzles.create(kind: PuzzleKind, seed: number, opts: { [string]: any }?): any
	local mod = MODULES[kind]
	assert(mod ~= nil, "Unknown puzzle kind: " .. tostring(kind))
	return mod.create(seed, opts)
end

function DeadAirPuzzles.reset(kind: PuzzleKind, state: any): any
	local mod = MODULES[kind]
	assert(mod ~= nil, "Unknown puzzle kind: " .. tostring(kind))
	return mod.reset(state)
end

function DeadAirPuzzles.step(kind: PuzzleKind, state: any, dt: number): StepResult
	local mod = MODULES[kind]
	if mod == nil then
		return { status = "Failed", changed = false, events = {}, reason = "unknown_kind" }
	end
	if type(state) ~= "table" or state.kind ~= kind then
		return { status = "Failed", changed = false, events = {}, reason = "state_kind_mismatch" }
	end
	return mod.step(state, dt)
end

function DeadAirPuzzles.applyInput(kind: PuzzleKind, state: any, input: any, nowSec: number?): StepResult
	local mod = MODULES[kind]
	if mod == nil then
		return { status = "Failed", changed = false, events = {}, reason = "unknown_kind" }
	end
	if type(state) ~= "table" or state.kind ~= kind then
		return { status = "Failed", changed = false, events = {}, reason = "state_kind_mismatch" }
	end
	return mod.applyInput(state, input, nowSec)
end

function DeadAirPuzzles.isSolved(state: any): boolean
	return type(state) == "table" and state.status == "Solved"
end

function DeadAirPuzzles.verifyCompletion(kind: PuzzleKind, state: any, claimedToken: string?): boolean
	local mod = MODULES[kind]
	if mod == nil or type(state) ~= "table" or state.kind ~= kind then
		return false
	end
	return mod.verifyCompletion(state, claimedToken)
end

return DeadAirPuzzles
