--!strict
-- MusicPatterns: ORIGINAL procedural soundtrack of NIGHT SHIFT.
-- Written note by note for this game and played live by the client's
-- MusicSequencer with Roblox's built-in client sounds as instruments (pitch =
-- PlaybackSpeed, 2^(semitone/12)). No external audio, no asset ids. When the
-- owner uploads real tracks (AudioConfig.Music), those take over per state.
--
-- A pattern = bpm, steps per bar (16 = sixteenth notes), number of bars and
-- tracks. A track plays an instrument; `notes[step]` is a semitone offset
-- (or a list of offsets = chord) relative to the instrument's root. Steps run
-- over the whole pattern (bars * stepsPerBar).

-- Layers: a track with `minTension` only plays while the player's tension
-- (FearController) is at least that high - the music thickens smoothly as
-- danger grows instead of switching tracks. `rest = { play, silent }` makes
-- a theme breathe: after `play` bars it stays SILENT for `silent` bars
-- (silence is part of the atmosphere).
export type Track = { instrument: string, volume: number, notes: { [number]: any }, root: number?, minTension: number? }
export type Pattern = { bpm: number, stepsPerBar: number, bars: number, tracks: { Track }, rest: { number }? }

local MusicPatterns = {}

-- instruments: built-in sound + base playback speed + effects (AudioConfig presets)
MusicPatterns.Instruments = {
	bell = { sound = "rbxasset://sounds/electronicpingshort.wav", speed = 0.5, volume = 0.5, effects = { "BigRoom" } },
	pluck = { sound = "rbxasset://sounds/electronicpingshort.wav", speed = 0.25, volume = 0.45, effects = { "Muffle" } },
	bass = { sound = "rbxasset://sounds/action_jump_land.mp3", speed = 0.55, volume = 0.7, effects = { "PitchDeep" } },
	kick = { sound = "rbxasset://sounds/action_jump_land.mp3", speed = 0.32, volume = 0.9, effects = { "Muffle" } },
	hat = { sound = "rbxasset://sounds/clickfast.wav", speed = 2.2, volume = 0.18, effects = {} },
	snare = { sound = "rbxasset://sounds/snap.wav", speed = 0.9, volume = 0.35, effects = { "BigRoom" } },
	pad = { sound = "rbxasset://sounds/electronicpingshort.wav", speed = 0.125, volume = 0.3, effects = { "Chorus", "Cavern" } },
}

local function every(stepsTotal: number, interval: number, offset: number, value: any): { [number]: any }
	local t = {}
	for s = 1 + offset, stepsTotal, interval do
		t[s] = value
	end
	return t
end

-- helper: a list of {step, note} pairs -> notes table
local function seq(list: { { any } }): { [number]: any }
	local t = {}
	for _, pair in list do
		t[pair[1]] = pair[2]
	end
	return t
end

