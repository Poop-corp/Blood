local AssetService = game:GetService("AssetService")
local BloodSimulator = require(script.Parent.SubModules.BloodSimulator)

local configuration = script.Parent.Parent.Configuration
local PIXELS_PER_STUD = configuration:GetAttribute("PIXELS_PER_STUD")
local CIRCLES_PER_FRAME = configuration:GetAttribute("CIRCLES_PER_FRAME")
local FADE_IN_FRAMES = configuration:GetAttribute("FADE_IN_FRAMES")
local REFERENCE_PART_SIZE = configuration:GetAttribute("REFERENCE_PART_SIZE")
local BLOOD_COLOR = configuration:GetAttribute("BLOOD_COLOR")
local TIME_BETWEEN_BLOOD = configuration:GetAttribute("TIME_BETWEEN_BLOOD")

local SPLATTER_COUNT_MIN = configuration:GetAttribute("SPLATTER_COUNT_MIN") or 1
local SPLATTER_COUNT_MAX = configuration:GetAttribute("SPLATTER_COUNT_MAX") or 3
local SPLATTER_SIZE_MIN = configuration:GetAttribute("SPLATTER_SIZE_MIN") or 0.05
local SPLATTER_SIZE_MAX = configuration:GetAttribute("SPLATTER_SIZE_MAX") or 0.15
local SPLATTER_SCATTER_MIN = configuration:GetAttribute("SPLATTER_SCATTER_MIN") or 0.2
local SPLATTER_SCATTER_MAX = configuration:GetAttribute("SPLATTER_SCATTER_MAX") or 1
local SPLATTER_BLOOD_COLOR = configuration:GetAttribute("SPLATTER_BLOOD_COLOR")
local SPLATTER_TIME_BETWEEN_BLOOD = configuration:GetAttribute("SPLATTER_TIME_BETWEEN_BLOOD") or 0.1

-- Cache editable images so we dont recreate them every time
local editableImages: {[Decal]: EditableImage} = {}
type FadingCircle = {pixelX: number, pixelY: number, pixelRadius: number, frame: number}

-- Find the decal on a part that matches the target face
local function getDecal(part: BasePart, face: Enum.NormalId): Decal
	for _, child in part:GetChildren() do
		if child:IsA("Decal") and child.Face == face then return child end
	end
	return nil
end

-- Get the physical dimensions of a face without needing to know which axis is which
local function getFaceSize(part: BasePart, face: Enum.NormalId): Vector2
	local size = part.Size
	if face == Enum.NormalId.Top or face == Enum.NormalId.Bottom then return Vector2.new(size.X, size.Z)
	elseif face == Enum.NormalId.Front or face == Enum.NormalId.Back then return Vector2.new(size.X, size.Y)
	else return Vector2.new(size.Z, size.Y) end
end

-- Get or create an editable image for a decal
-- Size it based on part dimensions so small parts dont get huge textures
local function getOrCreateEditableImage(decal: Decal, part: BasePart, face: Enum.NormalId): EditableImage
	if editableImages[decal] then return editableImages[decal] end
	local faceSize = getFaceSize(part, face)
	local imageSize = Vector2.new(math.clamp(math.round(faceSize.X * PIXELS_PER_STUD), 64, 1024), math.clamp(math.round(faceSize.Y * PIXELS_PER_STUD), 64, 1024))
	local img = AssetService:CreateEditableImage({ Size = imageSize })
	decal.TextureContent = Content.fromObject(img)
	editableImages[decal] = img
	return img
end

-- Draw a circle that fades in gradually using alpha blending
-- Only draws if the circle is at least partially visible on screen
local function drawCircleAtAlpha(editableImage: EditableImage, imageSize: Vector2, pixelX: number, pixelY: number, pixelRadius: number, alpha: number, color: Color3)
	if pixelX + pixelRadius >= 0 and pixelX - pixelRadius < imageSize.X and pixelY + pixelRadius >= 0 and pixelY - pixelRadius < imageSize.Y then
		editableImage:DrawCircle(Vector2.new(pixelX, pixelY), pixelRadius, color, alpha, Enum.ImageCombineType.AlphaBlend)
	end
end

