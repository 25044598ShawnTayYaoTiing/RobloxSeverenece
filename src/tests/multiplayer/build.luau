--!nocheck
-- Use this mapping instead of the normal Rojo server for a two-client test.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local project = serde.decode("json", fs.readFile("default.project.json"))
local function relocate(node)
	for key, value in node do
		if key == "$path" then
			node[key] = "../" .. value
		elseif type(value) == "table" then
			relocate(value)
		end
	end
end
relocate(project.tree)
project.tree.ServerScriptService.Server.DuoProbe = { ["$path"] = "../src/tests/multiplayer/Duo.server.luau" }
project.tree.StarterPlayer.StarterPlayerScripts.Client.DuoProbe =
	{ ["$path"] = "../src/tests/multiplayer/Duo.client.luau" }
if not fs.isDir(".local") then
	fs.writeDir(".local")
end
fs.writeFile(".local/duo.project.json", serde.encode("json", project, true))
print("Use rojo serve .local/duo.project.json with AFTERSHIFT_InternalAlpha.rbxl")
