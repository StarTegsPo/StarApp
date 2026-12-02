--!strict
-- PromoCodes: codes defined in code (server only - never replicated to clients).
-- More codes can be created / disabled live by admins with the chat command
--   /promo create CODE tokens=100 xp=50 item=beam_red days=7 uses=500
--   /promo disable CODE      /promo list
-- (stored in the "NightShift_Promo_v1" DataStore, see PromoService).
--
-- TEST CODES: marked test = true. They only work while
-- GameConfig.EnableTestPromoCodes is true - set it to false before release.

export type Reward = { tokens: number?, xp: number?, item: string? }
export type Code = { code: string, reward: Reward, expires: number?, enabled: boolean, test: boolean?, maxUses: number? }

return {
	{ code = "TEST_TOKENS", reward = { tokens = 250 }, enabled = true, test = true },
	{ code = "TEST_XP", reward = { xp = 300 }, enabled = true, test = true },
	{ code = "TEST_BADGE", reward = { item = "badge_tester", tokens = 50 }, enabled = true, test = true },
	{ code = "TEST_EXPIRED", reward = { tokens = 1 }, enabled = true, test = true, expires = 1700000000 }, -- always expired (for testing)
	{ code = "NIGHTSHIFT", reward = { tokens = 100, item = "beam_cold" }, enabled = true, expires = 1830297600 }, -- launch code, expires 2028-01-01
} :: { Code }
