--!nonstrict
-- One isolated crew per floor. NightWire in: action string + a single key.
-- Out: snapshot / game / close / message / cut / dead, never client-authored outcomes.
local Players = game:GetService("Players")
local State = require("./PlayerStateService")
local Lobby = require("./LobbyService")
local Anim = require("./NpcAnimator")
local CCTV = require("./AccessSurveillanceService")
local Recovery = require("./DeadAirCoopRecovery")
local Console = require("./NightConsole")
local Enemy = require("./EnemyAIService")
local Floor = require("./NightFloor")
local V = Vector3.new
local F = CFrame.new
local clock = function()
	return workspace:GetServerTimeNow()
end
local goals = {
	Lift = "South lift   /   Listen",
	Brew = "01 INDEX    /    Brew coffee at the back counter",
	Pour = "Brewing    /    Wait for the green lamp",
	Pickup = "Take your cup",
	Quota = "01 INDEX    /    Calibrate four channels at the desks",
	Mail = "Check your inbox at an INDEX terminal",
	Printer = "01 INDEX    /    Collect the attendance sheet",
	Bin = "Shred the duplicate before inspection",
	Briefing = "02 BRIEFING    /    Play Crane's announcement",
	Transfer = "02 BRIEFING    /    Watch the door",
	Drawer = "ARCHIVES    /    Search the files beneath the directory",
	Shelf = "ARCHIVES    /    Release the bookcase marked 04",
	Vent = "04 WATCH    /    Open the inspection duct",
	Patch = "Cross the duct and recover the recording",
	Recall = "01 INDEX    /    Each survivor must sign in",
	Watch = "04 WATCH    /    Check feed 08 at the console",
	Transit = "SOUTH LIFT    /    Open the panel east of the lift",
	Lock = "Follow the stairs down    /    Tune the vault",
	Split = "RECALL    /    Join the circuit",
	Shutter = "OUTFALL    /    Release the north shutter",
	Drain = "Beyond the shutter    /    Unjam the hatch on the right",
	Exit = "Follow the drain    /    Gather at the round hatch",
	Won = "Carrier lost.   One voice is still transmitting.",
	Lost = "No one answered the roll call.",
}
local movement = require(game.ReplicatedStorage.Shared.Constants).MOVEMENT
local function root(p)
	return p.Character and p.Character:FindFirstChild("HumanoidRootPart")
end
local function move(p, pos, look)
	if root(p) then
		p.Character:PivotTo(CFrame.lookAt(pos, pos + look))
	end
