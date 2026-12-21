-- Studio-only route checks for the open-door Annex tour.
local PathfindingService = game:GetService("PathfindingService")
local CollectionService = game:GetService("CollectionService")

return function(t)
	local annex = workspace:FindFirstChild("AFTERSHIFT")
	if not annex or annex:GetAttribute("Annex") ~= 6 or #CollectionService:GetTagged("AftershiftDoor") > 0 then
		return
	end

	local function check(name, first, last, limit)
		t.test(name, function()
			local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = false })
			path:ComputeAsync(first, last)
			local ok = path.Status == Enum.PathStatus.Success
			local distance = 0
			local previous = first
			for _, point in path:GetWaypoints() do
				distance += (point.Position - previous).Magnitude
				previous = point.Position
			end
			path:Destroy()
			assert(ok, "No walking route")
			assert(distance <= limit, ("Route detours for %.1f studs"):format(distance))
		end)
	end

	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			local sector = (if x < 0 then "west" else "east") .. (if z < 0 then " north" else " south")
			local corner = Vector3.new(x * 33, 4, z * 44)
			check("Main entrance " .. sector, Vector3.new(0, 4, 0), Vector3.new(x * 22, 4, z * 20), 56)
			check("Return corridor " .. sector, Vector3.new(0, 4, z * 44), corner, 43)
			check("Rear threshold " .. sector, corner, Vector3.new(x * 33, 4, z * 35), 14)
			check("Recall bay " .. sector, Vector3.new(0, -20, -43), Vector3.new(14 * x, -20, 20 * z), 100)
		end
	end
	check("Recall spine", Vector3.new(0, -20, -43), Vector3.new(0, -20, 43), 95)
end
