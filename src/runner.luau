--!strict
-- Reads the command line, runs every *.spec.luau under a folder and returns the exit code

local fs = require("@lune/fs")
local process = require("@lune/process")

local files = require("./files")
local isolate = require("./isolate")
local report = require("./report")
local skip = require("./skip")

local USAGE =
	"usage: [folder] [-k words] [-v] [--timeout seconds] [--isolate] [--seed n] [--new name]   (folder defaults to tests)"
local DEFAULT_TIMEOUT = 5

local runner = {}

export type Options = files.Options & { childToken: string?, childFile: string?, new: string? }

function runner.parse(args: { string }): (Options?, string?)
	local options: Options = {
		folder = "tests",
		filter = nil,
		verbose = false,
		timeout = DEFAULT_TIMEOUT,
		isolate = false,
	}
	local index = 1
	local function value(): string?
		index += 1
		return args[index]
	end
	while index <= #args do
		local argument = args[index]
		if argument == "-k" then
			local words = value()
			if not words then
				return nil, "-k needs the words to look for"
			end
			options.filter = string.lower(words)
		elseif argument == "-v" then
			options.verbose = true
		elseif argument == "--timeout" then
			local seconds = tonumber(value())
			if not seconds or not (seconds > 0) then
				return nil, "--timeout needs a number of seconds above 0"
			end
			options.timeout = seconds
		elseif argument == "--seed" then
			local seed = tonumber(value())
			if not seed or seed % 1 ~= 0 then
				return nil, "--seed needs a whole number"
			end
			options.seed = seed
		elseif argument == "--new" then
			local name = value()
			if
				not name
				or not string.match(name, "^[%w_%-][%w_%-/]*$")
				or string.match(name, "/$")
				or string.find(name, "//", 1, true)
			then
				return nil, "--new needs a name made of letters, numbers, - or _, such as shop or ui/menu"
			end
			options.new = name
		elseif argument == "--isolate" then
			options.isolate = true
		elseif argument == "--child" then
			-- Used by --isolate to run one file
			options.childToken = value()
			options.childFile = value()
		elseif argument ~= "--" and string.sub(argument, 1, 1) == "-" then
			return nil, `unknown option {argument}`
		elseif argument ~= "--" then -- Lune passes the separator through
			options.folder = (string.gsub(argument, "[/\\]+$", ""))
		end
		index += 1
	end
	return options, nil
end

local STARTER = [[
local expect = require("@proofkit").expect

return function(test)
	test("describe what should happen", function()
		expect(1 + 1).toBe(2)
	end)
end
]]

-- Writes a new spec file to fill in, and never over an existing one
local function create(folder: string, name: string): number
	local path = `{folder}/{name}.spec.luau`
	if fs.isFile(path) then
		print(`{path} already exists`)
		return 2
	end
	fs.writeDir(string.match(path, "^(.*)/") :: string)
	fs.writeFile(path, STARTER)
	print(`created {path}`)
	return 0
end

-- Call inside a test to mark it skipped
runner.skip = skip.raise

-- Runs the tests and returns the exit code: 0 all passed, 1 failures, 2 nothing ran
function runner.run(args: { string }?): number
	local options, problem = runner.parse(args or process.args)
	if not options then
		print(`{problem}\n{USAGE}`)
		return 2
	end
	if options.childFile then
		isolate.child(options.childFile, options)
		return 0
	end
	if options.new then
		return create(options.folder, options.new)
	end
	if not fs.isDir(options.folder) then
		print(`There is no folder called "{options.folder}" here.\n{USAGE}`)
		return 2
	end

	local reporter = report.new(options.verbose)
	for _, path in files.find(options.folder) do
		if options.isolate then
			isolate.run(path, options, reporter)
		else
			files.run(path, options, reporter)
		end
		reporter.fileDone(path)
	end
	return reporter.finish()
end

return runner
