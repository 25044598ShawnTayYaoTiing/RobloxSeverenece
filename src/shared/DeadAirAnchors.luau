--!strict
--[[
	DeadAirAnchors — Canonical named map anchors & acoustic zones for DEAD AIR.
	Coexists seamlessly with the current 9b9b886 place geometry and Astra's
	upcoming NightLayout manifest / tagged workspace anchors.

	Resolution priority for anchors:
	  1. CollectionService tag "AftershiftAnchor" with matching AnchorId attribute
	  2. workspace.NightLayout child matching AnchorId
	  3. Built-in current-map fallback coordinates (9b9b886)

	Resolution priority for acoustic zones:
	  1. Explicit AcousticZone attribute on instance or its ancestors
	  2. Position-based current-map envelope fallback
]]

export type AcousticZoneId =
	"Atrium"
	| "Elevator"
	| "MainOffice"
	| "ArchiveRoom"
	| "ExecutiveOffice"
	| "Stairwell"
	| "B2Hall"
	| "EscapeTunnel"

export type AnchorSpec = {
	id: string,
	zone: AcousticZoneId,
	pos: { number },
	lookAt: { number }?,
	notes: string?,
}

local DeadAirAnchors = {}

DeadAirAnchors.TAG_NAME = "AftershiftAnchor"
DeadAirAnchors.ANCHOR_ATTR = "AnchorId"
DeadAirAnchors.ZONE_ATTR = "AcousticZone"

DeadAirAnchors.ACOUSTIC_ZONES = {
	"Atrium",
	"Elevator",
	"MainOffice",
	"ArchiveRoom",
	"ExecutiveOffice",
	"Stairwell",
	"B2Hall",
	"EscapeTunnel",
} :: { AcousticZoneId }

local VALID_ZONES: { [string]: boolean } = {}
for _, z in ipairs(DeadAirAnchors.ACOUSTIC_ZONES) do
	VALID_ZONES[z] = true
end

