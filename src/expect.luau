--!strict
-- Checks used inside tests; each one errors with where it was, what it got and what it wanted

local skip = require("./skip")
local stack = require("./stack")

local MAX_DIFFERENCES = 5

-- Messages raised here, so the runner knows they need no stack
local raised: { [string]: boolean } = {}

local function show(value: any): string
	if type(value) == "string" then
		return `"{value}"`
	end
	if type(value) ~= "table" then
		return tostring(value)
	end
	local parts = {}
	for key, item in next, value do
		table.insert(parts, `{tostring(key)}={if type(item) == "table" then "{...}" else tostring(item)}`)
	end
	table.sort(parts)
	return "{" .. table.concat(parts, ", ") .. "}"
end

local function child(path: string, key: any): string
	if type(key) == "string" and string.match(key, "^[%a_][%w_]*$") then
		return `{path}.{key}`
	end
	return `{path}[{if type(key) == "string" then `"{key}"` else tostring(key)}]`
end

local function sortedKeys(left: any, right: any): { any }
	local keys = {}
	for key in next, left do
		table.insert(keys, key)
	end
	for key in next, right do
		if rawget(left, key) == nil then
			table.insert(keys, key)
		end
	end
	table.sort(keys, function(a, b)
		if type(a) == "number" and type(b) == "number" then
			return a < b
		end
		return type(a) .. tostring(a) < type(b) .. tostring(b)
	end)
	return keys
end

-- Collects one line per difference. seen stops tables that contain themselves from looping
local function compare(actual: any, wanted: any, path: string, found: { string }, seen: { [any]: { [any]: boolean } })
	if actual == wanted or #found > MAX_DIFFERENCES then
		return
	end
	if type(actual) ~= "table" or type(wanted) ~= "table" then
		table.insert(found, `{path}: expected {show(wanted)}, got {show(actual)}`)
		return
	end
	seen[actual] = seen[actual] or {}
	if seen[actual][wanted] then
		return
	end
	seen[actual][wanted] = true
	for _, key in sortedKeys(actual, wanted) do
		compare(actual[key], wanted[key], child(path, key), found, seen)
	end
end

local function fail(message: string)
	local where = stack.caller()
	local text = if where then `{where}: {message}` else message
	raised[text] = true
	error(text, 0)
end

local function checks(actual: any, negated: boolean): any
	local never = if negated then "never " else ""

	local function check(condition: boolean, wanted: string)
		if condition == negated then
			fail(`expected {never}{wanted}, got {show(actual)}`)
		end
	end

	-- A value of the wrong type is a mistake in the test, so it fails with or without never
	local function need(kind: string, matcher: string)
		if type(actual) ~= kind then
			fail(`{matcher} needs a {kind}, got {show(actual)}`)
		end
	end

	return {
		toBe = function(wanted: any)
			check(actual == wanted, show(wanted))
		end,
		toEqual = function(wanted: any)
			local found: { string } = {}
			compare(actual, wanted, "", found, {})
			local same = #found == 0
			if same ~= negated then
				return
			end
			local message = `expected {never}{show(wanted)}, got {show(actual)}`
			if not same and type(actual) == "table" and type(wanted) == "table" then
				for index = 1, math.min(#found, MAX_DIFFERENCES) do
					message ..= `\n      {found[index]}`
				end
				if #found > MAX_DIFFERENCES then
					message ..= "\n      and more"
				end
			end
			fail(message)
		end,
		toBeTruthy = function()
			check(not not actual, "a truthy value")
		end,
		toBeFalsy = function()
			check(not actual, "nil or false")
		end,
		toBeNil = function()
			check(actual == nil, "nil")
		end,
		toBeAtMost = function(limit: number)
			need("number", "toBeAtMost")
			check(actual <= limit, `at most {limit}`)
		end,
		toBeAtLeast = function(limit: number)
			need("number", "toBeAtLeast")
			check(actual >= limit, `at least {limit}`)
		end,
		toBeNear = function(wanted: number, tolerance: number)
			need("number", "toBeNear")
			check(math.abs(actual - wanted) <= tolerance, `{wanted} within {tolerance}`)
		end,
		toContain = function(text: string)
			need("string", "toContain")
			check(string.find(actual, text, 1, true) ~= nil, `text containing "{text}"`)
		end,
		toError = function(text: string?)
			need("function", "toError")
			local ok, problem = pcall(actual)
			if not ok and skip.reason(problem) then
				error(problem, 0)
			end
			local matched = not ok and (text == nil or string.find(tostring(problem), text, 1, true) ~= nil)
			if matched == negated then
				local wanted = if text then `an error containing "{text}"` else "an error"
				local got = if ok then "no error" else `the error "{tostring(problem)}"`
				fail(`expected {never}{wanted}, got {got}`)
			end
		end,
	}
end

local expect = {}

function expect.isFailure(message: string): boolean
	return raised[message] == true
end

return setmetatable(expect, {
	__call = function(_, actual: any)
		local result = checks(actual, false)
		result.never = checks(actual, true)
		return result
	end,
})
