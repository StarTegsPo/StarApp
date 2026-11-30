--!strict
-- PlayerAnimationConfig: every body animation of a crew member (R15).
-- Fill an id with "rbxassetid://<id>" of an animation YOU own / are allowed
-- to use (see ANIMATION_ASSET_REQUIREMENTS.md). Empty = fallback:
--   locomotion -> the default Roblox R15 animations
--   actions / overlays -> skipped (the first-person camera effects of
--   PlayerAnimator still give feedback)
-- Locomotion ids (Idle/Walk/Sprint) are put into the character's default
-- Animate script, which is how Roblox expects custom walk/run/idle - they then
-- replicate to every player automatically.

local PlayerAnimationConfig = {}

export type Slot = { id: string, priority: string, looped: boolean, fade: number, speedRef: number? }

PlayerAnimationConfig.Slots = {
	-- locomotion (Enum.AnimationPriority.Movement unless noted)
	Idle = { id = "", priority = "Idle", looped = true, fade = 0.3 },
	Walk = { id = "", priority = "Movement", looped = true, fade = 0.2, speedRef = 11.4 },
	FastWalk = { id = "", priority = "Movement", looped = true, fade = 0.2, speedRef = 16 },
	Sprint = { id = "", priority = "Movement", looped = true, fade = 0.2, speedRef = 21 },
	CrouchIdle = { id = "", priority = "Movement", looped = true, fade = 0.25 },
	CrouchWalk = { id = "", priority = "Movement", looped = true, fade = 0.25, speedRef = 7 },
	CartPush = { id = "", priority = "Movement", looped = true, fade = 0.25, speedRef = 11.4 },
	Stop = { id = "", priority = "Action", looped = false, fade = 0.1 },
	StartRun = { id = "", priority = "Action", looped = false, fade = 0.1 },
	TurnLeft = { id = "", priority = "Action", looped = false, fade = 0.15 },
	TurnRight = { id = "", priority = "Action", looped = false, fade = 0.15 },
	-- actions (one-shots, Action priority)
	PickupItem = { id = "", priority = "Action", looped = false, fade = 0.1 },
	PlaceItem = { id = "", priority = "Action", looped = false, fade = 0.1 },
	OpenDoor = { id = "", priority = "Action", looped = false, fade = 0.1 },
	CloseDoor = { id = "", priority = "Action", looped = false, fade = 0.1 },
	Interact = { id = "", priority = "Action", looped = false, fade = 0.1 },
	UseObject = { id = "", priority = "Action", looped = false, fade = 0.1 },
	UseFlashlight = { id = "", priority = "Action", looped = false, fade = 0.1 },
	EnterHiding = { id = "", priority = "Action", looped = false, fade = 0.1 },
	ExitHiding = { id = "", priority = "Action", looped = false, fade = 0.1 },
	CartInteraction = { id = "", priority = "Action", looped = false, fade = 0.1 },
	-- states / overlays (Action priority with partial weight)
	Fear = { id = "", priority = "Action", looped = true, fade = 0.6 },
	Exhausted = { id = "", priority = "Action", looped = true, fade = 0.5 },
	Suspicious = { id = "", priority = "Action", looped = true, fade = 0.5 },
	Startled = { id = "", priority = "Action", looped = false, fade = 0.05 },
	Recovery = { id = "", priority = "Action", looped = false, fade = 0.2 },
	Landing = { id = "", priority = "Action", looped = false, fade = 0.05 },
	Fall = { id = "", priority = "Movement", looped = true, fade = 0.15 },
}

-- default Animate script children each locomotion slot replaces
PlayerAnimationConfig.AnimateOverrides = {
	Idle = { "idle", "Animation1" },
	Walk = { "walk", "WalkAnim" },
	Sprint = { "run", "RunAnim" },
	Fall = { "fall", "FallAnim" },
}

-- Which locomotion slot fits the character right now (pure, unit-tested).
function PlayerAnimationConfig.locomotion(ctx: { speed: number, mode: string?, pushing: boolean?, falling: boolean? }): string
	if ctx.falling then
		return "Fall"
	end
	local crouch = ctx.mode == "Sneak"
	if ctx.speed < 0.8 then
		return if crouch then "CrouchIdle" else "Idle"
	end
	if crouch then
		return "CrouchWalk"
	end
	if ctx.mode == "Sprint" then
		return "Sprint"
	end
	if ctx.pushing then
		return "CartPush"
	end
	if ctx.mode == "Run" or ctx.speed > 14 then
		return "FastWalk"
	end
	return "Walk"
end

-- overlay (fear / exhausted / suspicious) and its weight 0..1 (pure)
function PlayerAnimationConfig.overlay(ctx: { fear: number, stamina: number, exhausted: boolean, hidden: boolean }): (string?, number)
	if ctx.exhausted or ctx.stamina < 15 then
		return "Exhausted", math.clamp(1 - ctx.stamina / 30, 0.4, 1)
	elseif ctx.fear > 0.65 then
		return "Fear", math.clamp((ctx.fear - 0.65) / 0.35, 0.3, 1)
	elseif ctx.fear > 0.35 and not ctx.hidden then
		return "Suspicious", 0.5
	end
	return nil, 0
end

return PlayerAnimationConfig
