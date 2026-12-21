-- Manual test entry point. Keep this Script disabled by default.
local ServerStorage = game:GetService("ServerStorage")
require(ServerStorage.UnitTest.RunUnitTest)(nil, 5)
