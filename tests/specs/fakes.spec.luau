local proofkit = require("@proofkit")
local expect, Clock, Signal, FakeInstance = proofkit.expect, proofkit.Clock, proofkit.Signal, proofkit.FakeInstance

return function(test)
	test("the clock runs delayed work in time order", function()
		local clock = Clock.new()
		local order = {}
		clock.task.delay(2, function()
			table.insert(order, "late")
		end)
		clock.task.spawn(function()
			clock.task.wait(1)
			table.insert(order, "early")
		end)
		clock:advance(0.5)
		expect(order).toEqual({})
		clock:advance(2)
		expect(order).toEqual({ "early", "late" })
	end)

	test("cancelled work never runs", function()
		local clock, ran = Clock.new(), false
		local thread = clock.task.delay(1, function()
			ran = true
		end)
		clock.task.cancel(thread)
		clock:advance(2)
		expect(ran).toBe(false)
	end)

	test("a signal counts its live connections", function()
		local signal, heard = Signal.new(), {}
		local connection = signal:Connect(function(word)
			table.insert(heard, word)
		end)
		signal:Fire("a")
		connection.Disconnect()
		signal:Fire("b")
		expect(heard).toEqual({ "a" })
		expect(signal.Count).toBe(0)
	end)

	test("destroying an instance takes its children with it", function()
		FakeInstance.reset()
		local folder = FakeInstance.new("Folder")
		local part = FakeInstance.new("Part", { Name = "Door", Parent = folder })
		expect(folder.Door).toBe(part)
		expect(part:IsA("BasePart")).toBe(true)
		folder:Destroy()
		expect(part.IsDestroyed).toBe(true)
	end)
end
