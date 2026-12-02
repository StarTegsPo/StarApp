--!strict
-- MusicSequencer: plays the ORIGINAL procedural soundtrack (Shared/Config/
-- MusicPatterns) for the current music state (AudioController.MusicState:
-- Lobby, Shop, Preparation/Shopping, Suspense, MonsterNearby, Chase, Escape,
-- Results).
--   * one small pool of Sounds per instrument (reused, never piled up)
--   * a new theme starts on the next bar line and fades in; the old one fades
--     out - no cut-offs, never two themes at full volume
--   * a state with an uploaded track (AudioConfig.Music) is left to that track
--   * plays in the Music SoundGroup: Settings > Audio (volume, Music on/off)

local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local MusicPatterns = require(Shared.Config.MusicPatterns)
local AudioConfig = require(Shared.Config.AudioConfig)
local AudioPlayer = require(Shared.Util.AudioPlayer)
local ClientState = require(script.Parent.Parent.ClientState)

local MusicSequencer = {}
local S: any

local VOICES = 5
type Voice = { sounds: { Sound }, next: number }
local voices: { [string]: Voice } = {}

local current: string? = nil -- pattern name now playing
local pending: string? = nil -- pattern waiting for the bar line
local step = 0
local clock = 0
local gain = 0 -- fade of the current pattern (0..1)
local MASTER = 0.55 -- the soundtrack sits under the game sounds

local function buildVoices()
	for name, def in MusicPatterns.Instruments do
		local list = {}
		for i = 1, VOICES do
			local sound = Instance.new("Sound")
			sound.Name = "Music_" .. name .. i
			sound.SoundId = def.sound
			sound.Volume = 0
			sound.SoundGroup = AudioPlayer.Groups.Music
			for _, presetName in def.effects do
				local preset = AudioConfig.EffectPresets[presetName]
				if preset then
					local effect = Instance.new(preset.className)
					for k, v in preset.properties do
						pcall(function()
							(effect :: any)[k] = v
						end)
					end
					effect.Parent = sound
				end
			end
			sound.Parent = SoundService
			list[i] = sound
		end
		voices[name] = { sounds = list, next = 1 }
	end
end

local function playNote(instrument: string, semitone: number, volume: number)
	local voice = voices[instrument]
	local def = MusicPatterns.Instruments[instrument]
	if not voice or not def then
		return
	end
	local sound = voice.sounds[voice.next]
	voice.next = (voice.next % VOICES) + 1
	sound.PlaybackSpeed = MusicPatterns.speedFor(instrument, semitone)
	sound.Volume = def.volume * volume * gain * MASTER
	sound.TimePosition = 0
	sound:Play()
end

-- which pattern should play now (nil = silence / an uploaded track plays)
function MusicSequencer.patternFor(state: string?): string?
	if not state then
		return nil
	end
	local music = (AudioConfig.Music :: any)[state]
	if music and music.id ~= "" then
		return nil -- the owner's uploaded track carries this state
	end
	return MusicPatterns.ForState[state]
end

local function tick(dt: number)
	local wanted = MusicSequencer.patternFor(ClientState.get("musicState"))
	if wanted ~= current and wanted ~= pending then
		pending = wanted
	end
	if not current then
		-- nothing playing: start right away
		if pending then
			current, pending, step, clock, gain = pending, nil, 0, 0, 0
		else
			return
		end
	end
	local pattern = MusicPatterns.Patterns[current :: string]
	if not pattern then
		current = nil
		return
	end
	-- fades: out while a switch is pending, in otherwise
	if pending ~= nil or wanted == nil then
		gain = math.max(0, gain - dt / 1.5)
	else
		gain = math.min(1, gain + dt / 2)
	end
	clock += dt
	local stepTime = MusicPatterns.stepSeconds(pattern)
	while clock >= stepTime do
		clock -= stepTime
		step += 1
		-- switch themes on a bar line (or when the old one has faded out)
		if (pending ~= nil or wanted == nil) and ((step - 1) % pattern.stepsPerBar == 0 or gain <= 0) then
			if pending then
				current, pending, step, clock, gain = pending, nil, 1, 0, 0.05
				pattern = MusicPatterns.Patterns[current :: string]
				stepTime = MusicPatterns.stepSeconds(pattern)
			elseif gain <= 0 then
				current = nil
				return
			end
		end
		if gain > 0.01 then
			local tension = math.max(ClientState.get("fear") or 0, ClientState.get("danger") or 0)
			for _, note in MusicPatterns.notesAt(pattern, step, tension) do
				playNote(note[1], note[2], note[3])
			end
		end
	end
end

function MusicSequencer:Init(services)
	S = services
end

function MusicSequencer:Start()
	buildVoices()
	RunService.Heartbeat:Connect(function(dt)
		local ok, err = pcall(tick, dt)
		if not ok then
			warn("[MusicSequencer] " .. tostring(err))
		end
	end)
end

return MusicSequencer