MusicPatterns.Patterns = {
	-- LOBBY: slow, warm, a little lonely (A minor: Am - F - C - G), 4 bars
	Lobby = {
		bpm = 72, stepsPerBar = 16, bars = 4,
		tracks = {
			{ instrument = "bell", volume = 0.55, notes = seq({
				{ 1, 0 }, { 4, 3 }, { 7, 7 }, { 11, 12 }, { 13, 10 },
				{ 17, -4 }, { 20, 0 }, { 23, 3 }, { 27, 8 }, { 29, 7 },
				{ 33, -9 }, { 36, -5 }, { 39, 0 }, { 43, 3 }, { 45, 7 },
				{ 49, -2 }, { 52, 2 }, { 55, 5 }, { 59, 7 }, { 61, 10 },
			}) },
			{ instrument = "bass", volume = 0.5, notes = seq({ { 1, 0 }, { 9, 0 }, { 17, -4 }, { 25, -4 }, { 33, -9 }, { 41, -9 }, { 49, -2 }, { 57, -2 } }) },
			{ instrument = "pad", volume = 0.35, notes = seq({ { 1, { 0, 3, 7 } }, { 17, { -4, 0, 3 } }, { 33, { -9, -5, 0 } }, { 49, { -2, 2, 5 } } }) },
		},
	},
	-- SHOP: light, bouncy, a cheerful supermarket jingle (C major), 2 bars
	Shop = {
		bpm = 112, stepsPerBar = 16, bars = 2,
		tracks = {
			{ instrument = "bell", volume = 0.5, notes = seq({
				{ 1, 12 }, { 3, 16 }, { 5, 19 }, { 7, 16 }, { 9, 17 }, { 11, 14 }, { 13, 12 }, { 15, 11 },
				{ 17, 12 }, { 19, 16 }, { 21, 19 }, { 23, 24 }, { 25, 21 }, { 27, 19 }, { 29, 17 }, { 31, 16 },
			}) },
			{ instrument = "pluck", volume = 0.4, notes = seq({ { 1, { 0, 4, 7 } }, { 5, { 0, 4, 7 } }, { 9, { 5, 9, 12 } }, { 13, { 7, 11, 14 } }, { 17, { 0, 4, 7 } }, { 21, { 9, 12, 16 } }, { 25, { 5, 9, 12 } }, { 29, { 7, 11, 14 } } }) },
			{ instrument = "bass", volume = 0.45, notes = seq({ { 1, 0 }, { 5, 7 }, { 9, 5 }, { 13, 7 }, { 17, 0 }, { 21, 9 }, { 25, 5 }, { 29, 7 } }) },
			{ instrument = "hat", volume = 0.15, notes = every(32, 2, 1, 0) },
		},
	},
	-- PREPARATION / SHOPPING (in the store): sparse, uneasy night-shift motif;
	-- quiet enough that footsteps and the creature stay audible, 4 bars
	Shopping = {
		bpm = 60, stepsPerBar = 16, bars = 4,
		rest = { 8, 4 }, -- 8 bars of music, then 4 bars of silence
		tracks = {
			-- tension layer: a slow pulse joins only when the night gets tense
			{ instrument = "kick", volume = 0.3, minTension = 0.45, notes = seq({ { 1, 0 }, { 4, 0 }, { 17, 0 }, { 20, 0 }, { 33, 0 }, { 36, 0 }, { 49, 0 }, { 52, 0 } }) },
			{ instrument = "bell", volume = 0.35, notes = seq({ { 1, 0 }, { 9, 1 }, { 21, -2 }, { 33, 0 }, { 41, 3 }, { 45, 1 }, { 57, -5 } }) },
			{ instrument = "pad", volume = 0.3, notes = seq({ { 1, { 0, 3 } }, { 33, { -2, 1 } } }) },
			{ instrument = "bass", volume = 0.35, notes = seq({ { 1, -12 }, { 33, -14 } }) },
		},
	},
	-- SUSPENSE / MONSTER NEARBY: a pulse and a creeping tritone, 2 bars
	Suspense = {
		bpm = 84, stepsPerBar = 16, bars = 2,
		tracks = {
			{ instrument = "kick", volume = 0.6, notes = seq({ { 1, 0 }, { 4, 0 }, { 17, 0 }, { 20, 0 } }) }, -- heartbeat
			{ instrument = "pluck", volume = 0.35, notes = seq({ { 9, 0 }, { 13, 6 }, { 25, 1 }, { 29, 7 } }) },
			{ instrument = "pad", volume = 0.3, notes = seq({ { 1, { 0, 6 } }, { 17, { 1, 7 } } }) },
			-- accent layer: high stabs when it is very close
			{ instrument = "bell", volume = 0.3, minTension = 0.65, notes = seq({ { 7, 13 }, { 15, 12 }, { 23, 18 }, { 31, 13 } }) },
		},
	},
	-- CHASE: driving, dissonant, 2 bars
	Chase = {
		bpm = 150, stepsPerBar = 16, bars = 2,
		tracks = {
			{ instrument = "kick", volume = 0.85, notes = every(32, 4, 0, 0) },
			{ instrument = "snare", volume = 0.45, notes = every(32, 8, 4, 0) },
			{ instrument = "hat", volume = 0.2, notes = every(32, 2, 1, 0) },
			{ instrument = "bass", volume = 0.6, notes = seq({ { 1, 0 }, { 3, 0 }, { 5, 1 }, { 7, 0 }, { 9, 6 }, { 11, 5 }, { 13, 1 }, { 15, 0 }, { 17, 0 }, { 19, 0 }, { 21, 1 }, { 23, 3 }, { 25, 6 }, { 27, 7 }, { 29, 6 }, { 31, 1 } }) },
			{ instrument = "bell", volume = 0.35, notes = seq({ { 1, 12 }, { 9, 13 }, { 17, 18 }, { 25, 13 } }) },
		},
	},
	-- ESCAPE (list complete - run for the safe zone!): fast, rising, hopeful-tense
	Escape = {
		bpm = 138, stepsPerBar = 16, bars = 4,
		tracks = {
			{ instrument = "kick", volume = 0.75, notes = every(64, 4, 0, 0) },
			{ instrument = "hat", volume = 0.18, notes = every(64, 2, 1, 0) },
			{ instrument = "snare", volume = 0.35, notes = every(64, 8, 4, 0) },
			{ instrument = "bass", volume = 0.55, notes = seq({
				{ 1, 0 }, { 5, 0 }, { 9, 0 }, { 13, 0 }, { 17, 3 }, { 21, 3 }, { 25, 5 }, { 29, 5 },
				{ 33, 7 }, { 37, 7 }, { 41, 8 }, { 45, 8 }, { 49, 10 }, { 53, 10 }, { 57, 12 }, { 61, 11 },
			}) },
			{ instrument = "bell", volume = 0.45, notes = seq({
				{ 1, 12 }, { 4, 15 }, { 7, 19 }, { 17, 15 }, { 20, 19 }, { 23, 22 },
				{ 33, 19 }, { 36, 22 }, { 39, 24 }, { 49, 22 }, { 52, 24 }, { 55, 27 }, { 61, 24 },
			}) },
		},
	},
	-- RESULTS: relief, a gentle resolving arpeggio (C major -> A minor -> F -> G)
	Results = {
		bpm = 80, stepsPerBar = 16, bars = 4,
		tracks = {
			{ instrument = "bell", volume = 0.5, notes = seq({
				{ 1, 0 }, { 3, 4 }, { 5, 7 }, { 7, 12 },
				{ 17, -3 }, { 19, 0 }, { 21, 4 }, { 23, 9 },
				{ 33, -7 }, { 35, -3 }, { 37, 0 }, { 39, 5 },
				{ 49, -5 }, { 51, -1 }, { 53, 2 }, { 55, 7 }, { 57, 12 },
			}) },
			{ instrument = "pad", volume = 0.3, notes = seq({ { 1, { 0, 4, 7 } }, { 17, { -3, 0, 4 } }, { 33, { -7, -3, 0 } }, { 49, { -5, -1, 2 } } }) },
		},
	},
} :: { [string]: Pattern }

