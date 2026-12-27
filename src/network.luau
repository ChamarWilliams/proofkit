--!strict
-- Optional, for multiplayer code: require("@proofkit/network"). A pretend server and players whose messages
-- take time to arrive on the test's fake clock

local FakeInstance = require("./FakeInstance")
local Signal = require("./Signal")
local rng = require("./rng")

-- ping and jitter are round trip milliseconds. A spike adds lag for a while at the start of every period;
-- a wander replaces ping with a line drawn between random points, one every everyS seconds
local PROFILES: { [string]: any } = {
	stable = { ping = 50, jitter = 6, loss = 0 },
	mobile = { ping = 180, jitter = 60, loss = 0.04 },
	spiky = { ping = 70, jitter = 16, loss = 0.01, spike = { everyS = 15, lastsS = 0.75, addsMs = 600 } },
	volatile = { jitter = 30, loss = 0.025, wander = { lowMs = 90, highMs = 350, everyS = 2 } },
}

local LIMITS: { [string]: number } = { ping = math.huge, jitter = math.huge, loss = 1 }

-- Nothing arrives in the same instant it was sent
local SOONEST_S = 0.001

local network = {}

-- What the other side receives: tables copied without metatables, functions left out, instances shared
local function snapshot(value: any, copies: { [any]: any }): any
	local kind = type(value)
	if kind == "function" then
		return nil
	elseif kind ~= "table" then
		return value
	elseif FakeInstance.typeof(value) == "Instance" and type(rawget(value, "Attributes")) == "table" then
		return value
	end
	local made = copies[value]
	if not made then
		made = {}
		copies[value] = made
		for key, item in next, value do
			local newKey = snapshot(key, copies)
			if newKey ~= nil then
				made[newKey] = snapshot(item, copies)
			end
		end
	end
	return made
end

-- Takes the arguments now, so later changes by the sender don't travel
local function seal(...: any): () -> ...any
	local arguments = table.pack(...)
	local copies = {}
	for index = 1, arguments.n do
		arguments[index] = snapshot(arguments[index], copies)
	end
	return function()
		return table.unpack(arguments, 1, arguments.n)
	end
end

local function settingsFor(given: any): any
	if type(given) ~= "table" or type(given.name) ~= "string" then
		error("each player needs a name", 0)
	end
	local settings: any = { ping = 0, jitter = 0, loss = 0 }
	if given.profile ~= nil then
		local profile = PROFILES[given.profile]
		if not profile then
			error(`unknown profile "{given.profile}". Use stable, mobile, spiky or volatile`, 0)
		end
		settings = table.clone(profile)
	end
	for key, value in next, given do
		local limit = LIMITS[key]
		if limit then
			-- Written this way round so that NaN is refused too
			if not (type(value) == "number" and value >= 0 and value <= limit) then
				error(`player "{given.name}" has a bad {key}: {tostring(value)}`, 0)
			end
			settings[key] = value
		elseif key ~= "name" and key ~= "profile" then
			error(`player "{given.name}" has an unknown setting "{key}"`, 0)
		end
	end
	-- A ping the test chose stays put
	if given.ping ~= nil then
		settings.wander = nil
	end
	return settings
end

-- One player's round trip in seconds, as a function of the time since the network was made.
-- It depends only on that time, never on how many messages were sent before
local function latencyOf(settings: any, points: any): (elapsed: number) -> number
	local wander, spike = settings.wander, settings.spike
	local drawn: { number } = {}

	local function point(index: number): number
		while #drawn < index do
			table.insert(drawn, points:range(wander.lowMs, wander.highMs))
		end
		return drawn[index]
	end

	return function(elapsed: number): number
		local ms = settings.ping
		if wander then
			local position = elapsed / wander.everyS
			local before = math.floor(position)
			local from, to = point(before + 1), point(before + 2)
			ms = from + (to - from) * (position - before)
		end
		if spike and elapsed % spike.everyS < spike.lastsS then
			ms += spike.addsMs
		end
		return ms / 1000
	end
end

