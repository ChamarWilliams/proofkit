-- The optional fake network, and test.random
local proofkit = require("@proofkit")
local network = require("@proofkit/network")
local fs = require("@lune/fs")
local helpers = require("../helpers")
local expect, FakeInstance = proofkit.expect, proofkit.FakeInstance

local PROFILES = { "stable", "mobile", "spiky", "volatile" }

-- Sends count numbered packets from one player, 10 ms apart, and lists what reached the server and when
local function deliveries(t, profile: string, count: number, unreliable: boolean, others: number?): { any }
	local players = { { name = "A", profile = profile } }
	for index = 1, others or 0 do
		table.insert(players, 1, { name = `other{index}`, profile = profile })
	end
	local net = network.new(t, players)
	local log = {}
	net:server("Ping", { unreliable = unreliable }).OnServerEvent:Connect(function(_, number)
		table.insert(log, { number = number, at = t.clock.Now })
	end)
	local remote = net:player("A"):remote("Ping")
	for number = 1, count do
		remote:FireServer(number)
		t.clock:advance(0.01)
	end
	t.clock:advance(30)
	return log
end

return function(test)
	test.each("{value}: the same seed gives the same delivery log", PROFILES, function(t, profile)
		local first = deliveries(t, profile, 1000, true)
		t.clock.Now = 100
		expect(deliveries(t, profile, 1000, true)).toEqual(first)
	end)

	test.each("{value}: reliable packets all arrive, in order", PROFILES, function(t, profile)
		local log = deliveries(t, profile, 2000, false)
		expect(#log).toBe(2000)
		for index, item in log do
			if item.number ~= index then
				expect(item.number).toBe(index)
			end
		end
	end)

	test("another player changes nobody else's packets", function(t)
		local alone = deliveries(t, "volatile", 300, true)
		t.clock.Now = 100
		expect(deliveries(t, "volatile", 300, true, 3)).toEqual(alone)
	end)

	test.each("{value}: measured loss is close to the setting", PROFILES, { timeout = 30 }, function(t, profile)
		local settings = { stable = 0, mobile = 0.04, spiky = 0.01, volatile = 0.025 }
		local log = deliveries(t, profile, 20000, true)
		expect(1 - #log / 20000).toBeNear(settings[profile], 0.01)
	end)

	-- Worked out from the published algorithms by another program, so every system must agree
	test("a seed gives the same numbers everywhere", function(t)
		local random = require("../../src/random").new(42)
		local drawn = {}
		for _ = 1, 6 do
			table.insert(drawn, random:int(1, 1000))
		end
		expect(drawn).toEqual({ 435, 171, 562, 945, 603, 982 })
		expect(require("../../src/rng").hash("proofkit")).toBe(3727832363)
	end)

	test("values are copied when sent, and instances are not", function(t)
		local net = network.new(t, { { name = "A", ping = 100 } })
		local part = FakeInstance.new("Part")
		local sent = { hits = 1, part = part, run = function() end }
		sent.self = setmetatable({}, { __index = function() end })
		local got, from, extra
		net:server("Hit").OnServerEvent:Connect(function(player, data, nothing, last)
			from, got, extra = player, data, { nothing, last }
		end)
		net:player("A"):remote("Hit"):FireServer(sent, nil, 3)
		sent.hits = 2
		t.clock:advance(1)
		expect(from).toBe(net:player("A"))
		expect(got.hits).toBe(1)
		expect(got.part).toBe(part)
		expect(got.run).toBeNil()
		expect(getmetatable(got.self)).toBeNil()
		expect(extra[2]).toBe(3)
	end)

	test("server to player, and leaving drops what is in flight", function(t)
		local net = network.new(t, { { name = "A", ping = 100 }, { name = "B", ping = 100 } })
		local heard = {}
		for _, name in { "A", "B" } do
			net:player(name):remote("Say").OnClientEvent:Connect(function(word)
				table.insert(heard, `{name} {word}`)
			end)
		end
		net:server("Say"):FireAllClients("all")
		net:server("Say"):FireClient(net:player("B"), "one")
		t.clock:advance(0.049)
		expect(#heard).toBe(0)
		t.clock:advance(0.002)
		expect(heard).toEqual({ "A all", "B all", "B one" })
		net:server("Say"):FireAllClients("late")
		net:player("A"):leave()
		t.clock:advance(1)
		expect(#heard).toBe(4)
		expect(heard[4]).toBe("B late")
	end)

	test("bad settings are explained", function(t)
		expect(function()
			network.new(t, { { name = "A", profile = "slow" } })
		end).toError('unknown profile "slow"')
		expect(function()
			network.new(t, { { name = "A", pnig = 3 } })
		end).toError('unknown setting "pnig"')
		expect(function()
			network.new(t, { { name = "A", loss = 2 } })
		end).toError("bad loss")
	end)

	test("random failures replay from the printed seed", function()
		local project = helpers.project("random", {
			["r.spec.luau"] = [[
local expect = require("@proofkit").expect
return function(test)
	test.fixture("box", function()
		return {}
	end)
	test.random("small numbers only", { runs = 200 }, function(t, random)
		expect(t.box.used).toBeNil()
		t.box.used = true
		local n = random:int(1, 100)
		print("drew", n)
		expect(n).toBeAtMost(95)
	end)
	test.random("anything goes", function(t, random)
		random:any()
		random:text(5)
		random:mutate({ a = 1, b = 2 })
		random:hostileNumber()
	end)
end
]],
		})
		local code, first = helpers.run(project)
		expect(code).toBe(1)
		expect(first).toContain("1 passed, 1 failed")
		local run, seed = string.match(first, "on run (%d+) of 200, seed (%d+)")
		expect(run).never.toBeNil()
		local _, again = helpers.run(project, "--isolate", "--seed", seed :: string)
		expect(again).toContain(`on run {run} of 200, seed {seed}`)
		local function draws(output: string): string
			return string.match(output, "(.-)  FAIL") :: string
		end
		expect(draws(again)).toContain(draws(first))
	end)

	test("the three examples pass", function()
		local code, output = helpers.lune(".", "test", "--", "examples", "-v")
		expect(output).toContain("13 passed, 0 failed")
		expect(code).toBe(0)
	end)

	test("only a spec that asks for the network loads it", function()
		local project = helpers.project("no-network", {
			["a.spec.luau"] = [[
local proofkit = require("@proofkit")
return function(test)
	test.random("core works", { runs = 3 }, function(t)
		t.clock:advance(1)
	end)
end
]],
		})
		-- With the module gone, anything that loaded it would fail
		fs.removeFile(`{project}/tools/proofkit/src/network.luau`)
		for _, flags in { "-v", "--isolate" } do
			local code, output = helpers.run(project, flags)
			expect(output).toContain("1 passed, 0 failed")
			expect(code).toBe(0)
		end
		fs.writeFile(`{project}/tests/b.spec.luau`, 'require("@proofkit/network")\nreturn function() end')
		local code, output = helpers.run(project)
		expect(code).toBe(1)
		expect(output).toContain("b (could not load)")
	end)
end
