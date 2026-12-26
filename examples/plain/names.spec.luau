-- The basics: no Roblox, no setup
local expect = require("@proofkit").expect
local Names = require("./Names")

return function(test)
	test("spaces and punctuation become single dashes", function()
		expect(Names.slug("Hello,  World!")).toBe("hello-world")
	end)

	test.each("{value} is already a file name", { "a", "report-2", "x-y-z" }, function(_, name)
		expect(Names.slug(name)).toBe(name)
	end)

	test("a number is not a title", function()
		expect(function()
			Names.slug(5)
		end).toError("must be text")
	end)
end
