-- Create a remote event for syncing blood effects across all clients
local ReplicationEvent = Instance.new("RemoteEvent")
ReplicationEvent.Name = "BloodFramework:ReplicationEvent"
ReplicationEvent.Parent = game.ReplicatedStorage

-- Local bindable event for server side code to trigger replication without needing the player object
local ReplicationBindEvent = Instance.new("BindableEvent")
ReplicationBindEvent.Name = "BloodFramework:ReplicationBloodEvent"
ReplicationBindEvent.Parent = game.ReplicatedStorage

-- When a client sends a blood event broadcast it to all other clients
-- This way the player who triggered the blood sees it immediately while others get the network update
ReplicationEvent.OnServerEvent:Connect(function(player, ...)
	for _, nPlayer in game.Players:GetPlayers() do
		if nPlayer ~= player then
			ReplicationEvent:FireClient(nPlayer, ...)
		end
	end
end)

-- When the server fires the bindable event relay it to all clients at once
-- Use this when server side code needs to trigger blood without a specific player
ReplicationBindEvent.Event:Connect(function(...)
	ReplicationEvent:FireAllClients(...)
end)