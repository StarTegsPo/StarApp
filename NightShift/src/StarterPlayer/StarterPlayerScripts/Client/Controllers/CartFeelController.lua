--!strict
-- CartFeelController: the cart you push feels like an object on wheels.
--
-- The server welds the held cart to your character (CartManager:Push, weld
-- "HandWeld"). That stays authoritative. This controller only changes what
-- YOU feel and see, locally:
--   * inertia: the basket lags a little behind sharp turns (pivoting around
--     the handle you hold), drifts a touch forward when you stop, sits back
--     when you accelerate; small road vibration while rolling
--   * collision: the cart's collision hull is solid while you hold it, so
--     pushing into a shelf / wall / freezer STOPS you (your client simulates
--     your character, the hull is part of that assembly). The server still
--     detects the crash geometrically, makes the noise and plays the sound.
--   * on a crash: a short visual knock-back + tilt of the cart (strength by
--     speed) and a camera nudge; never a long shake
-- Joint offsets on the client never replicate (the server keeps its own
-- C0), so other players and the server are unaffected.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer

local CartFeelController = {}
local S: any

type Spring = { x: number, v: number }
local function spring(): Spring
	return { x = 0, v = 0 }
end
local function stepSpring(s: Spring, target: number, stiffness: number, damping: number, dt: number)
	local a = (target - s.x) * stiffness - s.v * damping
	s.v += a * dt
	s.x += s.v * dt
end

local yaw, slide, pitch, roll = spring(), spring(), spring(), spring()
local held: { base: BasePart, weld: Weld, baseC0: CFrame, hull: BasePart?, solid: boolean }? = nil
local lastYawAngle: number? = nil
local lastForward = 0
local lastBumpAt = 0
local maxRecentSpeed = 0
local PIVOT = 2.1 -- studs from the cart centre back to the handle (rotation pivot)

local overlap = OverlapParams.new()
overlap.FilterType = Enum.RaycastFilterType.Exclude
overlap.RespectCanCollide = true

local function ignoreList(): { Instance }
	local list: { Instance } = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(list, p.Character)
		end
	end
	for _, name in { "Carts", "ActiveProducts", "Pickups", "Monster", "Batteries" } do
		local f = workspace:FindFirstChild(name)
		if f then
			table.insert(list, f)
		end
	end
	for _, cart in CollectionService:GetTagged("Cart") do
		table.insert(list, cart)
	end
	return list
end

local function findHeld(root: BasePart)
	if held and held.weld.Parent and held.weld.Part0 == root then
		return
	end
	if held then
		-- the old weld is gone (released / regrabbed): forget local offsets
		held = nil
	end
	for _, cart in CollectionService:GetTagged("Cart") do
		local base = cart:FindFirstChild("Base")
		local weld = base and base:FindFirstChild("HandWeld")
		if weld and weld:IsA("Weld") and weld.Part0 == root and base:IsA("BasePart") then
			local hull = cart:FindFirstChild("Hull")
			held = { base = base, weld = weld, baseC0 = weld.C0, hull = if hull and hull:IsA("BasePart") then hull else nil, solid = false }
			yaw.x, yaw.v, slide.x, slide.v, pitch.x, pitch.v, roll.x, roll.v = 0, 0, 0, 0, 0, 0, 0, 0
			lastYawAngle = nil
			return
		end
	end
end

-- the cart's server-side position (no local visual offset)
local function trueBaseCFrame(root: BasePart): CFrame?
	local h = held
	if not h then
		return nil
	end
	return root.CFrame * h.baseC0
end

local function obstacleAhead(baseCF: CFrame): boolean
	overlap.FilterDescendantsInstances = ignoreList()
	-- same box as the server (CartManager.obstacleAhead)
	local parts = workspace:GetPartBoundsInBox(baseCF * CFrame.new(0, 1.6, -2.3), Vector3.new(2.2, 1.2, 0.6), overlap)
	return #parts > 0
end

-- products in the basket hop on a crash (client-only Weld C0 offsets)
type Hop = { weld: Weld, base: CFrame, start: number, height: number, tilt: Vector3 }
local hops: { Hop } = {}
local HOP_TIME = 0.32

local function hopContents(strength: number)
	local h = held
	local contents = h and h.base.Parent and h.base.Parent:FindFirstChild("Contents")
	if not contents then
		return
	end
	for _, weld in contents:GetDescendants() do
		if weld:IsA("Weld") and weld.Name == "BasketWeld" then
			local already = false
			for _, hop in hops do
				if hop.weld == weld then
					already = true
				end
			end
			if not already then
				table.insert(hops, {
					weld = weld,
					base = weld.C0,
					start = os.clock() + math.random() * 0.05,
					height = (0.12 + strength * 0.35) * (0.7 + math.random() * 0.6),
					tilt = Vector3.new((math.random() - 0.5), (math.random() - 0.5), (math.random() - 0.5)) * (0.15 + strength * 0.5),
				})
			end
		end
	end
