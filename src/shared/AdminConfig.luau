--!strict

export type AdminRole = string -- "Player" | "Moderator" | "Admin" | "HeadAdmin" | "Owner"

export type AdminRoleRecord = {
	userId: number,
	username: string,
	role: AdminRole,
	permanent: boolean,
	grantedBy: number?,
	updatedAt: number?,
}

export type AdminPlayerRow = {
	userId: number,
	username: string,
	displayName: string,
	role: AdminRole,
	rank: number,
	inLobby: boolean,
	clearance: number,
	suspicion: number,
	alive: boolean,
	health: number,
	maxHealth: number,
}

export type AdminAuditEntry = {
	timeText: string,
	actor: string,
	action: string,
	detail: string,
	ok: boolean,
}

export type AdminSnapshot = {
	authorized: boolean,
	selfRole: AdminRole,
	selfRank: number,
	storageMode: string, -- "DataStore" | "StudioMemory"
	currentMode: string,
	currentPhase: string,
	proctorFrozen: boolean,
	npcCount: number,
	players: { AdminPlayerRow },
	persistentRoles: { AdminRoleRecord },
	auditLog: { AdminAuditEntry },
}

local AdminConfig = {}

-- Verified Roblox UserId for TheOwnerOfStudio (never relies on display name)
AdminConfig.OWNER_USER_ID = 440329949
AdminConfig.OWNER_USERNAME = "TheOwnerOfStudio"

AdminConfig.ROLE_RANKS = {
	Player = 0,
	Moderator = 25,
	Admin = 50,
	HeadAdmin = 75,
	Owner = 100,
} :: { [string]: number }

AdminConfig.ASSIGNABLE_ROLES = {
	"Moderator",
	"Admin",
	"HeadAdmin",
}

AdminConfig.VALID_PHASES = {
	"ClockIn",
	"Routine",
	"Anomalies",
	"Investigation",
	"Lockdown",
	"Escape",
	"Victory",
	"Failed",
}

AdminConfig.COMMAND_MIN_RANK = {
	RequestState = 25,
	Heal = 25,
	Bring = 25,
	Goto = 25,
	ResetSuspicion = 25,
	SendToLobby = 25,
	Kick = 25,
	SetClearance = 50,
	StartStory = 50,
	ForcePhase = 50,
	ResetShift = 50,
	TriggerHorror = 50,
	ToggleProctorFreeze = 50,
	SetWalkSpeed = 50,
	GrantRole = 75,
	RevokeRole = 75,
	RunSlash = 25,
} :: { [string]: number }

function AdminConfig.isPermanentOwner(userId: number): boolean
	return userId == AdminConfig.OWNER_USER_ID
end

function AdminConfig.getRank(roleName: string?): number
	if not roleName then
		return 0
	end
	return AdminConfig.ROLE_RANKS[roleName] or 0
end

function AdminConfig.isValidAssignableRole(roleName: string): boolean
	for _, r in ipairs(AdminConfig.ASSIGNABLE_ROLES) do
		if r == roleName then
			return true
		end
	end
	return false
end

function AdminConfig.isValidPhase(phaseName: string): boolean
	for _, p in ipairs(AdminConfig.VALID_PHASES) do
		if p == phaseName then
			return true
		end
	end
	return false
end

function AdminConfig.canExecute(actorRank: number, commandName: string): boolean
	local required = AdminConfig.COMMAND_MIN_RANK[commandName]
	if not required then
		return false
	end
	return actorRank >= required
end

function AdminConfig.canTarget(actorRank: number, targetRank: number, allowSelf: boolean, isSelf: boolean): boolean
	if isSelf then
		return allowSelf
	end
	return actorRank > targetRank
end

function AdminConfig.canAssignRole(actorRank: number, targetRoleName: string): boolean
	if not AdminConfig.isValidAssignableRole(targetRoleName) then
		return false
	end
	local targetRank = AdminConfig.getRank(targetRoleName)
	-- Only Owner (100) can assign HeadAdmin (75) or Admin (50); HeadAdmin (75) can assign Moderator (25)
	if targetRank >= 50 then
		return actorRank >= 100
	end
	return actorRank >= 75 and actorRank > targetRank
end

return AdminConfig