-- which pattern each music state plays (states: AudioController.MusicState)
MusicPatterns.ForState = {
	Lobby = "Lobby",
	Shop = "Shop",
	Preparation = "Shopping",
	Shopping = "Shopping",
	Suspense = "Suspense",
	MonsterNearby = "Suspense",
	Chase = "Chase",
	Escape = "Escape",
	Results = "Results",
}

-- notes due on one step: { { instrument, semitone, volume } }
function MusicPatterns.notesAt(pattern: Pattern, step: number, tension: number?): { { any } }
	local out: { { any } } = {}
	local total = pattern.bars * pattern.stepsPerBar
	local s = ((step - 1) % total) + 1
	if pattern.rest then
		local bar = (step - 1) // pattern.stepsPerBar -- bars since the theme started
		if bar % (pattern.rest[1] + pattern.rest[2]) >= pattern.rest[1] then
			return out -- a silent stretch
		end
	end
	for _, track in pattern.tracks do
		if track.minTension and (tension or 0) < track.minTension then
			continue
		end
		local n = track.notes[s]
		if n ~= nil then
			if type(n) == "table" then
				for _, semitone in n do
					table.insert(out, { track.instrument :: any, semitone + (track.root or 0), track.volume })
				end
			else
				table.insert(out, { track.instrument :: any, n + (track.root or 0), track.volume })
			end
		end
	end
	return out
end

function MusicPatterns.stepSeconds(pattern: Pattern): number
	return 60 / pattern.bpm / (pattern.stepsPerBar / 4)
end

function MusicPatterns.speedFor(instrument: string, semitone: number): number
	local def = MusicPatterns.Instruments[instrument]
	return (if def then def.speed else 1) * 2 ^ (semitone / 12)
end

return MusicPatterns
