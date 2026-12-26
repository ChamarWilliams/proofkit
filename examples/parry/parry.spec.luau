-- Does a parry still work on a slow connection?
local expect = require("@luautest").expect
local Parry = require("./Parry")

local WINDUP = 0.3
local REACTION = 0.2 -- how long the defender takes to press parry after seeing the swing
local MOST_ALLOWED = 0.2

return function(test)
	local function swing(t, ping, allowance)
		local net = t.network({ { name = "Defender", ping = ping, jitter = 20, loss = 0.02 } })
		local defender = net:player("Defender")
		defender:remote("Swing").OnClientEvent:Connect(function()
			t.clock.task.wait(REACTION)
			defender:remote("Parry"):FireServer()
		end)
		local remotes = { swing = net:server("Swing"), parry = net:server("Parry") }
		local parry = Parry.new(t.clock.task, remotes, WINDUP, allowance)
		parry.swingAt(defender)
		t.clock:advance(2)
		return parry
	end

	test.each("a parry works at {ping} ms", { { ping = 40 }, { ping = 150 } }, function(t, case)
		local allowForPing = function()
			return math.min(case.ping / 1000, MOST_ALLOWED)
		end
		expect(swing(t, case.ping, allowForPing).parries).toBe(1)
	end)

	test("without allowing for ping, a 150 ms player is hit", function(t)
		local nothing = function()
			return 0
		end
		expect(swing(t, 150, nothing).hits).toBe(1)
	end)
end
