--!strict
-- Optional, for multiplayer code: require("@luautest/network"). A pretend server and players whose remotes
-- arrive late on a fake clock. Adapted from Keystone's NetSimulator

local FakeInstance = require("./FakeInstance")
local Rng = require("./rng")
local Signal = require("./Signal")

-- ping and jitter are round trip milliseconds; each direction gets half
local PROFILES: { [string]: any } = {
	stable = { ping = 40, jitter = 4, loss = 0 },
	mobile = { ping = 150, jitter = 80, loss = 0.03 },
	spiky = { ping = 60, jitter = 10, loss = 0.005, spike = { everyS = 20, durationS = 1, extraMs = 800 } },
	volatile = { jitter = 40, loss = 0.02, walk = { minMs = 80, maxMs = 400, msPerS = 150 } },
}
local SETTINGS = { name = true, profile = true, ping = true, jitter = true, loss = true }
local WALK_STEP = 0.1
local SHORTEST = 0.001

local network = {}

-- What arrives is a copy taken when it was sent
local function copy(value: any, seen: { [any]: any }): any
	if type(value) == "function" then
		return nil
	end
	if type(value) ~= "table" or (rawget(value, "ClassName") and rawget(value, "Attributes")) then
		return value
	end
	if seen[value] then
		return seen[value]
	end
	local result = {}
	seen[value] = result
	for key, item in next, value do
		local newKey = copy(key, seen)
		if newKey ~= nil then
			result[newKey] = copy(item, seen)
		end
	end
	return result
end

local function pack(...: any): any
	local packed = table.pack(...)
	local seen = {}
	for index = 1, packed.n do
		packed[index] = copy(packed[index], seen)
	end
	return packed
end

local function settingsFor(given: any): any
	if type(given) ~= "table" or type(given.name) ~= "string" then
		error("each player needs a name", 0)
	end
	for key in given do
		if not SETTINGS[key] then
			error(`player "{given.name}" has an unknown setting "{key}"`, 0)
		end
	end
	local settings: any = { ping = 0, jitter = 0, loss = 0 }
	if given.profile then
		local profile = PROFILES[given.profile]
		if not profile then
			error(`unknown profile "{given.profile}". Use stable, mobile, spiky or volatile`, 0)
		end
		settings = table.clone(profile)
	end
	for _, key in { "ping", "jitter", "loss" } do
		local value = given[key]
		if value ~= nil then
			if type(value) ~= "number" or not (value >= 0) or (key == "loss" and value > 1) then
				error(`player "{given.name}" has a bad {key}: {tostring(value)}`, 0)
			end
			settings[key] = value
		end
	end
	if given.ping then
		settings.walk = nil
	end
	return settings
end