-- One direction of one player's connection
local function newLink(connection: any, stream: any): any
	local orderedUntil = 0
	local link = {}

	function link.carry(reliable: boolean, arrive: () -> ())
		if connection.gone then
			return
		end
		local settings, clock = connection.settings, connection.clock
		-- Both are drawn for every message, so one message's fate never shifts the next one's numbers
		local dropped = stream:chance(settings.loss)
		local wobble = (stream:float() + stream:float() - 1) * settings.jitter / 2000
		if dropped and not reliable then
			return
		end
		local roundTrip = connection.latency(clock.Now - connection.since)
		local due = clock.Now + math.max(roundTrip / 2 + wobble, SOONEST_S)
		if reliable then
			-- A dropped message is sent again, and nothing may pass the one ahead of it
			if dropped then
				due += roundTrip
			end
			due = math.max(due, orderedUntil)
			orderedUntil = due
		end
		clock:schedule(due, function()
			if not connection.gone then
				arrive()
			end
		end)
	end

	return link
end

function network.new(t: any, players: { any }): any
	local run = type(t) == "table" and rawget(t, "_run")
	if not run then
		error("network.new needs the test's t first: network.new(t, players)", 2)
	end
	-- A failing test then prints the seed to replay it with
	run.used = true
	local clock = t.clock
	local since = clock.Now

	local channels: { [string]: any } = {}
	local connections: { [string]: any } = {}
	local joined: { any } = {}

	-- A remote's name, as both sides share it
	local function channel(name: string): any
		local found = channels[name]
		if not found then
			found = { reliable = true, received = Signal.new(clock), endpoint = nil :: any }
			channels[name] = found
		end
		return found
	end

	local function connect(given: any, userId: number)
		local settings = settingsFor(given)
		local name: string = given.name
		if connections[name] then
			error(`two players are called "{name}"`, 0)
		end
		local connection: any = { settings = settings, clock = clock, since = since, gone = false }
		connection.latency = latencyOf(settings, rng.stream(run.seed, `wander {name}`))
		connection.toServer = newLink(connection, rng.stream(run.seed, `to server {name}`))
		connection.toPlayer = newLink(connection, rng.stream(run.seed, `to player {name}`))

		local ends: { [string]: any } = {}
		function connection.endOf(remoteName: string): any
			local found = ends[remoteName]
			if not found then
				local shared = channel(remoteName)
				found = { OnClientEvent = Signal.new(clock) }
				function found.FireServer(_: any, ...: any)
					local open = seal(...)
					connection.toServer.carry(shared.reliable, function()
						shared.received:Fire(connection.player, open())
					end)
				end
				ends[remoteName] = found
			end
			return found
		end

		connection.player = FakeInstance.new("Player", {
			Name = name,
			UserId = userId,
			remote = function(_: any, remoteName: string)
				return connection.endOf(remoteName)
			end,
			leave = function()
				connection.gone = true
			end,
		})
		connections[name] = connection
		table.insert(joined, connection)
	end

	for index, given in players do
		connect(given, index)
	end

	local function sendTo(connection: any, remoteName: string, ...: any)
		local open = seal(...)
		connection.toPlayer.carry(channel(remoteName).reliable, function()
			connection.endOf(remoteName).OnClientEvent:Fire(open())
		end)
	end

	local net = {}

	function net.player(_: any, name: string): any
		local connection = connections[name]
		if not connection then
			error(`this network has no player called "{name}"`, 0)
		end
		return connection.player
	end

	function net.server(_: any, name: string, options: { unreliable: boolean? }?): any
		local shared = channel(name)
		if options and options.unreliable ~= nil then
			shared.reliable = not options.unreliable
		end
		if not shared.endpoint then
			shared.endpoint = {
				OnServerEvent = shared.received,
				FireClient = function(_: any, player: any, ...: any)
					local connection = connections[player.Name]
					if not connection or connection.player ~= player then
						error("FireClient needs a player from this network first", 0)
					end
					sendTo(connection, name, ...)
				end,
				FireAllClients = function(_: any, ...: any)
					for _, connection in joined do
						sendTo(connection, name, ...)
					end
				end,
			}
		end
		return shared.endpoint
	end

	return net
end

return network
