--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AdminConfig = require(Shared:WaitForChild("AdminConfig"))
local Validate = require(Shared:WaitForChild("Validate"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local PlayerStateService = require("./PlayerStateService")
local LobbyService = require("./LobbyService")
local ShiftService = require("./ShiftService")
local EnemyAIService = require("./EnemyAIService")

local AdminService = {}

local DATASTORE_NAME = "AftershiftAdminRoles_v1"
local ROLES_KEY = "roles_v1"
local SCHEMA_VERSION = 1
local MAX_AUDIT_ENTRIES = 40

type StoredRoleEntry = {
	role: AdminConfig.AdminRole,
	username: string,
	grantedBy: number,
	updatedAt: number,
}

type StoredSchema = {
	version: number,
	roles: { [string]: StoredRoleEntry },
}

local remotes: Remotes.RemoteMap? = nil
local roleStore: DataStore? = nil
local storageMode = "StudioMemory"
local persistentRoles: { [number]: StoredRoleEntry } = {}
local auditLog: { AdminConfig.AdminAuditEntry } = {}

local allowAdminAction, clearAdminRate = Validate.newRateLimiter(6, 2)

local function appendAudit(actorName: string, action: string, detail: string, ok: boolean)
	local t = os.date("!*t") :: any
	local timeText = string.format("%02d:%02d:%02d", t.hour or 0, t.min or 0, t.sec or 0)
	table.insert(auditLog, 1, {
		timeText = timeText,
		actor = actorName,
		action = action,
		detail = detail,
		ok = ok,
	})
	while #auditLog > MAX_AUDIT_ENTRIES do
		table.remove(auditLog)
	end
end

local function loadPersistentRoles()
	local okStore, storeOrErr = pcall(function()
		return DataStoreService:GetDataStore(DATASTORE_NAME)
	end)
	if not okStore or not storeOrErr then
		storageMode = "StudioMemory"
		return
	end

	local ds = storeOrErr :: DataStore
	local loadedData: any = nil
	local readOk = false
	for attempt = 1, 3 do
		local ok, data = pcall(function()
			return ds:GetAsync(ROLES_KEY)
		end)
		if ok then
			loadedData = data
			readOk = true
			break
		end
		if attempt < 3 then
			task.wait(0.4 * (2 ^ (attempt - 1)))
		end
	end

	if not readOk then
		storageMode = "StudioMemory"
		return
	end

	roleStore = ds
	storageMode = "DataStore"

	if type(loadedData) == "table" and type(loadedData.roles) == "table" then
		for key, entry in pairs(loadedData.roles) do
			local uid = tonumber(key)
			if
				uid
				and uid > 0
				and not AdminConfig.isPermanentOwner(uid)
				and type(entry) == "table"
				and type(entry.role) == "string"
				and AdminConfig.isValidAssignableRole(entry.role)
			then
				persistentRoles[uid] = {
					role = entry.role :: AdminConfig.AdminRole,
					username = if type(entry.username) == "string" then entry.username else tostring(uid),
					grantedBy = if type(entry.grantedBy) == "number"
						then entry.grantedBy
						else AdminConfig.OWNER_USER_ID,
					updatedAt = if type(entry.updatedAt) == "number" then entry.updatedAt else os.time(),
				}
			end
		end
	end
end

local function persistRoleMutation(userId: number, entry: StoredRoleEntry?): boolean
	if AdminConfig.isPermanentOwner(userId) then
		return false
	end

	if entry then
		persistentRoles[userId] = entry
	else
		persistentRoles[userId] = nil
	end

	local ds = roleStore
	if not ds then
		-- Unpublished Studio session: cleanly kept in StudioMemory
		return true
	end

	local uidKey = tostring(userId)
	for attempt = 1, 3 do
		local ok = pcall(function()
			ds:UpdateAsync(ROLES_KEY, function(oldData: any): StoredSchema
				local schema: StoredSchema = {
					version = SCHEMA_VERSION,
					roles = {},
				}
				if type(oldData) == "table" and type(oldData.roles) == "table" then
					for k, v in pairs(oldData.roles) do
						schema.roles[tostring(k)] = v
					end
				end
				if entry then
					schema.roles[uidKey] = entry
				else
					schema.roles[uidKey] = nil
				end
				return schema
			end)
		end)
		if ok then
			return true
		end
		if attempt < 3 then
			task.wait(0.4 * (2 ^ (attempt - 1)))
		end
	end
	return false
end

function AdminService.getRoleForUserId(userId: number): (AdminConfig.AdminRole, number)
	if AdminConfig.isPermanentOwner(userId) then
		return "Owner", AdminConfig.ROLE_RANKS.Owner
	end
	local stored = persistentRoles[userId]
	if stored then
		return stored.role, AdminConfig.getRank(stored.role)
	end
	return "Player", 0
end

function AdminService.getPlayerRole(player: Player): (AdminConfig.AdminRole, number)
	return AdminService.getRoleForUserId(player.UserId)
end

local function findOnlinePlayerByUserId(userId: number): Player?
	for _, p in ipairs(Players:GetPlayers()) do
		if p.UserId == userId then
			return p
		end
	end
	return nil
end

local function findOnlinePlayerByQuery(query: string): Player?
	local num = tonumber(query)
	if num then
		local byId = findOnlinePlayerByUserId(math.floor(num))
		if byId then
			return byId
		end
	end
	local lower = string.lower(query)
	for _, p in ipairs(Players:GetPlayers()) do
		if string.lower(p.Name) == lower or string.lower(p.DisplayName) == lower then
			return p
		end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		if string.find(string.lower(p.Name), lower, 1, true) == 1 then
			return p
		end
	end
	return nil
end

local function resolveUserIdAndName(query: string): (number?, string?)
	local trimmed = string.gsub(query, "^%s*(.-)%s*$", "%1")
	if #trimmed == 0 or #trimmed > 32 then
		return nil, nil
	end

	-- Check online players first
	local online = findOnlinePlayerByQuery(trimmed)
	if online then
		return online.UserId, online.Name
	end

	-- Numeric UserId
	local asNum = tonumber(trimmed)
	if asNum and asNum >= 1 and math.floor(asNum) == asNum then
		local uid = math.floor(asNum)
		local okName, name = pcall(function()
			return Players:GetNameFromUserIdAsync(uid)
		end)
		return uid, if okName and type(name) == "string" then name else ("User_" .. tostring(uid))
	end

	-- Username lookup via Roblox API
	local okId, uid = pcall(function()
		return Players:GetUserIdFromNameAsync(trimmed)
	end)
	if okId and type(uid) == "number" and uid > 0 then
		return uid, trimmed
	end
	return nil, nil
end

local function buildSnapshotFor(player: Player): AdminConfig.AdminSnapshot
	local role, rank = AdminService.getPlayerRole(player)
	if rank < AdminConfig.ROLE_RANKS.Moderator then
		return {
			authorized = false,
			selfRole = "Player",
			selfRank = 0,
			storageMode = storageMode,
			currentMode = "",
			currentPhase = "",
			proctorFrozen = false,
			npcCount = 0,
			players = {},
			persistentRoles = {},
			auditLog = {},
		}
	end

	local playerRows: { AdminConfig.AdminPlayerRow } = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local pRole, pRank = AdminService.getPlayerRole(p)
		local rec = PlayerStateService.get(p)
		local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
		table.insert(playerRows, {
			userId = p.UserId,
			username = p.Name,
			displayName = p.DisplayName,
			role = pRole,
			rank = pRank,
			inLobby = LobbyService.isPlayerInLobby(p),
			clearance = if rec then rec.clearance else 1,
			suspicion = if rec then math.floor(rec.suspicion) else 0,
			alive = if rec then rec.alive else true,
			health = if hum then math.floor(hum.Health) else 100,
			maxHealth = if hum then math.floor(hum.MaxHealth) else 100,
		})
	end
	table.sort(playerRows, function(a, b)
		if a.rank ~= b.rank then
			return a.rank > b.rank
		end
		return a.username < b.username
	end)

	local roleList: { AdminConfig.AdminRoleRecord } = {
		{
			userId = AdminConfig.OWNER_USER_ID,
			username = AdminConfig.OWNER_USERNAME,
			role = "Owner",
			permanent = true,
			grantedBy = AdminConfig.OWNER_USER_ID,
			updatedAt = nil,
		},
	}
	for uid, entry in pairs(persistentRoles) do
		table.insert(roleList, {
			userId = uid,
			username = entry.username,
			role = entry.role,
			permanent = false,
			grantedBy = entry.grantedBy,
			updatedAt = entry.updatedAt,
		})
	end
	table.sort(roleList, function(a, b)
		if a.permanent ~= b.permanent then
			return a.permanent
		end
		local ra, rb = AdminConfig.getRank(a.role), AdminConfig.getRank(b.role)
		if ra ~= rb then
			return ra > rb
		end
		return a.username < b.username
	end)

	local npcFolder = workspace:FindFirstChild("AftershiftNPCs")
	local npcCount = if npcFolder then #npcFolder:GetChildren() else 0

	return {
		authorized = true,
		selfRole = role,
		selfRank = rank,
		storageMode = storageMode,
		currentMode = ShiftService.getMode(),
		currentPhase = ShiftService.getPhase(),
		proctorFrozen = EnemyAIService.isAdminFrozen(),
		npcCount = npcCount,
		players = playerRows,
		persistentRoles = roleList,
		auditLog = table.clone(auditLog),
	}
end

function AdminService.pushSnapshot(player: Player)
	if not remotes then
		return
	end
	remotes.AdminSnapshot:FireClient(player, buildSnapshotFor(player))
end

local function broadcastToAdmins()
	if not remotes then
		return
	end
	for _, p in ipairs(Players:GetPlayers()) do
		local _, rank = AdminService.getPlayerRole(p)
		if rank >= AdminConfig.ROLE_RANKS.Moderator then
			remotes.AdminSnapshot:FireClient(p, buildSnapshotFor(p))
		end
	end
end

local function notifyActor(actor: Player, msg: string, isUrgent: boolean)
	if remotes then
		remotes.Notification:FireClient(actor, msg, isUrgent)
	end
end

local function executeValidatedCommand(actor: Player, command: string, payload: any): (boolean, string)
	local _, actorRank = AdminService.getPlayerRole(actor)
	if not AdminConfig.canExecute(actorRank, command) then
		appendAudit(actor.Name, command, "DENIED (insufficient rank)", false)
		return false, "Unauthorized"
	end

	if command == "RequestState" then
		AdminService.pushSnapshot(actor)
		return true, "Synced"
	end

	local args: { [string]: any } = if type(payload) == "table" then payload else {}

	local function resolveTargetPlayer(allowSelf: boolean): (Player?, string?)
		local targetUid = Validate.integer(args.targetUserId, 1, 999999999999)
		local target: Player? = if targetUid then findOnlinePlayerByUserId(targetUid) else actor
		if not target then
			return nil, "Target player not online"
		end
		local _, targetRank = AdminService.getPlayerRole(target)
		local isSelf = target == actor
		if not AdminConfig.canTarget(actorRank, targetRank, allowSelf, isSelf) then
			return nil, "Cannot target equal or higher rank"
		end
		return target, nil
	end

	if command == "Heal" then
		local target, err = resolveTargetPlayer(true)
		if not target then
			return false, err or "Invalid target"
		end
		local rec = PlayerStateService.get(target)
		if rec then
			rec.alive = true
			rec.stamina = 100
			rec.exhausted = false
		end
		local hum = target.Character and target.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.Health = hum.MaxHealth
		end
		appendAudit(actor.Name, "Heal", target.Name, true)
		return true, "Healed " .. target.Name
	elseif command == "ResetSuspicion" then
		local target, err = resolveTargetPlayer(true)
		if not target then
			return false, err or "Invalid target"
		end
		local rec = PlayerStateService.get(target)
		if rec then
			rec.suspicion = 0
		end
		ShiftService.broadcastSnapshots()
		appendAudit(actor.Name, "ResetSuspicion", target.Name, true)
		return true, "Cleared suspicion for " .. target.Name
	elseif command == "Bring" then
		local target, err = resolveTargetPlayer(false)
		if not target then
			return false, err or "Invalid target"
		end
		local actorRoot = actor.Character and actor.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if actorRoot and target.Character then
			target.Character:PivotTo(actorRoot.CFrame * CFrame.new(0, 0, -4))
		end
		appendAudit(actor.Name, "Bring", target.Name, true)
		return true, "Brought " .. target.Name
	elseif command == "Goto" then
		local target, err = resolveTargetPlayer(false)
		if not target then
			return false, err or "Invalid target"
		end
		local targetRoot = target.Character and target.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if targetRoot and actor.Character then
			actor.Character:PivotTo(targetRoot.CFrame * CFrame.new(0, 0, -4))
		end
		appendAudit(actor.Name, "Goto", target.Name, true)
		return true, "Teleported to " .. target.Name
	elseif command == "SendToLobby" then
		local target, err = resolveTargetPlayer(true)
		if not target then
			return false, err or "Invalid target"
		end
		LobbyService.sendPlayerToLobby(target)
		appendAudit(actor.Name, "SendToLobby", target.Name, true)
		return true, "Sent " .. target.Name .. " to lobby"
	elseif command == "Kick" then
		local target, err = resolveTargetPlayer(false)
		if not target then
			return false, err or "Invalid target"
		end
		if AdminConfig.isPermanentOwner(target.UserId) then
			return false, "Owner cannot be kicked"
		end
		local reason = Validate.string(args.reason, 120) or "Removed by Meridian Oversight."
		appendAudit(actor.Name, "Kick", target.Name .. " (" .. reason .. ")", true)
		target:Kick(reason)
		return true, "Kicked " .. target.Name
	elseif command == "SetClearance" then
		local target, err = resolveTargetPlayer(true)
		if not target then
			return false, err or "Invalid target"
		end
		local level = Validate.integer(args.level, 1, 3)
		if not level then
			return false, "Clearance must be 1-3"
		end
		PlayerStateService.setClearanceExact(target, level)
		appendAudit(actor.Name, "SetClearance", string.format("%s -> L%d", target.Name, level), true)
		return true, string.format("Set %s clearance to L%d", target.Name, level)
	elseif command == "SetWalkSpeed" then
		local target, err = resolveTargetPlayer(true)
		if not target then
			return false, err or "Invalid target"
		end
		local speed = Validate.number(args.speed, 6, 48)
		if not speed then
			return false, "Speed must be 6-48"
		end
		local hum = target.Character and target.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.WalkSpeed = speed
		end
		appendAudit(actor.Name, "SetWalkSpeed", string.format("%s -> %d", target.Name, math.floor(speed)), true)
		return true, string.format("Set %s speed to %d", target.Name, math.floor(speed))
	elseif command == "StartStory" then
		local launching = Players:GetPlayers()
		for _, p in ipairs(launching) do
			if remotes then
				remotes.ModeChanged:FireClient(p, "Story")
			end
		end
		ShiftService.beginStoryChapter(launching, "ch1_orientation")
		appendAudit(actor.Name, "StartStory", tostring(#launching) .. " player(s)", true)
		return true, "Started Chapter 1 Story"
	elseif command == "ForcePhase" then
		local phase = Validate.string(args.phase, 24)
		if not phase or not AdminConfig.isValidPhase(phase) then
			return false, "Invalid shift phase"
		end
		ShiftService.adminForcePhase(phase)
		appendAudit(actor.Name, "ForcePhase", phase, true)
		return true, "Forced phase: " .. phase
	elseif command == "ResetShift" then
		ShiftService.resetShift()
		appendAudit(actor.Name, "ResetShift", "Annex 06", true)
		return true, "Shift reset"
	elseif command == "ToggleProctorFreeze" then
		local nextFrozen = not EnemyAIService.isAdminFrozen()
		EnemyAIService.setAdminFrozen(nextFrozen)
		appendAudit(actor.Name, "ProctorFreeze", if nextFrozen then "FROZEN" else "ACTIVE", true)
		return true, if nextFrozen then "Proctor AI frozen" else "Proctor AI active"
	elseif command == "TriggerHorror" then
		local kind = Validate.string(args.kind, 24)
		if kind ~= "Flicker" and kind ~= "PowerOutage" and kind ~= "Footsteps" then
			return false, "Invalid horror cue"
		end
		if remotes then
			for _, p in ipairs(Players:GetPlayers()) do
				remotes.HorrorCue:FireClient(p, {
					kind = kind,
					intensity = 0.85,
					message = if kind == "PowerOutage" then "AUXILIARY POWER INTERRUPTION" else nil,
				})
			end
		end
		appendAudit(actor.Name, "TriggerHorror", kind, true)
		return true, "Triggered horror: " .. kind
	elseif command == "GrantRole" then
		local targetQuery = Validate.string(args.target, 32)
		local roleName = Validate.string(args.role, 20)
		if not targetQuery or not roleName then
			return false, "Provide username/UserId and role"
		end
		if not AdminConfig.canAssignRole(actorRank, roleName) then
			appendAudit(actor.Name, "GrantRole", "DENIED " .. roleName, false)
			return false, "Insufficient rank to grant " .. roleName
		end
		local targetUid, resolvedName = resolveUserIdAndName(targetQuery)
		if not targetUid or not resolvedName then
			return false, "User not found: " .. targetQuery
		end
		if AdminConfig.isPermanentOwner(targetUid) then
			return false, "Owner role is permanent"
		end
		local _, existingRank = AdminService.getRoleForUserId(targetUid)
		if existingRank >= actorRank then
			return false, "Cannot modify equal or higher rank"
		end
		local saved = persistRoleMutation(targetUid, {
			role = roleName :: AdminConfig.AdminRole,
			username = resolvedName,
			grantedBy = actor.UserId,
			updatedAt = os.time(),
		})
		if not saved then
			return false, "Failed to save role to DataStore"
		end
		appendAudit(actor.Name, "GrantRole", string.format("%s (%d) -> %s", resolvedName, targetUid, roleName), true)
		local onlineTarget = findOnlinePlayerByUserId(targetUid)
		if onlineTarget then
			onlineTarget:SetAttribute("AdminRole", roleName)
			AdminService.pushSnapshot(onlineTarget)
			notifyActor(onlineTarget, "Granted role: " .. roleName, false)
		end
		return true, string.format("Granted %s to %s (%d)", roleName, resolvedName, targetUid)
	elseif command == "RevokeRole" then
		local targetUid = Validate.integer(args.targetUserId, 1, 999999999999)
		local resolvedName = ""
		if not targetUid then
			local targetQuery = Validate.string(args.target, 32)
			if targetQuery then
				local uid, name = resolveUserIdAndName(targetQuery)
				targetUid = uid
				resolvedName = name or targetQuery
			end
		else
			local entry = persistentRoles[targetUid]
			resolvedName = if entry then entry.username else tostring(targetUid)
		end
		if not targetUid then
			return false, "Invalid user to revoke"
		end
		if AdminConfig.isPermanentOwner(targetUid) then
			appendAudit(actor.Name, "RevokeRole", "DENIED (permanent Owner)", false)
			return false, "Permanent Owner cannot be revoked"
		end
		local existingRole, existingRank = AdminService.getRoleForUserId(targetUid)
		if existingRank == 0 then
			return false, "User has no admin role"
		end
		if not AdminConfig.canTarget(actorRank, existingRank, false, targetUid == actor.UserId) then
			return false, "Cannot revoke equal or higher rank"
		end
		local saved = persistRoleMutation(targetUid, nil)
		if not saved then
			return false, "Failed to update DataStore"
		end
		appendAudit(
			actor.Name,
			"RevokeRole",
			string.format("%s (%d) [was %s]", resolvedName, targetUid, existingRole),
			true
		)
		local onlineTarget = findOnlinePlayerByUserId(targetUid)
		if onlineTarget then
			onlineTarget:SetAttribute("AdminRole", "Player")
			AdminService.pushSnapshot(onlineTarget)
			notifyActor(onlineTarget, "Admin permissions revoked", true)
		end
		return true, string.format("Revoked %s from %s", existingRole, resolvedName)
	elseif command == "RunSlash" then
		local rawLine = Validate.string(args.line, 120)
		if not rawLine then
			return false, "Empty command"
		end
		local clean = string.gsub(rawLine, "^/", "")
		local tokens: { string } = {}
		for tok in string.gmatch(clean, "%S+") do
			table.insert(tokens, tok)
		end
		local verb = string.lower(tokens[1] or "")
		if verb == "heal" then
			local tgt = if tokens[2] then findOnlinePlayerByQuery(tokens[2]) else actor
			return executeValidatedCommand(actor, "Heal", { targetUserId = tgt and tgt.UserId })
		elseif verb == "lobby" then
			local tgt = if tokens[2] then findOnlinePlayerByQuery(tokens[2]) else actor
			return executeValidatedCommand(actor, "SendToLobby", { targetUserId = tgt and tgt.UserId })
		elseif verb == "story" then
			return executeValidatedCommand(actor, "StartStory", {})
		elseif verb == "reset" then
			return executeValidatedCommand(actor, "ResetShift", {})
		elseif verb == "phase" and tokens[2] then
			return executeValidatedCommand(actor, "ForcePhase", { phase = tokens[2] })
		elseif verb == "clearance" and tokens[2] then
			local lvl = tonumber(tokens[2])
			return executeValidatedCommand(actor, "SetClearance", { targetUserId = actor.UserId, level = lvl })
		elseif verb == "speed" and tokens[2] then
			local spd = tonumber(tokens[2])
			return executeValidatedCommand(actor, "SetWalkSpeed", { targetUserId = actor.UserId, speed = spd })
		elseif verb == "proctor" then
			return executeValidatedCommand(actor, "ToggleProctorFreeze", {})
		elseif verb == "horror" and tokens[2] then
			return executeValidatedCommand(actor, "TriggerHorror", { kind = tokens[2] })
		elseif verb == "grant" and tokens[2] and tokens[3] then
			return executeValidatedCommand(actor, "GrantRole", { target = tokens[2], role = tokens[3] })
		elseif verb == "revoke" and tokens[2] then
			return executeValidatedCommand(actor, "RevokeRole", { target = tokens[2] })
		end
		return false, "Unknown command: /" .. verb
	end

	return false, "Unsupported command"
end

function AdminService.start(remoteMap: Remotes.RemoteMap)
	remotes = remoteMap
	loadPersistentRoles()

	local function onPlayerAdded(player: Player)
		local role, rank = AdminService.getPlayerRole(player)
		player:SetAttribute("AdminRole", role)
		if rank >= AdminConfig.ROLE_RANKS.Moderator then
			task.defer(function()
				if player.Parent == Players then
					AdminService.pushSnapshot(player)
				end
			end)
		end
		broadcastToAdmins()
	end

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player: Player)
		clearAdminRate(player)
		task.defer(broadcastToAdmins)
	end)
	for _, p in ipairs(Players:GetPlayers()) do
		task.spawn(onPlayerAdded, p)
	end

	ShiftService.onPhaseChanged(function()
		broadcastToAdmins()
	end)

	remoteMap.AdminAction.OnServerEvent:Connect(function(player: Player, commandRaw: unknown, payload: unknown)
		if not allowAdminAction(player) then
			return
		end
		local command = Validate.string(commandRaw, 32)
		if not command then
			return
		end
		local _, rank = AdminService.getPlayerRole(player)
		if rank < AdminConfig.ROLE_RANKS.Moderator then
			-- Silently reject unauthorized callers on the server
			appendAudit(player.Name, command, "BLOCKED (not admin)", false)
			return
		end

		local ok, msg = executeValidatedCommand(player, command, payload)
		if command ~= "RequestState" then
			notifyActor(player, msg, not ok)
			broadcastToAdmins()
		end
	end)
end

-- Exposed for Studio/server unit tests (read-only + direct server verification)
AdminService._executeForTest = executeValidatedCommand

return AdminService
