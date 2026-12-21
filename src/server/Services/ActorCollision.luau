--!strict
-- Mr. Crane (PROCTOR-06) attacks through range/visibility checks, never physical contact.
-- Preserve walls, lift floors and non-default collision rules from other systems.
local physics = game:GetService("PhysicsService")
local group = "MeridianActors"
if not physics:IsCollisionGroupRegistered(group) then
	physics:RegisterCollisionGroup(group)
end
physics:CollisionGroupSetCollidable(group, group, false)

local function assign(item: Instance)
	if item:IsA("BasePart") and item.CollisionGroup == "Default" then
		item.CollisionGroup = group
	end
end

return function(model: Model)
	model.DescendantAdded:Connect(assign)
	for _, item in model:GetDescendants() do
		assign(item)
	end
end
