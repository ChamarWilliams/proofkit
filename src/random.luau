--!strict
-- What a test.random body draws from: ordinary values, and the awkward ones that tend to break code

local rng = require("./rng")

local DEFAULT_LIMIT = 1e6
local DEFAULT_LENGTH = 40
local DEFAULT_DEPTH = 3
local MOST_ENTRIES = 5

local AWKWARD_NUMBERS: { number } = {
	0,
	-0,
	0 / 0,
	math.huge,
	-math.huge,
	-1,
	1,
	1 / 3,
	-2.5,
	1e-320,
	2 ^ 24 + 1,
	-(2 ^ 53),
	2 ^ 63,
	1.7976931348623157e308,
}

local AWKWARD_TEXTS: { string } = {
	"",
	"%",
	"%d",
	"\n",
	"\t  ",
	"a\0b",
	"\255\254",
	"é漢字",
	"[",
	"-1",
	"nan",
	"false",
	"__call",
	string.rep("x", 10000),
}

local function noop() end

local random = {}

function random.new(seed: number): any
	local stream = rng.stream(seed, "values")
	local api = {}

	local function bytes(length: number): string
		local parts = table.create(length, "")
		for index = 1, length do
			parts[index] = string.char(stream:int(0, 255))
		end
		return table.concat(parts)
	end

	function api.int(_: any, min: number, max: number): number
		return stream:int(min, max)
	end

	function api.number(_: any, min: number?, max: number?): number
		return stream:range(min or -DEFAULT_LIMIT, max or DEFAULT_LIMIT)
	end

	function api.chance(_: any, probability: number): boolean
		return stream:chance(probability)
	end

	function api.pick(_: any, items: { any }): any
		return stream:pick(items)
	end

	function api.text(_: any, maxLength: number?): string
		-- A caller who sets a length gets no surprises longer than it
		if not maxLength and stream:chance(0.5) then
			return stream:pick(AWKWARD_TEXTS)
		end
		return bytes(stream:int(0, maxLength or DEFAULT_LENGTH))
	end

	function api.hostileNumber(_: any): number
		if stream:chance(0.5) then
			return stream:pick(AWKWARD_NUMBERS)
		end
		return api.number(nil)
	end

	local anyValue: (depth: number) -> any

	-- Half the tables are lists, sometimes with a hole, and half are keyed by text or numbers
	local function anyTable(depth: number): { [any]: any }
		local result: { [any]: any } = {}
		local isList = stream:chance(0.5)
		for index = 1, stream:int(0, MOST_ENTRIES) do
			local key: any = index
			if not isList then
				key = if stream:chance(0.75) then api.text(nil) else api.hostileNumber(nil)
			elseif stream:chance(0.1) then
				key = index + MOST_ENTRIES
			end
			-- NaN can't be a key
			if key == key then
				result[key] = anyValue(depth - 1)
			end
		end
		return result
	end

	local makers: { (depth: number) -> any } = {
		function()
			return nil
		end,
		function()
			return stream:chance(0.5)
		end,
		function()
			return api.hostileNumber(nil)
		end,
		function()
			return api.text(nil)
		end,
		function()
			return noop
		end,
		-- Last, so that leaving it out stops the nesting
		anyTable,
	}

	function anyValue(depth: number): any
		local kinds = if depth > 0 then #makers else #makers - 1
		return makers[stream:int(1, kinds)](depth)
	end

	function api.any(_: any, depth: number?): any
		return anyValue(depth or DEFAULT_DEPTH)
	end

	function api.mutate(_: any, valid: { [any]: any }): { [any]: any }
		local result = table.clone(valid)
		-- Sorted, because the order pairs gives is not part of the seed
		local fields: { any } = {}
		for field in next, result do
			table.insert(fields, field)
		end
		table.sort(fields, function(left, right)
			if type(left) == type(right) then
				return tostring(left) < tostring(right)
			end
			return type(left) < type(right)
		end)

		local change = if #fields == 0 then "add" else stream:pick({ "remove", "replace", "add" })
		if change == "add" then
			result[`extra{stream:int(1, 9999)}`] = anyValue(1)
		else
			local field = stream:pick(fields)
			local replacement = nil
			if change == "replace" then
				-- A replacement equal to the old value would damage nothing
				repeat
					replacement = anyValue(1)
				until replacement ~= result[field]
			end
			result[field] = replacement
		end
		return result
	end

	return api
end

return random
