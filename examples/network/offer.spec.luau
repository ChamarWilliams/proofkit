-- Does a timed confirmation still work on a slow connection?
local expect = require("@luautest").expect
local network = require("@luautest/network")
local Offer = require("./Offer")

local WINDOW = 0.3
local REACTION = 0.2 -- how long the player takes to press confirm after seeing the offer
local MOST_ALLOWED = 0.2

return function(test)
	local function send(t, ping, allowance)
		local net = network.new(t, { { name = "Buyer", ping = ping, jitter = 20, loss = 0.02 } })
		local buyer = net:player("Buyer")
		buyer:remote("Offer").OnClientEvent:Connect(function()
			t.clock.task.wait(REACTION)
			buyer:remote("Confirm"):FireServer()
		end)
		local remotes = { offer = net:server("Offer"), confirm = net:server("Confirm") }
		local offer = Offer.new(t.clock.task, remotes, WINDOW, allowance)
		offer.sendTo(buyer)
		t.clock:advance(2)
		return offer
	end

	test.each("a confirmation counts at {ping} ms", { { ping = 40 }, { ping = 150 } }, function(t, case)
		local allowForPing = function()
			return math.min(case.ping / 1000, MOST_ALLOWED)
		end
		expect(send(t, case.ping, allowForPing).accepted).toBe(1)
	end)

	test("without allowing for ping, a 150 ms player misses out", function(t)
		local nothing = function()
			return 0
		end
		expect(send(t, 150, nothing).expired).toBe(1)
	end)
end
