--!strict
-- proofkit: a pytest-like test suite for any Luau project, run with Lune, with fakes for Roblox code

local runner = require("@self/runner")

return table.freeze({
	VERSION = "0.6.0",
	run = runner.run,
	expect = require("@self/expect"),
	Clock = require("@self/Clock"),
	Signal = require("@self/Signal"),
	FakeInstance = require("@self/FakeInstance"),
	source = require("@self/source"),
	modules = require("@self/modules"),
})
