local Types = require(script.Parent.Parent.Types.CreatorTypes)

local BloodSimulator = {}
BloodSimulator.__index = BloodSimulator

-- Define right and down axes for each face so we can map world coords to UV space
-- Each face needs two perpendicular directions to work with 2D texture coordinates
local Axises: {[Enum.NormalId]: {Right: Vector3, Down: Vector3}} = {
	[Enum.NormalId.Front] = {Right = Vector3.new(-1,0,0), Down = Vector3.new(0,-1,0)},
	[Enum.NormalId.Back] = {Right = Vector3.new(1,0,0), Down = Vector3.new(0,-1,0)},
	[Enum.NormalId.Left] = {Right = Vector3.new(0,0,-1), Down = Vector3.new(0,-1,0)},
	[Enum.NormalId.Right] = {Right = Vector3.new(0,0,1), Down = Vector3.new(0,-1,0)},
	[Enum.NormalId.Top] = {Right = Vector3.new(1,0,0), Down = Vector3.new(0,0,1)},
	[Enum.NormalId.Bottom] = {Right = Vector3.new(1,0,0), Down = Vector3.new(0,0,-1)},
}

-- Spawn a new simulator instance with optional config parameters
-- All settings get sensible defaults if not provided so you can call new() with nothing
function BloodSimulator.new(config: Types.Config?): Types.Simulator
	local cfg: Types.Config = config or ({} :: Types.Config)
	local self = setmetatable({
		Config = {
			Gravity = cfg.Gravity or 9.8,
			Friction = cfg.Friction or 0.6,
			Wobble = cfg.Wobble or 0.15,
			MinRadius = cfg.MinRadius or 0.015,
			MaxRadius = cfg.MaxRadius or 0.04,
			TrailSpacing = cfg.TrailSpacing or 0.01,
			MaxTrailCircles = cfg.MaxTrailCircles or 150,
		}
	}, BloodSimulator) :: any
	return self
end

-- Convert a point in world space to UV coordinates on a part face
-- U goes left right V goes up down on the texture
function BloodSimulator.worldToUV(part: BasePart, face: Enum.NormalId, worldPosition: Vector3): Vector2
	local axis = Axises[face]
	if not axis then return Vector2.new(0, 0) end

	local size = part.Size
	local width = math.abs(size:Dot(axis.Right))
	local height = math.abs(size:Dot(axis.Down))

	-- Move to part local space then project onto the face axes
	local localPos = part.CFrame:PointToObjectSpace(worldPosition)
	local u = localPos:Dot(axis.Right) / width  + 0.5
	local v = localPos:Dot(axis.Down)  / height + 0.5

	return Vector2.new(u, v)
end

-- Figure out which way blood flows on this face based on gravity and surface angle
-- Returns the direction it flows the strength of the pull and the physical size of the face
function BloodSimulator.getFaceFlow(part: BasePart, face: Enum.NormalId): (Vector2, number, Vector2)
	local axis = Axises[face]
	assert(axis, "Wrong Axis")

	local size = part.Size
	local width = math.abs(size:Dot(axis.Right))
	local height = math.abs(size:Dot(axis.Down))

	-- Convert the local face axes to world space to understand the orientation
	local worldRight = part.CFrame:VectorToWorldSpace(axis.Right).Unit
	local worldDown = part.CFrame:VectorToWorldSpace(axis.Down).Unit

	-- Project gravity onto the face to see which way pulls harder
	local gravity = Vector3.new(0, -1, 0)
	local flow = Vector2.new(gravity:Dot(worldRight), gravity:Dot(worldDown))

	local steepness = flow.Magnitude
	-- If nearly flat use down as default direction otherwise use the calculated flow direction
	local direction = if steepness < 1e-4 then Vector2.new(0, 1) else flow.Unit

	return direction, steepness, Vector2.new(width, height)
end

-- Run the blood simulation across a surface and collect all the droplets
-- Tracks position velocity and radius of each drop and the trail behind it
function BloodSimulator:Simulate(flowDirection: Vector2, steepness: number, faceSize: Vector2, startUV: Vector2, startSpeed: number?): Types.TrajectoryResult
	local self: Types.Simulator = self :: any
	local cfg = self.Config

	-- Get perpendicular direction for side to side wobble
	local perp = Vector2.new(-flowDirection.Y, flowDirection.X)

	local circles: {Types.BloodCircle} = {}

	local currentUV = Vector2.new(math.clamp(startUV.X, 0.001, 0.999), math.clamp(startUV.Y, 0.001, 0.999))
	local speed = startSpeed or 0
	local radius = cfg.MinRadius + math.random() * (cfg.MaxRadius - cfg.MinRadius)
	local wobblePhase = math.random() * math.pi * 2
	local distanceSinceTrail = 0

	table.insert(circles, {Position = currentUV, Radius = radius})

	local dt = 1 / 60
	local maxSteps = 1000
	local steps = 0

	while steps < maxSteps do
		steps += 1

		-- Gravity accelerates the drop faster if the surface is steep
		local accel = cfg.Gravity * steepness
		speed += accel * dt
		-- Friction slows it down each frame
		speed *= math.clamp(1 - cfg.Friction * dt, 0, 1)
		-- Stop if nearly motionless and gravity is weak
		if speed < 0.001 and accel < 0.001 then break end

		-- Sine wave wobble makes the path look organic not robotic
		wobblePhase += dt * 3
		local wobble = math.sin(wobblePhase) * cfg.Wobble

		-- Convert the current speed into movement in UV space
		local moveStuds = speed * dt
		local moveUV = Vector2.new((flowDirection.X * moveStuds + perp.X * wobble * dt) / faceSize.X, (flowDirection.Y * moveStuds + perp.Y * wobble * dt) / faceSize.Y)
		currentUV += moveUV
		distanceSinceTrail += moveUV.Magnitude

		-- Fell off the edge of the face
		if currentUV.X < 0 or currentUV.X > 1 or currentUV.Y < 0 or currentUV.Y > 1 then break end

		-- Drop a new circle in the trail every so often
		if distanceSinceTrail >= cfg.TrailSpacing then
			distanceSinceTrail = 0
			if #circles < cfg.MaxTrailCircles then
				-- Trail drops are smaller and slightly randomized
				local trailRadius = radius * (0.5 + math.random() * 0.3)
				table.insert(circles, {Position = currentUV, Radius = trailRadius})
				-- Main drop shrinks as it moves to look more realistic
				radius = math.max(cfg.MinRadius * 0.5, radius * 0.99)
			else
				break
			end
		end
	end

	return {Circles = circles}
end

-- Convenience wrapper that looks up the flow parameters and runs the simulation
function BloodSimulator:CalculateTrajectory(part: BasePart, face: Enum.NormalId, startUV: Vector2, startSpeed: number?): Types.TrajectoryResult
	local self: Types.Simulator = self :: any
	local flowDirection, steepness, faceSize = BloodSimulator.getFaceFlow(part, face)
	return self:Simulate(flowDirection, steepness, faceSize, startUV, startSpeed)
end

return BloodSimulator