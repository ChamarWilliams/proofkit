--!strict
-- Finds spec files and runs one, telling a reporter what happens

local fs = require("@lune/fs")
local luau = require("@lune/luau")

local execute = require("./execute")
local stack = require("./stack")
local suiteModule = require("./suite")

export type Options = {
	folder: string,
	filter: string?,
	verbose: boolean,
	timeout: number,
	seed: number?,
	isolate: boolean,
}

export type Reporter = {
	plan: (names: { string }) -> (),
	start: (name: string, limit: number) -> (),
	step: () -> (),
	result: (name: string, outcome: string, message: string?) -> (),
	broken: (name: string, message: string) -> (),
}

local files = {}

function files.find(folder: string, found: { string }?): { string }
	local list = found or {}
	for _, name in fs.readDir(folder) do
		local path = `{folder}/{name}`
		if fs.isDir(path) then
			files.find(path, list)
		elseif string.sub(name, -10) == ".spec.luau" then
			table.insert(list, path)
		end
	end
	if not found then
		table.sort(list)
	end
	return list
end

function files.suiteName(path: string, folder: string): string
	local name = string.sub(path, #folder + 2, -11)
	return (string.gsub(name, "^specs/", ""))
end

function files.run(path: string, options: Options, reporter: Reporter)
	local name = files.suiteName(path, options.folder)
	local suite = suiteModule.new(name, options.filter)

	-- A chunk is named after its file, so require("./helper") inside it resolves from there
	local function load(file: string): any
		local chunk = luau.load(fs.readFile(file), {
			debugName = "@" .. string.sub(file, 1, -6),
			injectGlobals = true,
		}) :: any
		return chunk()
	end

	local ok, problem = pcall(function()
		local shared = `{options.folder}/shared.luau`
		if fs.isFile(shared) then
			suite.declareShared(load(shared))
		end
		load(path)(suite.test)
	end)
	suite.seal()

	local names = {}
	for _, case in suite.cases do
		table.insert(names, case.name)
	end
	reporter.plan(names)

	for _, case in suite.cases do
		local limit = case.timeout or options.timeout
		reporter.start(case.name, limit)
		local outcome, message = execute.case(suite, case, limit, reporter.step, options.seed)
		reporter.result(case.name, outcome, message)
	end
	-- Reported after the tests declared before the error, which still run
	if not ok then
		reporter.broken(`{name} (could not load)`, stack.message(tostring(problem)))
	end
end

return files
