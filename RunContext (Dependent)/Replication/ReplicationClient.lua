local AssetService = game:GetService("AssetService")
local UserInputService = game:GetService("UserInputService")
local player = game.Players.LocalPlayer
local camera = workspace.CurrentCamera

-- Wait for the network event that broadcasts blood effects from the server
local ReplicationEvent = game.ReplicatedStorage:WaitForChild("BloodFramework:ReplicationEvent")

local BloodSimulator = require(script.Parent.Parent.Parent.Modules.SubModules.BloodSimulator)
local bloodFunctions = require(script.Parent.Parent.Parent.Modules.DrawBlood)

-- Create a simulator instance with tuned settings for client side rendering
local bloodSimulator = BloodSimulator.new({
	Gravity = 12,
	Friction = 0.8,
	MaxTrailCircles = 100,
})

-- Map action names to their handler functions
-- Each action receives the part face and hit position from the network event
local ReplicationActions = {
	-- Draw blood that flows down the surface
	launch = function(part: BasePart?, face: Enum.NormalId?, hitPosition: Vector3?)
		if not part or not face or not hitPosition then return end
		if not part:IsDescendantOf(workspace) then return end
		bloodFunctions.drawBlood(bloodSimulator, part, face, hitPosition)
	end,
	-- Draw scattered splatter circles around the impact
	splash = function(part: BasePart?, face: Enum.NormalId?, hitPosition: Vector3?)
		if not part or not face or not hitPosition then return end
		if not part:IsDescendantOf(workspace) then return end
		bloodFunctions.drawSplash(part, face, hitPosition)
	end,
}

-- Listen for blood events from the server and execute the matching action
ReplicationEvent.OnClientEvent:Connect(function(action: string, ...)
	if not ReplicationActions[action] then return end
	ReplicationActions[action](...)
end)