-- Exact current-map fallback coordinates verified against 9b9b886 (NightFloor.luau / NpcService.luau).
DeadAirAnchors.ANCHORS = {
	-- Recruitment Atrium (FL 01)
	["Lobby.Clara"] = {
		id = "Lobby.Clara",
		zone = "Atrium",
		pos = { 0, 4.1, 177.2 },
		lookAt = { 0, 4.1, 198 },
		notes = "Behind reception desk facing incoming arrivals (+Z).",
	},
	["Lobby.Rook"] = {
		id = "Lobby.Rook",
		zone = "Atrium",
		pos = { -14.5, 4.1, 185.0 },
		lookAt = { -2, 4.1, 198 },
		notes = "West atrium security post.",
	},
	["Lobby.Toby"] = {
		id = "Lobby.Toby",
		zone = "Atrium",
		pos = { 22.0, 4.1, 176.0 },
		lookAt = { 0, 4.1, 176.0 },
		notes = "East curtain wall applicant position.",
	},
	["Lobby.Mina"] = {
		id = "Lobby.Mina",
		zone = "Atrium",
		pos = { 25.5, 4.1, 188.0 },
		lookAt = { 0, 4.1, 188.0 },
		notes = "East curtain wall applicant position.",
	},

	-- Level 06 Main Office (01 INDEX / 02 AUDIT / 03 ASSAY / 04 WATCH / Spine)
	["Index.BenDesk"] = {
		id = "Index.BenDesk",
		zone = "MainOffice",
		pos = { -21.0, 4.1, -16.0 },
		lookAt = { -7.5, 4.1, -16.0 },
		notes = "Ben Vale primary desk in 01 INDEX.",
	},
	["Index.ElenaDesk"] = {
		id = "Index.ElenaDesk",
		zone = "MainOffice",
		pos = { -20.0, 4.1, -18.0 },
		lookAt = { -10.0, 4.1, -18.0 },
		notes = "Elena Park primary desk in 01 INDEX.",
	},
	["Index.DariaPost"] = {
		id = "Index.DariaPost",
		zone = "MainOffice",
		pos = { 2.0, 4.1, 16.0 },
		lookAt = { 2.0, 4.1, 4.0 },
		notes = "Daria Sato continuity post in central spine.",
	},
	["Index.Galley"] = {
		id = "Index.Galley",
		zone = "MainOffice",
		pos = { -24.5, 4.1, -3.4 },
		lookAt = { -24.5, 4.1, -1.55 },
		notes = "South wall of 01 INDEX (relocated galley in 9b9b886).",
	},
	["Index.Printer"] = {
		id = "Index.Printer",
		zone = "MainOffice",
		pos = { -9.45, 4.1, 11.0 },
		lookAt = { -9.45, 4.1, 14.0 },
		notes = "Print relay station in 02 AUDIT.",
	},
	["Index.Shredder"] = {
		id = "Index.Shredder",
		zone = "MainOffice",
		pos = { -9.45, 4.1, 29.0 },
		lookAt = { -9.45, 4.1, 26.0 },
		notes = "Pulp shredder bin station in 02 AUDIT.",
	},
	["Briefing.Entrance"] = {
		id = "Briefing.Entrance",
		zone = "MainOffice",
		pos = { -7.5, 4.1, -16.0 },
		lookAt = { -21.0, 4.1, -16.0 },
		notes = "Threshold where Mr. Crane addresses 01 INDEX during Transfer.",
	},
	["Archives.Drawers"] = {
		id = "Archives.Drawers",
		zone = "ArchiveRoom",
		pos = { -29.0, 4.1, 31.5 },
		lookAt = { -31.0, 4.1, 33.55 },
		notes = "Archive drawer cabinet in 02 AUDIT.",
	},
	["Archives.Shelf"] = {
		id = "Archives.Shelf",
		zone = "ArchiveRoom",
		pos = { -26.0, 4.1, 34.0 },
		lookAt = { -26.0, 4.1, 37.0 },
		notes = "Rolling archive shelf concealing the inspection conduit.",
	},
	["Assay.Bench"] = {
		id = "Assay.Bench",
		zone = "MainOffice",
		pos = { 22.0, 4.1, -14.0 },
		lookAt = { 29.0, 4.1, -24.0 },
		notes = "Dr. Nadia Kestrel bench in 03 ASSAY.",
	},
	["Watch.Console"] = {
		id = "Watch.Console",
		zone = "MainOffice",
		pos = { 20.0, 4.1, 32.0 },
		lookAt = { 20.0, 4.1, 36.0 },
		notes = "04 WATCH B2 routing console.",
	},
	["Executive.Desk"] = {
		id = "Executive.Desk",
		zone = "ExecutiveOffice",
		pos = { 72.0, 4.1, -23.0 },
		lookAt = { 72.0, 4.1, -18.0 },
		notes = "Night Records / Executive desk beyond the conduit.",
	},
	["Executive.Threshold"] = {
		id = "Executive.Threshold",
		zone = "ExecutiveOffice",
		pos = { 72.0, 4.1, -16.0 },
		lookAt = { 72.0, 4.1, -23.0 },
		notes = "Threshold into Night Records.",
	},
	["Spine.North"] = {
		id = "Spine.North",
		zone = "MainOffice",
		pos = { 0, 4.1, -32.0 },
		lookAt = { 0, 4.1, -44.0 },
		notes = "North spine patrol node near LIFT / 06.",
	},
	["Spine.Center"] = {
		id = "Spine.Center",
		zone = "MainOffice",
		pos = { 0, 4.1, 0.0 },
		lookAt = { 0, 4.1, -20.0 },
		notes = "Central spine intersection.",
	},
	["Spine.South"] = {
		id = "Spine.South",
		zone = "MainOffice",
		pos = { 0, 4.1, 32.0 },
		lookAt = { 0, 4.1, 48.0 },
		notes = "South spine approach to South Lift.",
	},

	-- Level B2 / 07 Recall Ward & Escape Outfall
	["Recall.SeraBench"] = {
		id = "Recall.SeraBench",
		zone = "B2Hall",
		pos = { -14.0, -19.8, 0.0 },
		lookAt = { 0.0, -19.8, 0.0 },
		notes = "Injured coworker Sera Lin seated on west B2 observation bench.",
	},
	["Recall.Workstation.1"] = {
		id = "Recall.Workstation.1",
		zone = "B2Hall",
		pos = { -14.0, -20.0, 23.0 },
		lookAt = { 0.0, -20.0, 23.0 },
		notes = "Wired B2 desk worker 1 (Listener 1).",
	},
	["Recall.Workstation.2"] = {
		id = "Recall.Workstation.2",
		zone = "B2Hall",
		pos = { 14.0, -20.0, 23.0 },
		lookAt = { 0.0, -20.0, 23.0 },
		notes = "Wired B2 desk worker 2 (Listener 2).",
	},
	["Recall.Vault"] = {
		id = "Recall.Vault",
		zone = "B2Hall",
		pos = { 0.0, -19.5, -24.0 },
		lookAt = { 0.0, -19.5, -18.0 },
		notes = "B2 isolation gate / tuning vault.",
	},
	["Recall.Balcony"] = {
		id = "Recall.Balcony",
		zone = "B2Hall",
		pos = { -10.0, -19.0, -24.0 },
		lookAt = { 0.0, -19.0, 0.0 },
		notes = "B2 operator monitor bay.",
	},
	["Recall.Drain"] = {
		id = "Recall.Drain",
		zone = "EscapeTunnel",
		pos = { 72.0, -19.5, -24.0 },
		lookAt = { 72.0, -19.5, -28.0 },
		notes = "Outfall 3B grate extraction socket.",
	},

	-- Safe recovery sockets for dropped key items
	["Recovery.Central"] = {
		id = "Recovery.Central",
		zone = "MainOffice",
		pos = { 0.0, 2.8, 24.0 },
		notes = "Central spine fallback socket.",
	},
	["Recovery.Index"] = {
		id = "Recovery.Index",
		zone = "MainOffice",
		pos = { -16.0, 2.8, -14.0 },
		notes = "01 INDEX reachable floor socket.",
	},
	["Recovery.Audit"] = {
		id = "Recovery.Audit",
		zone = "ArchiveRoom",
		pos = { -16.0, 2.8, 20.0 },
		notes = "02 AUDIT reachable floor socket.",
	},
	["Recovery.Assay"] = {
		id = "Recovery.Assay",
		zone = "MainOffice",
		pos = { 18.0, 2.8, -20.0 },
		notes = "03 ASSAY reachable floor socket.",
	},
	["Recovery.Watch"] = {
		id = "Recovery.Watch",
		zone = "MainOffice",
		pos = { 16.0, 2.8, 22.0 },
		notes = "04 WATCH reachable floor socket.",
	},
	["Recovery.B2"] = {
		id = "Recovery.B2",
		zone = "B2Hall",
		pos = { 0.0, -19.0, 0.0 },
		notes = "B2 center floor socket.",
	},
} :: { [string]: AnchorSpec }

