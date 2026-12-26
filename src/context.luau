--!strict
-- The t each test is given: skip, cleanup, a fake clock and the fixtures it asks for by name

local Clock = require("./Clock")
local network = require("./network")
local skip = require("./skip")

local context = {}

-- Built in; a new one for every test that asks
local BUILT_IN: { [string]: any } = {
	clock = function()
		return Clock.new()
	end,
	network = function(t, seed: number, used: { network: boolean })
		return function(players: { any })
			used.network = true
			return network.new(t.clock, seed, players)
		end
	end,
} :: any

function context.new(suite: any, cleanups: { () -> () }, seed: number, used: { network: boolean }): any
	local built: { [string]: { ok: boolean, value: any } } = {}
	local building: { string } = {}

	local function known(): string
		local names: { string } = {}
		for _, source in { BUILT_IN, suite.sharedFixtures, suite.fixtures } do
			for name in source do
				if not table.find(names, name) then
					table.insert(names, name)
				end
			end
		end
		table.sort(names)
		return table.concat(names, ", ")
	end

	local function resolve(t: any, name: any): any
		local done = built[name]
		if not done then
			local build: any = suite.fixtures[name] or suite.sharedFixtures[name] or BUILT_IN[name]
			if not build then
				error(`t has no "{name}". Known fixtures: {known()}`, 0)
			end
			if table.find(building, name) then
				error(`fixtures need each other in a circle: {table.concat(building, " > ")} > {name}`, 0)
			end
			table.insert(building, name)
			-- Luau can't yield inside __index, so a fixture can't wait
			local ok, value = pcall(build, t, seed, used)
			table.remove(building)
			done = { ok = ok, value = value }
			built[name] = done
		end
		if not done.ok then
			error(done.value, 0)
		end
		return done.value
	end

	return setmetatable({
		cleanup = function(fn: () -> ())
			table.insert(cleanups, fn)
		end,
		skip = skip.raise,
	}, {
		__index = resolve,
		__call = function(_, reason: string?)
			skip.raise(reason)
		end,
	})
end

return context