-- Simulate blood flow on a surface and render it frame by frame with fade in
local function drawBlood(simulator: BloodSimulator.Simulator, part: BasePart, face: Enum.NormalId, hitPosition: Vector3)
	local decal = getDecal(part, face)
	if not decal or not decal:GetAttribute("BloodFramework_allowed") then return end

	local faceSize = getFaceSize(part, face)
	local editableImage = getOrCreateEditableImage(decal, part, face)
	local startUV = BloodSimulator.worldToUV(part, face, hitPosition)
	local result = simulator:CalculateTrajectory(part, face, startUV, 0)

	task.spawn(function()
		local fadingCircles: {FadingCircle} = {}
		local imageSize = editableImage.Size
		local pixelsPerStudX = imageSize.X / faceSize.X
		local i = 1
		local accumulator = 0.0

		-- Keep drawing until all circles are rendered and all fade animations finish
		while i <= #result.Circles or #fadingCircles > 0 do
			-- Update and redraw circles that are still fading in
			local stillFading: {FadingCircle} = {}
			for _, fc in fadingCircles do
				fc.frame += 1
				drawCircleAtAlpha(editableImage, imageSize, fc.pixelX, fc.pixelY, fc.pixelRadius, fc.frame / FADE_IN_FRAMES, BLOOD_COLOR)
				if fc.frame < FADE_IN_FRAMES then table.insert(stillFading, fc) end
			end
			fadingCircles = stillFading

			-- Draw new circles from the simulation at the configured rate
			if i <= #result.Circles then
				accumulator += CIRCLES_PER_FRAME
				local toDraw = math.floor(accumulator)
				accumulator -= toDraw
				for j = i, math.min(i + toDraw - 1, #result.Circles) do
					local circle = result.Circles[j]
					-- Convert UV coords to pixel space and scale radius to match image resolution
					local pixelX = math.round(circle.Position.X * (imageSize.X - 1))
					local pixelY = math.round(circle.Position.Y * (imageSize.Y - 1))
					local pixelRadius = math.round(circle.Radius * REFERENCE_PART_SIZE * pixelsPerStudX)
					if pixelRadius < 1 then pixelRadius = 1 end
					-- Start fading in immediately when we draw it
					drawCircleAtAlpha(editableImage, imageSize, pixelX, pixelY, pixelRadius, 1 / FADE_IN_FRAMES, BLOOD_COLOR)
					table.insert(fadingCircles, {pixelX = pixelX, pixelY = pixelY, pixelRadius = pixelRadius, frame = 1})
					task.wait(TIME_BETWEEN_BLOOD or 0.01)
				end
				i += math.max(toDraw, 0)
			end
			task.wait()
		end
	end)
end

-- Draw scattered splatter circles around the impact point
-- Different from dripping blood because it spreads outward in a radius
local function drawSplash(part: BasePart, face: Enum.NormalId, hitPosition: Vector3)
	local decal = getDecal(part, face)
	if not decal or not decal:GetAttribute("BloodFramework_allowed") then return end
	local faceSize = getFaceSize(part, face)
	local editableImage = getOrCreateEditableImage(decal, part, face)
	local imageSize = editableImage.Size
	local pixelsPerStudX = imageSize.X / faceSize.X
	local startUV = BloodSimulator.worldToUV(part, face, hitPosition)

	task.spawn(function()
		local fadingCircles: {FadingCircle} = {}
		local splatterCount = math.random(SPLATTER_COUNT_MIN, SPLATTER_COUNT_MAX)

		-- Create splat circles around the impact point
		for _ = 1, splatterCount do
			-- Random angle and distance to spread splatters radially
			local angle = math.random() * math.pi * 2
			local scatterDist = SPLATTER_SCATTER_MIN + math.random() * (SPLATTER_SCATTER_MAX - SPLATTER_SCATTER_MIN)
			local splatUV_X = startUV.X + (scatterDist * math.cos(angle)) / faceSize.X
			local splatUV_Y = startUV.Y + (scatterDist * math.sin(angle)) / faceSize.Y
			local splatPixelX = math.round(splatUV_X * (imageSize.X - 1))
			local splatPixelY = math.round(splatUV_Y * (imageSize.Y - 1))
			local splatPixelRadius = math.round((SPLATTER_SIZE_MIN + math.random() * (SPLATTER_SIZE_MAX - SPLATTER_SIZE_MIN)) * pixelsPerStudX)
			if splatPixelRadius < 1 then splatPixelRadius = 1 end
			drawCircleAtAlpha(editableImage, imageSize, splatPixelX, splatPixelY, splatPixelRadius, 1 / FADE_IN_FRAMES, SPLATTER_BLOOD_COLOR)
			table.insert(fadingCircles, {pixelX = splatPixelX, pixelY = splatPixelY, pixelRadius = splatPixelRadius, frame = 1})
			task.wait(SPLATTER_TIME_BETWEEN_BLOOD)
		end

		-- Fade out all the splat circles
		while #fadingCircles > 0 do
			local stillFading: {FadingCircle} = {}
			for _, fc in fadingCircles do
				fc.frame += 1
				drawCircleAtAlpha(editableImage, imageSize, fc.pixelX, fc.pixelY, fc.pixelRadius, fc.frame / FADE_IN_FRAMES, SPLATTER_BLOOD_COLOR)
				if fc.frame < FADE_IN_FRAMES then table.insert(stillFading, fc) end
			end
			fadingCircles = stillFading
			task.wait()
		end
	end)
end

return {
	drawBlood = drawBlood,
	drawSplash = drawSplash
}