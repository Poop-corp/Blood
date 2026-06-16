local CreatorTypes = require(script.Parent.Parent.Modules.Types.CreatorTypes)

-- Set to Include to process the FilterList or Exclude to skip those items
local FilterType: CreatorTypes.Filter = "Include"

-- Start searching from workspace to find all objects
local ObjectsFindPath = workspace

-- These are the specific items we want to process
local FilterList: {Instance} = workspace.Bloody:GetChildren()

-- Parts in this table wont get decals applied to their specified faces
local DecalFillingExcludes: CreatorTypes.DecalExcludesList = {

}

-- Get all objects that match the filter criteria
local Objects = CreatorTypes.getAllowed(FilterType, FilterList, ObjectsFindPath)
if not Objects then return error("Something went wrong. BloodFramework:Objects is nil") end

-- Add decals to all valid parts so they can receive blood rendering
for _, object in Objects do
	if object:IsA("BasePart") then
		CreatorTypes.fillWithDecals(object, DecalFillingExcludes[object])
	end
end