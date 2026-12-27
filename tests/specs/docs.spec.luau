-- Runs the examples in docs/index.html, so the documentation can't drift from the code
local fs = require("@lune/fs")
local expect = require("@proofkit").expect
local helpers = require("../helpers")

local NAMES = [[
local proofkit = require("@proofkit")
local expect, Clock, Signal = proofkit.expect, proofkit.Clock, proofkit.Signal
local FakeInstance, source, modules = proofkit.FakeInstance, proofkit.source, proofkit.modules
local network = require("@proofkit/network")
]]

local ENTITIES = { ["&lt;"] = "<", ["&gt;"] = ">", ["&amp;"] = "&" }

-- The files the page's marked blocks make: data-file, data-spec, data-suite and data-body
local function examples(page: string): ({ [string]: string }, { [string]: string })
	local specs, files = {}, {}
	local number = 0
	for attributes, escaped in string.gmatch(page, "<pre (data%-[^>]+)><code>(.-)</code></pre>") do
		number += 1
		local code = string.gsub(escaped, "&%a+;", ENTITIES) .. "\n"
		local file = string.match(attributes, '^data%-file="(.+)"$')
		local spec = string.match(attributes, '^data%-spec="(.+)"$')
		if file then
			files[file] = code
		elseif spec then
			specs[`{spec}.spec.luau`] = code
		elseif attributes == "data-suite" then
			specs[`reference-{number}.spec.luau`] = `{NAMES}return function(test)\n{code}end\n`
		else
			assert(attributes == "data-body", `unknown kind of example: {attributes}`)
			specs[`reference-{number}.spec.luau`] =
				`{NAMES}return function(test)\ntest("example", function(t)\n{code}end)\nend\n`
		end
	end
	return specs, files
end

return function(test)
	local page = string.gsub(fs.readFile("docs/index.html"), "\r\n", "\n")

	test("every example in the documentation passes", { timeout = 60 }, function()
		local specs, files = examples(page)
		local project = helpers.project("docs", specs)
		for path, code in files do
			local folder = string.match(path, "^(.*)/")
			fs.writeDir(`{project}/{folder}`)
			fs.writeFile(`{project}/{path}`, code)
		end
		local exitCode, output = helpers.run(project)
		expect(output).toContain(" 0 failed")
		expect(exitCode).toBe(0)
	end)

	test("every link inside the page has a target", function()
		local missing = {}
		for anchor in string.gmatch(page, 'href="#([^"]+)"') do
			if not string.find(page, `id="{anchor}"`, 1, true) then
				table.insert(missing, anchor)
			end
		end
		expect(missing).toEqual({})
	end)
end