local function tryGetRobloxServices(): (any?, any?)
	local okGame, g = pcall(function()
		return game
	end)
	if not okGame or not g then
		return nil, nil
	end
	local okCs, cs = pcall(function()
		return g:GetService("CollectionService")
	end)
	local okWs, ws = pcall(function()
		return workspace
	end)
	return (if okCs then cs else nil), (if okWs then ws else nil)
end

local function extractCFramePositionAndLook(inst: any): (Vector3?, Vector3?)
	if typeof(inst) ~= "Instance" then
		return nil, nil
	end
	if inst:IsA("Attachment") then
		local cf = inst.WorldCFrame
		return cf.Position, cf.Position + cf.LookVector * 8
	elseif inst:IsA("BasePart") then
		local cf = inst.CFrame
		return cf.Position, cf.Position + cf.LookVector * 8
	elseif inst:IsA("Model") then
		local cf = inst:GetPivot()
		return cf.Position, cf.Position + cf.LookVector * 8
	end
	return nil, nil
end

function DeadAirAnchors.getSpec(anchorId: string): AnchorSpec?
	return DeadAirAnchors.ANCHORS[anchorId]
end

function DeadAirAnchors.listAllIds(): { string }
	local ids: { string } = {}
	for id in pairs(DeadAirAnchors.ANCHORS) do
		table.insert(ids, id)
	end
	table.sort(ids)
	return ids
