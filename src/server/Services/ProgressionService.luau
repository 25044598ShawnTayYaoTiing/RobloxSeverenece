--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

export type PlayerProgress = {
	version: number,
	chaptersCompleted: { [string]: boolean },
	shiftsCompleted: number,
	shiftsFailed: number,
	evidenceUnlocked: { [string]: boolean },
	preferUniform: boolean,
	subtitlesEnabled: boolean,
}

local CURRENT_VERSION = 1
local STORE_NAME = "AftershiftProgress_v1"
local MAX_RETRIES = 3

local ProgressionService = {}

local cache: { [number]: PlayerProgress } = {}
local dirty: { [number]: boolean } = {}
local dataStore: DataStore? = nil
local useMemoryFallback = false

local function defaultProgress(): PlayerProgress
	return {
		version = CURRENT_VERSION,
		chaptersCompleted = {},
		shiftsCompleted = 0,
		shiftsFailed = 0,
		evidenceUnlocked = {},
		preferUniform = false,
		subtitlesEnabled = true,
	}
end

local function reconcile(raw: any): PlayerProgress
	local base = defaultProgress()
	if typeof(raw) ~= "table" then
		return base
	end
	base.version = CURRENT_VERSION
	if typeof(raw.chaptersCompleted) == "table" then
		for k, v in pairs(raw.chaptersCompleted) do
			if typeof(k) == "string" and v == true then
				base.chaptersCompleted[k] = true
			end
		end
	end
	if typeof(raw.shiftsCompleted) == "number" and raw.shiftsCompleted >= 0 then
		base.shiftsCompleted = math.floor(raw.shiftsCompleted)
	end
	if typeof(raw.shiftsFailed) == "number" and raw.shiftsFailed >= 0 then
		base.shiftsFailed = math.floor(raw.shiftsFailed)
	end
	if typeof(raw.evidenceUnlocked) == "table" then
		for k, v in pairs(raw.evidenceUnlocked) do
			if typeof(k) == "string" and v == true then
				base.evidenceUnlocked[k] = true
			end
		end
	end
	if typeof(raw.preferUniform) == "boolean" then
		base.preferUniform = raw.preferUniform
	end
	if typeof(raw.subtitlesEnabled) == "boolean" then
		base.subtitlesEnabled = raw.subtitlesEnabled
	end
	return base
end

local function retryWithBackoff(fn: () -> (boolean, any)): (boolean, any)
	local lastErr: any = nil
	for attempt = 1, MAX_RETRIES do
		local ok, result = fn()
		if ok then
			return true, result
		end
		lastErr = result
		if attempt < MAX_RETRIES then
			local delaySeconds = (0.5 * (2 ^ (attempt - 1))) + (math.random() * 0.25)
			task.wait(delaySeconds)
		end
	end
	return false, lastErr
end

local function getStore(): DataStore?
	if useMemoryFallback then
		return nil
	end
	if dataStore then
		return dataStore
	end
	local ok, storeOrErr = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok and storeOrErr then
		dataStore = storeOrErr
		return storeOrErr
	end
	useMemoryFallback = true
	return nil
end

function ProgressionService.get(player: Player): PlayerProgress
	local existing = cache[player.UserId]
	if existing then
		return existing
	end
	local created = defaultProgress()
	cache[player.UserId] = created
	return created
end

function ProgressionService.loadPlayer(player: Player): PlayerProgress
	local userId = player.UserId
	if userId <= 0 then
		local localData = defaultProgress()
		cache[userId] = localData
		return localData
	end

	local store = getStore()
	if not store then
		local fallback = cache[userId] or defaultProgress()
		cache[userId] = fallback
		return fallback
	end

	local key = "User_" .. tostring(userId)
	local ok, loaded = retryWithBackoff(function()
		return pcall(function()
			return store:GetAsync(key)
		end)
	end)

	if not ok then
		if RunService:IsStudio() then
			useMemoryFallback = true
		end
		local fallback = cache[userId] or defaultProgress()
		cache[userId] = fallback
		return fallback
	end

	local reconciled = reconcile(loaded)
	cache[userId] = reconciled
	dirty[userId] = false
	return reconciled
end

function ProgressionService.savePlayer(player: Player): boolean
	local userId = player.UserId
	local data = cache[userId]
	if not data or userId <= 0 or not dirty[userId] then
		return true
	end

	local store = getStore()
	if not store then
		dirty[userId] = false
		return true
	end

	local key = "User_" .. tostring(userId)
	local snapshot = reconcile(data)
	local ok, _err = retryWithBackoff(function()
		return pcall(function()
			store:UpdateAsync(key, function(oldValue: any)
				local merged = reconcile(oldValue)
				merged.shiftsCompleted = math.max(merged.shiftsCompleted, snapshot.shiftsCompleted)
				merged.shiftsFailed = math.max(merged.shiftsFailed, snapshot.shiftsFailed)
				for k, v in pairs(snapshot.chaptersCompleted) do
					if v then
						merged.chaptersCompleted[k] = true
					end
				end
				for k, v in pairs(snapshot.evidenceUnlocked) do
					if v then
						merged.evidenceUnlocked[k] = true
					end
				end
				merged.preferUniform = snapshot.preferUniform
				merged.subtitlesEnabled = snapshot.subtitlesEnabled
				return merged, { userId }
			end)
		end)
	end)

	if ok then
		dirty[userId] = false
		return true
	end
	return false
end

function ProgressionService.recordChapterVictory(player: Player, chapterId: string)
	local data = ProgressionService.get(player)
	data.chaptersCompleted[chapterId] = true
	data.shiftsCompleted += 1
	dirty[player.UserId] = true
	task.spawn(ProgressionService.savePlayer, player)
end

function ProgressionService.recordShiftFailure(player: Player)
	local data = ProgressionService.get(player)
	data.shiftsFailed += 1
	dirty[player.UserId] = true
	task.spawn(ProgressionService.savePlayer, player)
end

function ProgressionService.recordEvidenceUnlocked(player: Player, evidenceId: string)
	local data = ProgressionService.get(player)
	if not data.evidenceUnlocked[evidenceId] then
		data.evidenceUnlocked[evidenceId] = true
		dirty[player.UserId] = true
	end
end

function ProgressionService.setPreferUniform(player: Player, preferUniform: boolean)
	local data = ProgressionService.get(player)
	data.preferUniform = preferUniform
	dirty[player.UserId] = true
end

function ProgressionService.setSubtitlesEnabled(player: Player, enabled: boolean)
	local data = ProgressionService.get(player)
	data.subtitlesEnabled = enabled
	dirty[player.UserId] = true
end

function ProgressionService.isUsingMemoryFallback(): boolean
	return useMemoryFallback
end

function ProgressionService.start()
	Players.PlayerAdded:Connect(function(player: Player)
		task.spawn(ProgressionService.loadPlayer, player)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		ProgressionService.savePlayer(player)
		cache[player.UserId] = nil
		dirty[player.UserId] = nil
	end)

	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(ProgressionService.loadPlayer, player)
	end

	game:BindToClose(function()
		for _, player in ipairs(Players:GetPlayers()) do
			ProgressionService.savePlayer(player)
		end
	end)
end

return ProgressionService
