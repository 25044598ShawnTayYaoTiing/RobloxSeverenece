--!strict
-- Position relative to the inside control panel. Positive Z points at the lobby.
return function(x: number, y: number, z: number): "outside" | "doorway" | "aboard"
	if math.abs(x) >= 5.6 or math.abs(y) >= 5 then
		return "outside"
	end
	if math.abs(z - 9) < 2 then
		return "doorway"
	end
	if z > 0 and z <= 7 then
		return "aboard"
	end
	return "outside"
end
