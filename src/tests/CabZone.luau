--!strict
local zone = require("../server/CabZone")
local cases: { { number | string } } = {
	{ 0, -2, 3, "aboard" },
	{ 5.5, 0, 7, "aboard" },
	{ 0, 0, 7.01, "doorway" },
	{ -4, -1, 9, "doorway" },
	{ 0, 0, 10.99, "doorway" },
	{ 0, 0, 11, "outside" },
	{ 0, 24, 4, "outside" },
	{ 0, -24, 4, "outside" },
	{ -6, 0, 4, "outside" },
	{ 0, 0, -1, "outside" },
}
for index, row in cases do
	assert(zone(row[1] :: number, row[2] :: number, row[3] :: number) == row[4], tostring(index))
end
print("Cab occupancy checks passed", #cases)