function network.new(t: any, players: { any }): any
	local run = type(t) == "table" and rawget(t, "_run")
	if not run then
		error("network.new needs the test's t first: network.new(t, players)", 2)
	end
	-- A failing test then prints the seed to replay it with
	run.used = true
	local clock, seed = t.clock, run.seed
	local startedAt = clock.Now
	local byName: { [string]: any } = {}
	local ordered: { any } = {}
	local remotes: { [string]: any } = {}

	local function remoteRecord(name: string): any
		local record = remotes[name]
		if not record then
			record = { unreliable = false, onServer = Signal.new(clock), server = nil :: any }
			remotes[name] = record
		end
		return record
	end

	-- The player's round trip now, in seconds
	local function roundTrip(state: any): number
		local settings = state.settings
		local elapsed = clock.Now - startedAt
		local ms = settings.ping
		local walk = settings.walk
		if walk then
			-- Fixed steps, so the path doesn't depend on when packets are sent
			while (state.walkSteps + 1) * WALK_STEP <= elapsed + 1e-9 do
				state.walkSteps += 1
				local step = walk.msPerS * WALK_STEP
				if math.abs(state.walkTarget - state.walkMs) <= step then
					state.walkMs = state.walkTarget
					state.walkTarget = state.walkRng:range(walk.minMs, walk.maxMs)
				else
					state.walkMs += if state.walkTarget > state.walkMs then step else -step
				end
			end
			ms = state.walkMs
		end
		local spike = settings.spike
		if spike and elapsed % spike.everyS < spike.durationS then
			ms += spike.extraMs
		end
		return ms / 1000
	end

	local function send(state: any, direction: any, unreliable: boolean, deliver: () -> ())
		if state.left then
			return
		end
		local rng: any = direction.rng
		local lost = rng:chance(state.settings.loss)
		local half = state.settings.jitter / 2000
		local rtt = roundTrip(state)
		local at = clock.Now + math.max(rtt / 2 + rng:range(-half, half), SHORTEST)
		if unreliable then
			if lost then
				return
			end
			-- Later packets can't overtake by more than the jitter
			at = math.max(at, direction.lastUnreliable - half)
			direction.lastUnreliable = math.max(direction.lastUnreliable, at)
		else
			if lost then
				at += rtt
			end
			at = math.max(at, direction.lastReliable)
			direction.lastReliable = at
		end
		clock:schedule(at, function()
			if not state.left then
				deliver()
			end
		end)
	end

	local function toClient(player: any, name: string, record: any, ...: any)
		local state = byName[player.Name]
		if not state or state.player ~= player then
			error("FireClient needs a player from this network first", 0)
		end
		local packed = pack(...)
		send(state, state.down, record.unreliable, function()
			state.remote(name).OnClientEvent:Fire(table.unpack(packed, 1, packed.n))
		end)
	end

	for index, given in players do
		local settings = settingsFor(given)
		local name = given.name
		if byName[name] then
			error(`two players are called "{name}"`, 0)
		end
		local walk = settings.walk
		local walkRng = Rng.stream(seed, `{name}/walk`)
		local state: any = {
			settings = settings,
			left = false,
			up = { rng = Rng.stream(seed, `{name}/up`), lastReliable = 0, lastUnreliable = 0 },
			down = { rng = Rng.stream(seed, `{name}/down`), lastReliable = 0, lastUnreliable = 0 },
			walkRng = walkRng,
			walkSteps = 0,
			walkMs = if walk then (walk.minMs + walk.maxMs) / 2 else 0,
			walkTarget = if walk then walkRng:range(walk.minMs, walk.maxMs) else 0,
			remotes = {},
		}
		function state.remote(remoteName: string): any
			local remote = state.remotes[remoteName]
			if not remote then
				local record = remoteRecord(remoteName)
				remote = { OnClientEvent = Signal.new(clock) }
				function remote.FireServer(_: any, ...: any)
					local packed = pack(...)
					send(state, state.up, record.unreliable, function()
						record.onServer:Fire(state.player, table.unpack(packed, 1, packed.n))
					end)
				end
				state.remotes[remoteName] = remote
			end
			return remote
		end
		state.player = FakeInstance.new("Player", {
			Name = name,
			UserId = index,
			remote = function(_: any, remoteName: string)
				return state.remote(remoteName)
			end,
			leave = function()
				state.left = true
			end,
		})
		byName[name] = state
		table.insert(ordered, state)
	end

	local net = {}

	function net.player(_: any, name: string): any
		local state = byName[name]
		if not state then
			error(`this network has no player called "{name}"`, 0)
		end
		return state.player
	end

	function net.server(_: any, name: string, options: { unreliable: boolean? }?): any
		local record = remoteRecord(name)
		if options and options.unreliable ~= nil then
			record.unreliable = options.unreliable
		end
		if not record.server then
			record.server = {
				OnServerEvent = record.onServer,
				FireClient = function(_: any, player: any, ...: any)
					toClient(player, name, record, ...)
				end,
				FireAllClients = function(_: any, ...: any)
					for _, state in ordered do
						toClient(state.player, name, record, ...)
					end
				end,
			}
		end
		return record.server
	end

	return net
end

return network