end
local function start(remotes)
	local w = Floor()
	Enemy.setDeadAirMovementAuthority(true)
	local function resetDoors()
		for _, p in { w.secret, w.shelf, w.door, w.shutter, w.hatch } do
			p.CFrame = p:GetAttribute("Closed")
			p.CanCollide = true
		end
		for i in w.banks do
			w.setBank(i, false)
		end
	end
	resetDoors()
	local wire = remotes.NightWire
	local round = nil
	local limits = {}
	local function alive(r, p)
		local s = State.get(p)
		return r == round and r.players[p] and s and s.alive and not Lobby.isPlayerInLobby(p)
	end
	local function living(r)
		local list = {}
		for p in r.players do
			if alive(r, p) then
				table.insert(list, p)
			end
		end
		return list
	end
	local function each(r, action, value)
		for p in r.players do
			if p.Parent == Players then
				wire:FireClient(p, action, value)
			end
		end
	end
	local function orient(r)
		for name, q in w.stations do
			if name:match("^CRT") then
				q.ActionText = if r and r.step == "Mail"
					then "Read mail"
					elseif r and r.step == "Quota" then "Calibrate"
					else "Sign in"
			end
			q.Enabled = r ~= nil
				and (
					name == r.step
					or (name:match("^CRT") ~= nil and (r.step == "Quota" or r.step == "Recall" or r.step == "Mail"))
					or (r.step == "Split" and ((name == "Mix" and not r.mix) or (name == "Field" and not r.field)))
					or (name == "Drop" and r.drop ~= nil)
				)
		end
	end
	local function sync(r)
		if r ~= round then
			return
		end
		orient(r)
		local survivors = living(r)
		if r.recipient and not alive(r, r.recipient) then
			r.recipient = survivors[1]
		end
		for p in r.players do
			local hint = goals[r.step]
			if r.step == "Watch" and r.inspected then
				hint = "04 WATCH   /   Use the B2 routing panel"
			elseif r.step == "Mail" then
				hint = if p == r.recipient
					then "NEW MAIL    /    Check your desk"
					else r.recipient.DisplayName .. " has new mail"
			elseif r.step == "Patch" and p ~= r.runner then
				hint = "Prepare to sign in at 01 INDEX"
			elseif r.step == "Split" then
				hint = if r.mix
					then "East   /   Ground the live pairs"
					elseif r.field then "West   /   Confirm the pulse on the monitor"
					elseif #survivors == 1 then "Run both panels   /   West then east"
					elseif r.operator == p then "Monitor   /   Confirm four pulses in the west bay"
					else "Field   /   Ground the east panel"
			elseif r.step == "Recall" and r.checked[p] then
				hint = "Signed in. Wait for your team."
			elseif r.step == "Exit" and r.checked[p] then
				hint = "At the grate. Wait here for everyone."
			end
			if r.drop then
				hint = "Recover " .. r.item .. "  /  " .. r.dropZone
			elseif r.owner and r.owner ~= p then
				hint = r.owner.DisplayName .. "   /   " .. hint
			end
			if p.Parent == Players then
				wire:FireClient(p, "state", {
					step = r.step,
					lower = r.lower == true,
					goal = hint,
					quota = r.quota,
					warnings = r.warnings,
					untilAt = r.untilAt,
					count = #survivors,
					done = r.ending == true,
				})
			end
		end
	end
	local function close(r, p)
		if not r.sessions[p] then
			return
		end
		Recovery.releasePlayerReservations(r.coop, r.ids[p])
		r.sessions[p] = nil
		if p.Parent == Players then
			wire:FireClient(p, "close")
		end
	end
	local function say(r, pa, text)
		for p in r.players do
			if alive(r, p) then
				remotes.DialogueCue:FireClient(p, {
					speaker = if pa then "Lift intercom" else "Ben Vale",
					cueId = if not pa
						then "ben.coffee_intro"
						elseif r.step == "Brew" then "pa.lift_arrival"
						else "pa.transfer_notice",
					role = if pa then "Intercom" else "Index",
					text = text,
					duration = 4,
					urgent = false,
					npcId = if pa then "lift_pa" else "coworker_2",
				})
			end
		end
	end
	local function phase(r, step, seconds)
		if round ~= r or r.ending then
			return
		end
		for p in r.sessions do
			close(r, p)
		end
		Recovery.onPhaseChange(r.coop, step)
		r.checked = {}
		r.step = step
		w.officeState(step)
		if step ~= "Transfer" and w.briefingDoor.Position.Z < 27.99 then
			w.slide(w.briefingDoor, Vector3.zero, 0.9)
		end
		local signs = {
			Lift = "06   /   GALLEY",
			Brew = "BREW COFFEE",
			Pour = "BREWING...",
			Pickup = "COFFEE READY",
			Quota = "06   /   GALLEY",
		}
		if signs[step] then
			w.setGalley(signs[step])
		end
		if step ~= "Quota" then
			w.coffee(step)
		end
		r.untilAt = if seconds then clock() + seconds else nil
		workspace:SetAttribute("NightPhase", step)
		if step == "Won" or step == "Lost" then
			r.ending = true
			task.delay(7, function()
				if round ~= r then
					return
				end
				round = nil
				orient(nil)
				w.coffee("Lift")
				w.setGalley("06   /   GALLEY")
				w.lift(false)
				if r.drop then
					r.drop:Destroy()
					w.stations.Drop = nil
				end
				w.alarm.Enabled = false
				w.search.Enabled = false
				w.guard.model:PivotTo(F(0, -110, 0))
				resetDoors()
				for p in r.players do
					if p.Parent == Players then
						State.releaseCharacter(p)
						Lobby.sendPlayerToLobby(p)
					end
				end
				workspace:SetAttribute("NightOccupied", false)
				workspace:SetAttribute("NightPhase", "Lobby")
			end)
		end
		sync(r)
	end
	local function warnCrew(r, p)
		if r.ending then
			return
		end
		r.warnings += 1
		each(r, "message", "Inspection strike   " .. r.warnings .. " / 3")
		if r.warnings >= 3 then
			r.warnings = 0
			if p and alive(r, p) then
				State.triggerCaptureDeath(p, w.guard.root)
			end
		end
		sync(r)
	end
	Enemy.onHorrorEvent("CraneCaptureRequested", function(event)
		local r = round
		local p = Players:GetPlayerByUserId(event.userId)
		if
			r
			and p
			and r.hunt
			and alive(r, p)
			and root(p)
			and clock() > (r.grace or 0)
			and (root(p).Position - w.guard.root.Position).Magnitude < 5
		then
			r.grace = clock() + 6
			warnCrew(r, p)
		end
	end)
	local function checkGroup(r)
		local list = living(r)
		if #list == 0 then
			phase(r, "Lost")
			return
		end
		if r.step ~= "Recall" and r.step ~= "Exit" then
			return
		end
		for _, p in list do
			if not r.checked[p] then
				return
			end
			if
				r.step == "Exit"
				and (not root(p) or (root(p).Position - w.stations.Exit.Parent.Position).Magnitude > 9)
			then
				return
			end
		end
		phase(r, if r.step == "Exit" then "Won" else "Watch")
	end
	local function noise(p, pos, strength, source)
		local r = round
		if r and r.hunt and not r.ending and alive(r, p) then
			Enemy.reportNoise(source, pos, strength, source == "Voice", p.UserId)
		end
	end
	State.setNoiseCallback(function(pos, radius, p)
		if p then
			local source = if radius == movement.SprintNoiseRadius
				then "Sprint"
				elseif radius == movement.CrouchNoiseRadius then "Crouch"
				elseif radius == movement.WalkNoiseRadius then "Walk"
				else "MissionEvent"
			noise(p, pos, radius, source)
		end
	end)
	local function take(r, p, item)
		Recovery.grantItem(r.coop, r.ids[p], item)
		r.item = item
		r.owner = p
	end
	local function clear(r)
		if r.drop then
			r.drop:Destroy()
			w.stations.Drop = nil
		end
		if r.item then
			Recovery.clearItem(r.coop, r.item)
		end
		r.owner = nil
		r.item = nil
		r.drop = nil
	end
	local function loss(p, leave)
		local r = round
		if not r or not r.players[p] or r.ending then
			return
		end
		close(r, p)
		if leave then
			r.players[p] = nil
		else
			wire:FireClient(p, "dead")
		end
		Recovery.onPlayerLost(r.coop, r.ids[p], if leave then "Disconnect" else "Death")
		if r.owner == p then
			local record = r.coop.items[r.item]
			local socket = workspace.NightLayout[if r.step == "Bin" then "Recovery.Index" else "Recovery.Audit"]
			local pos = socket.Position
			record.position = { X = pos.X, Y = pos.Y, Z = pos.Z }
			r.owner = nil
			r.dropZone = if r.step == "Bin" then "01 INDEX" else "ARCHIVES"
			r.drop = w.spawn("Dropped " .. r.item, pos, V(1.5, 0.19, 0.91), "EBBB67")
			r.drop.Material = Enum.Material.Neon
			local light = Instance.new("PointLight")
			light.Range = 6
			light.Brightness = 2
			light.Parent = r.drop
			w.station("Drop", "TAKE " .. r.item, nil, r.drop)
			w.stations.Drop.Triggered:Connect(function(other)
				if
					r == round
					and r.drop
					and alive(r, other)
					and root(other)
					and (root(other).Position - r.drop.Position).Magnitude <= 8
				then
					local item = r.item
					local point = root(other).Position
					if
						not Recovery.claimPickup(
							r.coop,
							r.ids[other],
							item,
							{ X = point.X, Y = point.Y, Z = point.Z },
							8
						)
					then
						return
					end
					clear(r)
					take(r, other, item)
					sync(r)
				end
			end)
		end

		r.voice[p] = nil
		if r.runner == p and r.step == "Patch" then
			r.runner = nil
			phase(r, "Vent")
		end
		if r.step == "Split" and r.operator == p then
			r.operator = living(r)[1]
			if r.operator and #living(r) > 1 and not r.mix then
				close(r, r.operator)
			end
		end
		checkGroup(r)
		sync(r)
	end
	State.setCaptureDeathCallback(function(p)
		loss(p, false)
	end)
	Players.PlayerRemoving:Connect(function(p)
		limits[p] = nil
		loss(p, true)
	end)

	local function begin(r, p, name, kind)
		local t = clock()
		local g = Console.start(r, p, name, kind, t)
		if g then
			Console.view(wire, p, g, t)
		else
			wire:FireClient(p, "message", "Station in use")
		end
	end
	local function done(r, p, g)
		close(r, p)
		if r.step == "Quota" then
			r.finished[g.kind] = true
			r.quota += 1
			if r.quota >= 4 then
				local list = living(r)
				r.recipient = list[math.random(#list)]
				phase(r, "Mail")
			else
				sync(r)
			end
		elseif r.step == "Lock" then
			w.slide(w.door, V(0, 13, 0), 1.7)
			local crew = living(r)
			for _, v in crew do
				if r.ids[v] == r.coop.operatorUserId then
					r.operator = v
				end
			end
			r.operator = r.operator or crew[1]
			phase(r, "Split")
			each(r, "cut", "Balcony")
			for i in w.banks do
				task.delay(1 + i * 0.44, function()
					if round == r and workspace:GetAttribute("NightPhase") == "Split" then
						w.setBank(i, true)
					end
				end)
			end
		elseif r.step == "Split" then
			if g.station == "Mix" then
				r.mix = true
			else
				r.field = true
			end
			if r.mix and r.field then
				for i in w.banks do
					task.delay(i * 1.8, function()
						if round == r and workspace:GetAttribute("NightPhase") == "Shutter" then
							w.setBank(i, false)
						end
					end)
				end
				r.hunt = true
				w.guard.model:PivotTo(F(0, -32, 8))
				w.alarm.Enabled = true
				w.search.Enabled = true
				r.alarmAt = clock()
				each(r, "message", "The PA is using your voices. Cut the carrier.")
				phase(r, "Shutter")
			else
				sync(r)
			end
		elseif r.step == "Shutter" then
			w.slide(w.shutter, V(0, 12, 0), 0.5)
			r.hunt = false
			w.alarm.Enabled = false
			w.search.Enabled = false
			w.guard.model:PivotTo(F(0, -110, 0))
			phase(r, "Drain")
		end
	end
	local function use(p, name)
		local r = round
		if not r or r.ending or not alive(r, p) or not root(p) or r.drop then
			return
		end
		local q = w.stations[name]
		if not q or not q.Enabled or (root(p).Position - q.Parent.Position).Magnitude > 8 or r.sessions[p] then
			return
		end
		if r.owner and r.owner ~= p then
			return
		end
		if name:match("^CRT") then
			if r.step == "Mail" then
				if p == r.recipient then
					phase(r, "Printer")
					wire:FireClient(
						p,
						"message",
						"INBOX     /     B. VALE     08:59\nThat second copy is dated tomorrow. Get it off the printer, would you?"
					)
					for _, other in living(r) do
						if other ~= p then
							wire:FireClient(other, "message", "01 INDEX    /    Attendance sheet sent to the printer.")
						end
					end
				else
					wire:FireClient(p, "message", "No unread mail")
				end
				return
			end
			if r.step == "Recall" then
				r.checked[p] = true
				checkGroup(r)
				sync(r)
				return
			end
			if r.step == "Quota" then
				local occupied = {}
				for _, active in r.sessions do
					occupied[active.kind] = true
				end
				local nextKind = Console.nextChannel(r.finished, occupied)
				if nextKind then
					begin(r, p, name, nextKind)
				else
					wire:FireClient(p, "message", "All remaining channels in use.")
				end
			end
			return
		end
		if name == "Brew" then
			phase(r, "Pour", 3.8)
			say(r, false, "Morning. I'd give it a second. It spits at the end.")
		elseif name == "Pickup" then
			local c = p.Character
			local hand = c
				and (
					c:FindFirstChild("RightHand")
					or c:FindFirstChild("Right Arm")
					or c:FindFirstChild("RightLowerArm")
				)
			if not hand then
				return
			end
			w.coffee("Carry", hand)
			w.ben.model:PivotTo(CFrame.lookAt(V(-46, 4.1, 22), V(-52, 4.1, 20)))
			phase(r, "Quota")
		elseif name == "Printer" then
			take(r, p, "REGISTER")
			phase(r, "Bin", if #living(r) > 1 then 36 else 50)
			each(r, "message", "ATTENDANCE    /    Ben Vale signed in twice. The second entry is tomorrow.")
		elseif name == "Bin" then
			clear(r)
			phase(r, "Briefing")
		elseif name == "Briefing" then
			w.ben.model:PivotTo(CFrame.lookAt(V(5, 4.1, 16), V(20, 4.1, 29)))
			phase(r, "Transfer", 6)
			say(r, true, "Ben Vale, please report to Night Records. Leave your desk as it is.")
			each(r, "cut", "Transfer")
			task.delay(3.25, function()
				if round == r and workspace:GetAttribute("NightPhase") == "Transfer" then
					w.slide(w.briefingDoor, V(0, 0, -12), 0.32)
					each(r, "slam")
				end
			end)
			each(r, "message", "Personnel notice    /    Ben Vale has been promoted to Night Records.")
		elseif name == "Drawer" then
			noise(p, root(p).Position, 100, "MissionEvent")
			take(r, p, "DRIVER")
			each(r, "message", "A flathead screwdriver. The handle is stamped 04.")
			phase(r, "Shelf")
		elseif name == "Shelf" then
			clear(r)
			w.slide(w.shelf, V(-7, 0, 0))
			phase(r, "Vent")
		elseif name == "Vent" then
			r.runner = p
			move(p, V(-49, -3.5, -62), V(1, 0, 0))
			phase(r, "Patch", 60)
		elseif name == "Patch" then
			if r.runner ~= p then
				return
			end
			move(p, V(46, 4.3, -56), V(0, 0, 1))
			wire:FireClient(p, "cut", "Signal")
			each(r, "message", "Recording recovered. All staff must sign back in.")
			phase(r, "Recall", 22 + 2 * #living(r))
		elseif name == "Watch" then
			if not r.inspected then
				wire:FireClient(p, "message", "Select 08 at the console first.")
				return
			end
			each(r, "cut", "Playback")
			phase(r, "Transit")
			r.hunt = false
			w.guard.model:PivotTo(F(0, -110, 0))
		elseif name == "Transit" then
			w.slide(w.secret, V(8.5, 0, 0), 1.45)
			r.lower = true
			phase(r, "Lock")
		elseif name == "Lock" then
			begin(r, p, name, "Meter")
		elseif name == "Mix" or name == "Field" then
			if not Console.canWire(#living(r), name == "Mix", r.operator == p) then
				wire:FireClient(p, "message", if name == "Mix" then "Assigned to field" else "Assigned to monitor")
				return
			end
			begin(r, p, name, if name == "Mix" then "Pulse" else "Pairs")
		elseif name == "Shutter" then
			begin(r, p, name, "Memory")
		elseif name == "Drain" then
			w.slide(w.hatch, V(0, 9, 0))
			phase(r, "Exit")
		elseif name == "Exit" then
			r.checked[p] = true
			checkGroup(r)
			sync(r)
		end
	end
	for key, q in w.stations do
		q.Triggered:Connect(function(p)
			use(p, key)
		end)
	end
	wire.OnServerEvent:Connect(function(p, action, key, session)
		local r = round
		if not r or not alive(r, p) or r.ending or type(action) ~= "string" then
			return
		end
		-- Sign out is idempotent even when pressed immediately after a puzzle key.
		if action == "cancel" and r.sessions[p] and r.sessions[p].id == session then
			close(r, p)
			return
		end
		local t = clock()
		if t - (limits[p] or 0) < 0.09 then
			return
		end
		limits[p] = t
		if action == "voice" and t - (r.voice[p] or 0) < 1 then
			return
		end
		if action == "voice" then
			r.voice[p] = t
		end
		if action == "voice" and root(p) then
			noise(p, root(p).Position, 18, "Voice")
			return
		end
		if not r.sessions[p] or r.sessions[p].id ~= session then
			return
		end
		local g = r.sessions[p]
		if not g or action ~= "key" or (key ~= 1 and key ~= 2 and key ~= 3 and key ~= 4) or not root(p) then
			return
		end
		local prompt = w.stations[g.station]
		if not prompt or not prompt.Enabled or (root(p).Position - prompt.Parent.Position).Magnitude > 9 then
			close(r, p)
			return
		end
		if Console.update(g, t, key) then
			done(r, p, g)
		else
			Console.view(wire, p, g, t)
		end
	end)
	Lobby.setReturnCallback(function(p)
		loss(p, true)
		State.releaseCharacter(p)
	end)
	Lobby.setLaunchCallback(function(group)
		if round or #group == 0 or #group > 4 then
			for _, p in group do
				Lobby.sendPlayerToLobby(p)
			end
			return
		end
		local r = {
			players = {},
			voice = {},

			sessions = {},
			checked = {},
			warnings = 0,
			quota = 0,
			finished = {},
			started = clock(),
			step = "Lift",
		}
		round = r
		workspace:SetAttribute("NightOccupied", true)
		resetDoors()
		r.ids = {}
		local ids = {}
		for i, p in group do
			-- Studio multiplayer clients may have negative UserIds. Use a round-local positive slot.
			r.ids[p] = i
			table.insert(ids, i)
		end
		r.coop = Recovery.createContext()
		Recovery.startRound(r.coop, ids, "Lift")
		w.ben.model:PivotTo(F(-46, 4.1, 22))
		w.lift(false)
		for i, p in group do
			r.players[p] = true
			local human = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
			if human then
				human.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			end
			State.reinstateInShift(p, F((i - (#group + 1) / 2) * 2.12, 4.25, 76))
			wire:FireClient(p, "cut", "Lift")
		end
		phase(r, "Lift", 9)
	end)
	local function update(r)
		if r.ending then
			return
		end
		local now = clock()
		local list = living(r)
		if #list == 0 then
			phase(r, "Lost")
			return
		end
		if r.step == "Split" and not r.mix and (not r.operator or not alive(r, r.operator)) then
			r.operator = list[1]
			sync(r)
		end
		if r.open then
			local clearDoor = true
			for _, p in list do
				if not root(p) or root(p).Position.Z > 70.3 then
					clearDoor = false
				end
			end
			if clearDoor then
				w.lift(false)
				r.open = false
				each(r, "seal")
			end
		end
		if r.step == "Lift" and now >= r.untilAt then
			w.lift(true)
			r.open = true
			w.ben.model:PivotTo(CFrame.lookAt(V(-68, 4.1, 57), V(-64, 4.1, 62)))
			Anim.setBaseMode(w.ben.model, "Idle")
			phase(r, "Brew")
			say(r, true, "Sixth floor. Good morning. Your desk is just as you left it.")
		elseif r.step == "Pour" and now >= r.untilAt then
			phase(r, "Pickup")
		elseif r.step == "Transfer" and now >= r.untilAt then
			r.hunt = true
			w.ben.model:PivotTo(F(0, -110, 0))
			w.guard.model:PivotTo(F(0, 4, -32))
			each(r, "message", "Ben's chair is empty. His voice is still coming from the files.")
			phase(r, "Drawer")
		elseif r.step == "Bin" and now >= r.untilAt then
			local owner = r.owner
			clear(r)
			phase(r, "Briefing")
			warnCrew(r, owner or list[1])
		elseif r.step == "Patch" and now >= r.untilAt then
			move(r.runner, V(-68, 4, -55), V(0, 0, -1))
			phase(r, "Vent")
		elseif r.step == "Recall" and now >= r.untilAt then
			local late = nil
			for _, p in list do
				if not r.checked[p] then
					late = p
					break
				end
			end
			phase(r, "Watch")
			if late then
				warnCrew(r, late)
			end
		end
		if r.alarmAt and r.step == "Shutter" then
			local angle = (now - r.alarmAt) * 3
			w.alarm.Brightness = 1.9 + 0.83 * math.sin(angle)
			w.beam.CFrame = F(0, -24, -46) * CFrame.Angles(0, angle, -0.03)
		end
		for _, p in list do
			local hr = root(p)
			if hr then
				local pos = hr.Position

				local g = r.sessions[p]
				if g and ((pos - w.stations[g.station].Parent.Position).Magnitude > 9 or now - g.started > 90) then
					close(r, p)
				elseif g then
					if Console.update(g, now) then
						done(r, p, g)
					elseif now - g.lastSent > 0.45 then
						Console.view(wire, p, g, now)
					end
				end
			end
		end
		if r.step == "Watch" and not r.inspected then
			for _, p in list do
				if CCTV.viewing(p) == "CAM-08" then
					r.inspected = true
					sync(r)
					break
				end
			end
		end
	end
	task.spawn(function()
		while task.wait(0.15) do
			if round then
				update(round)
			end
		end
	end)
end
return { start = start }
