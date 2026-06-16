--!strict
local CreatorTypes = {}

-- Filter types for parts
-- Гsed to create decals in the required parts
export type Filter = "Exclude" | "Include"
-- Used to exclude or include some Normals when creating decals
export type DecalExclude = "Front" | "Back" | "Top" | "Bottom" | "Left" | "Right"
export type DecalExcludesList = {
	[Instance]: { DecalExclude } 
}

-- Type fror blood circle
export type BloodCircle = {
	Position: Vector2,
	Radius: number,
}

-- BloodSimulator config
export type Config = {
	Gravity: number?,
	Friction: number?,
	Wobble: number?,
	MinRadius: number?,
	MaxRadius: number?,
	TrailSpacing: number?,
	MaxTrailCircles: number?,
}

-- Trajectory result
-- Used to simulate blood flow
export type TrajectoryResult = {
	Circles: {BloodCircle},
}

-- Main class type
export type Simulator = {
	Config: Config,
	new: (defaultConfig: Config?) -> Simulator,
	worldToUV: (part: BasePart, face: Enum.NormalId, worldPosition: Vector3) -> Vector2,
	getFaceFlow: (part: BasePart, face: Enum.NormalId) -> (Vector2, number, Vector2),
	CalculateTrajectory: (self: Simulator, part: BasePart, face: Enum.NormalId, startUV: Vector2, startSpeed: number?) -> TrajectoryResult,
	CalculateTrajectoryScreen: (self: Simulator, imageSize: Vector2, startUV: Vector2, startSpeed: number?) -> TrajectoryResult,
}

-- Decal sides in string format
local DecalSidesString = {
	"Front", "Back", "Top", "Bottom", "Left", "Right"
}

-- Get allowed parts for decal creating
function CreatorTypes.getAllowed(filter: Filter, list: {Instance}?, where: Instance): {BasePart}
	if not where or not filter then return {} end

	local checkList = list or {}
	local allowed: {BasePart} = {}
	
	local function isListed(obj: Instance): boolean
		for _, item in checkList do
			if obj == item or obj:IsDescendantOf(item) then
				return true
			end
		end
		return false
	end

	local objectsToCheck = where:GetDescendants()
	table.insert(objectsToCheck, where)

	for _, object in objectsToCheck do
		if object:IsA("BasePart") then
			local inList = isListed(object)

			if (filter == "Include" and inList) or (filter == "Exclude" and not inList) then
				table.insert(allowed, object)
			end
		end
	end

	return allowed
end

-- Create decals in allowed parts
function CreatorTypes.fillWithDecals(object: BasePart, exclude: {DecalExclude}?)
	if typeof(object) ~= "Instance" or not object:IsA("BasePart") then return end
	local excludeList = exclude or {}

	for _, side in DecalSidesString do
		if table.find(excludeList, side) then continue end

		local decal = Instance.new("Decal")
		decal.Name = side
		decal.Face = Enum.NormalId[side]
		decal:SetAttribute("BloodFramework_allowed", true)
		decal.Parent = object
	end
end

return CreatorTypes