end

local function updateHops()
	local now = os.clock()
	for i = #hops, 1, -1 do
		local hop = hops[i]
		local t = (now - hop.start) / HOP_TIME
		if not hop.weld.Parent or t >= 1 then
			if hop.weld.Parent then
				hop.weld.C0 = hop.base
			end
			table.remove(hops, i)
		elseif t > 0 then
			local lift = math.sin(t * math.pi) * hop.height
			local k = math.sin(t * math.pi)
			hop.weld.C0 = hop.base * CFrame.new(0, lift, 0) * CFrame.Angles(hop.tilt.X * k, hop.tilt.Y * k, hop.tilt.Z * k)
		end
	end
end

function CartFeelController:Kick(strength: number)
	strength = math.clamp(strength, 0, 1)
	hopContents(strength)
	slide.v -= 3 + strength * 7 -- knocked back toward you
	pitch.v += 1.2 + strength * 3 -- front lifts a little
	roll.v += (math.random() - 0.5) * strength * 2
	if S and S.CameraController and S.CameraController.AddShake then
		S.CameraController:AddShake(0.08 + strength * 0.18)
	end
end

local function update(dt: number)
	updateHops()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") or player:GetAttribute("Pushing") ~= true then
		held = nil
		return
	end
	findHeld(root)
	local h = held
	if not h then
		return
	end
	dt = math.min(dt, 1 / 20)
	local baseCF = trueBaseCFrame(root) :: CFrame
	-- solid hull while held: enable it only when it isn't already inside something
	if h.hull and not h.solid then
		overlap.FilterDescendantsInstances = ignoreList()
		local inside = workspace:GetPartBoundsInBox(baseCF * CFrame.new(0, 1.6, 0), h.hull.Size, overlap)
		if #inside == 0 then
			h.hull.CanCollide = true
			h.solid = true
		end
	end
	-- motion of the character
	local look = root.CFrame.LookVector
	local angle = math.atan2(-look.X, -look.Z)
	local yawRate = 0
	if lastYawAngle then
		local delta = angle - lastYawAngle
		if delta > math.pi then
			delta -= 2 * math.pi
		elseif delta < -math.pi then
			delta += 2 * math.pi
		end
		yawRate = delta / dt
	end
	lastYawAngle = angle
	local v = root.AssemblyLinearVelocity
	local forward = v:Dot(baseCF.LookVector)
	local right = v:Dot(baseCF.RightVector)
	local accel = (forward - lastForward) / dt
	lastForward = forward
	local speed = Vector3.new(v.X, 0, v.Z).Magnitude
	-- only speed TOWARD the front of the cart counts: turning on the spot next
	-- to a shelf is not a crash
	maxRecentSpeed = math.max(math.max(forward, 0), maxRecentSpeed - dt * 12)
	-- crash feedback: the hull stopped us right at an obstacle
	if maxRecentSpeed > 6 and os.clock() - lastBumpAt > 0.9 and obstacleAhead(baseCF) then
		lastBumpAt = os.clock()
		CartFeelController:Kick((maxRecentSpeed - 6) / 14)
		maxRecentSpeed = 0
	end
	-- targets (radians / studs), all small: weight, not wobble
	local yawTarget = math.clamp(-yawRate * 0.05, -0.13, 0.13)
	local slideTarget = math.clamp(-accel * 0.01, -0.16, 0.24)
	local rollTarget = math.clamp(-right * 0.006 + yawRate * 0.01, -0.05, 0.05)
	local vibration = if speed > 2 then math.sin(os.clock() * 31) * 0.004 * math.clamp(speed / 16, 0, 1) else 0
	stepSpring(yaw, yawTarget, 70, 12, dt)
	stepSpring(slide, slideTarget, 55, 10, dt)
	stepSpring(pitch, vibration, 90, 13, dt)
	stepSpring(roll, rollTarget, 80, 12, dt)
	h.weld.C0 = h.baseC0 * CFrame.new(0, 0, PIVOT) * CFrame.Angles(pitch.x, yaw.x, roll.x) * CFrame.new(0, 0, -PIVOT - slide.x)
end

function CartFeelController:Init(registry)
	S = registry
end

function CartFeelController:Start()
	RunService:BindToRenderStep("NightShiftCartFeel", Enum.RenderPriority.Character.Value + 1, update)
	player:GetAttributeChangedSignal("Pushing"):Connect(function()
		if player:GetAttribute("Pushing") ~= true then
			held = nil
		end
	end)
end

return CartFeelController
