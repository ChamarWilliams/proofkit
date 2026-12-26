-- Loads real game code from your project with stand-ins for the Roblox parts a test controls
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local source = {}

-- Answers any index or call with itself, for things a test doesn't care about
local anything: any
anything = setmetatable({}, {
	__index = function()
		return anything
	end,
	__call = function()
		return anything
	end,
})
source.anything = anything

function source.read(path: string): string
	return (string.gsub(fs.readFile(path), "\r\n", "\n"))
end

function source.run(code: string, name: string, stubs: { [string]: any }): any
	local environment = table.clone(stubs)
	environment.typeof = environment.typeof or typeof
	environment.print = environment.print or function() end
	environment.warn = environment.warn or function() end
	return (luau.load(code, { debugName = name, environment = environment, injectGlobals = true }) :: any)()
end

-- The text of every script in a folder
function source.readAll(folder: string): string
	local texts = {}
	for _, name in fs.readDir(folder) do
		table.insert(texts, source.read(`{folder}/{name}`))
	end
	return table.concat(texts, "\n")
end

-- Runs a whole module file
function source.module(path: string, stubs: { [string]: any }): any
	return source.run(source.read(path), path, stubs)
end

-- Returns the text from one exact piece of code up to another
function source.between(path: string, first: string, last: string): string
	local code = source.read(path)
	local start = string.find(code, first, 1, true)
	assert(start, `{path} no longer contains "{first}". Update the test.`)
	local finish = string.find(code, last, start, true)
	assert(finish, `{path} no longer contains "{last}". Update the test.`)
	return string.sub(code, start, finish - 1)
end

-- Returns one function's text, such as "Makashi.RequestLight", using its indentation to find the end
function source.functionText(path: string, name: string): string
	local code = "\n" .. source.read(path)
	local escaped = string.gsub(name, "%p", "%%%0")
	local start, _, indent = string.find(code, "\n(\t*)[local ]*function " .. escaped .. "%(")
	assert(start, `{path} no longer has a function called {name}. Update the test.`)
	local _, finish = string.find(code, "\n" .. indent .. "end\n", start, true)
	assert(finish, `Could not find the end of {name} in {path}`)
	return string.sub(code, start + 1, finish)
end

-- Gives every name the code uses, and the test didn't stub, a harmless stand-in
function source.fillGaps(code: string, stubs: { [string]: any })
	local builtIns = {
		math = math,
		string = string,
		table = table,
		os = os,
		coroutine = coroutine,
		type = type,
		typeof = typeof,
		next = next,
		pcall = pcall,
		pairs = pairs,
		ipairs = ipairs,
		tostring = tostring,
		tonumber = tonumber,
		error = error,
		assert = assert,
		select = select,
		unpack = table.unpack,
	}
	for word in string.gmatch(code, "[%a_][%w_]*") do
		if stubs[word] == nil then
			stubs[word] = if builtIns[word] ~= nil then builtIns[word] else anything
		end
	end
end

return source
