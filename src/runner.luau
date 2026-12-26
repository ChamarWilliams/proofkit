--!strict
-- Finds every *.spec.luau under a folder and runs the tests it declares

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local SKIP = "luautest.skip: "
local USAGE = "usage: [folder] [-k words] [-v]   (folder defaults to tests)"

local runner = {}

export type Options = { folder: string, filter: string?, verbose: boolean }

function runner.parse(args: { string }): (Options?, string?)
	local options: Options = { folder = "tests", filter = nil, verbose = false }
	local index = 1
	while index <= #args do
		local argument = args[index]
		if argument == "--" then
			-- Lune passes the separator through
		elseif argument == "-k" then
			index += 1
			if not args[index] then
				return nil, "-k needs the words to look for"
			end
			options.filter = string.lower(args[index])
		elseif argument == "-v" then
			options.verbose = true
		elseif string.sub(argument, 1, 1) == "-" then
			return nil, `unknown option {argument}`
		else
			options.folder = (string.gsub(argument, "[/\\]+$", ""))
		end
		index += 1
	end
	return options, nil
end

local function findSpecs(folder: string, found: { string })
	for _, name in fs.readDir(folder) do
		local path = `{folder}/{name}`
		if fs.isDir(path) then
			findSpecs(path, found)
		elseif string.sub(name, -10) == ".spec.luau" then
			table.insert(found, path)
		end
	end
end

-- Call inside a test to mark it skipped
function runner.skip(reason: string)
	error(SKIP .. reason, 0)
end

-- Runs the tests and returns the exit code: 0 all passed, 1 failures, 2 nothing ran
function runner.run(args: { string }?): number
	local options, problem = runner.parse(args or process.args)
	if not options then
		print(`{problem}\n{USAGE}`)
		return 2
	end
	if not fs.isDir(options.folder) then
		print(`There is no folder called "{options.folder}" here.\n{USAGE}`)
		return 2
	end

	local files: { string } = {}
	findSpecs(options.folder, files)
	table.sort(files)

	local passed, skipped = 0, 0
	local failures: { { Name: string, Message: string } } = {}
	local startedAt = os.clock()

	local function runTest(name: string, body: (any) -> ())
		local ok, message = xpcall(body, function(err)
			return tostring(err)
		end, runner.skip)
		if ok then
			passed += 1
			if options.verbose then
				print(`  PASS {name}`)
			end
			return
		end
		local text = tostring(message)
		if string.sub(text, 1, #SKIP) == SKIP then
			skipped += 1
			print(`  SKIP {name}: {string.sub(text, #SKIP + 1)}`)
		else
			table.insert(failures, { Name = name, Message = text })
			print(`  FAIL {name}`)
		end
	end

	for _, path in files do
		local suite = string.sub(path, #options.folder + 2, -11)
		suite = (string.gsub(suite, "^specs/", ""))
		local before = passed + skipped + #failures
		local function test(name: string, body: (any) -> ())
			local fullName = `{suite} > {name}`
			if options.filter and not string.find(string.lower(fullName), options.filter, 1, true) then
				return
			end
			runTest(fullName, body)
		end

		-- The chunk is named after its file, so require("./helper") inside a spec resolves from the spec
		local ok, err = pcall(function()
			local chunk = luau.load(fs.readFile(path), {
				debugName = "@" .. string.sub(path, 1, -6),
				injectGlobals = true,
			}) :: any
			chunk()(test)
		end)
		if not ok then
			table.insert(failures, { Name = `{suite} (could not load)`, Message = tostring(err) })
		end
		local count = passed + skipped + #failures - before
		if count > 0 then
			print(`{path}: {count} run`)
		end
	end

	for _, failure in failures do
		print(`\nFAILED {failure.Name}\n    {failure.Message}`)
	end
	local skippedText = if skipped > 0 then `, {skipped} skipped` else ""
	print(`\n{passed} passed, {#failures} failed{skippedText} in {string.format("%.2f", os.clock() - startedAt)}s`)

	if passed + skipped + #failures == 0 then
		print("No tests matched.")
		return 2
	end
	return if #failures > 0 then 1 else 0
end

return runner
