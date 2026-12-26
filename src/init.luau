--!strict
-- luautest: a pytest-like test runner for Luau, run with Lune, plus fakes for testing Roblox game code

local runner = require("@self/runner")

return table.freeze({
	VERSION = "0.5.0",
	run = runner.run,
	expect = require("@self/expect"),
	Clock = require("@self/Clock"),
	Signal = require("@self/Signal"),
	FakeInstance = require("@self/FakeInstance"),
	source = require("@self/source"),
	modules = require("@self/modules"),
})
