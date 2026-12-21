--!strict
-- Replicate intent only. Clients animate from the replicated root and server time.
local NpcAnimator = {}
function NpcAnimator.setBaseMode(model: Model, mode: string)
	if model:GetAttribute("Posture") ~= mode then
		model:SetAttribute("Posture", mode)
	end
end
function NpcAnimator.triggerTemporaryMode(model: Model, mode: string, duration: number)
	model:SetAttribute("Gesture", mode)
	model:SetAttribute("GestureUntil", workspace:GetServerTimeNow() + duration)
end
return NpcAnimator