end

function DeadAirAnchors.resolveAnchor(anchorId: string): (Vector3, Vector3?)
	local cs, ws = tryGetRobloxServices()
	if cs then
		local okTagged, tagged = pcall(function()
			return cs:GetTagged(DeadAirAnchors.TAG_NAME)
		end)
		if okTagged and typeof(tagged) == "table" then
			for _, inst in ipairs(tagged) do
				if inst:GetAttribute(DeadAirAnchors.ANCHOR_ATTR) == anchorId then
					local pos, look = extractCFramePositionAndLook(inst)
					if pos then
						return pos, look
					end
				end
			end
		end
	end
	if ws then
		local layout = ws:FindFirstChild("NightLayout")
		local node = layout and layout:FindFirstChild(anchorId, true)
		if node then
			local pos, look = extractCFramePositionAndLook(node)
			if pos then
				return pos, look
			end
		end
	end

	local spec = DeadAirAnchors.ANCHORS[anchorId]
	if spec then
		local p = Vector3.new(spec.pos[1], spec.pos[2], spec.pos[3])
		local look = if spec.lookAt then Vector3.new(spec.lookAt[1], spec.lookAt[2], spec.lookAt[3]) else nil
		return p, look
	end

	return Vector3.new(0, 4.1, 0), nil
end

function DeadAirAnchors.resolveZone(position: Vector3, instance: Instance?): AcousticZoneId
	if instance ~= nil and typeof(instance) == "Instance" then
		local current: Instance? = instance
		while current ~= nil do
			local attr = current:GetAttribute(DeadAirAnchors.ZONE_ATTR)
			if typeof(attr) == "string" and VALID_ZONES[attr] then
				return attr :: AcousticZoneId
			end
			if current.Name == "Lift intercom" then
				return "Elevator"
			end
			current = current.Parent
		end
	end

	-- Fallback current-map envelopes (9b9b886).
	if position.Z > 100 then
		return "Atrium"
	end
	if position.Y <= -10 then
		if position.X > 48 then
			return "EscapeTunnel"
		end
		return "B2Hall"
	end
	if position.X > 48 then
		if position.Z < -10 then
			return "ExecutiveOffice"
		end
		return "Stairwell"
	end
	if math.abs(position.X) < 8 and position.Z >= 38 then
		return "Elevator"
	end
	if position.X < -6 and position.Z > 6 then
		return "ArchiveRoom"
	end
	return "MainOffice"
end

function DeadAirAnchors.isValidZone(zoneId: string): boolean
	return VALID_ZONES[zoneId] == true
end

function DeadAirAnchors.getRecoverySocketForPosition(pos: Vector3): string
	if pos.Y <= -10 then
		return "Recovery.B2"
	end
	if math.abs(pos.X) < 6 then
		return "Recovery.Central"
	elseif pos.X < 0 then
		return if pos.Z < 0 then "Recovery.Index" else "Recovery.Audit"
	else
		return if pos.Z < 0 then "Recovery.Assay" else "Recovery.Watch"
	end
end

return DeadAirAnchors
