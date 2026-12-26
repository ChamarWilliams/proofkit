--!strict
-- Values for test.random, including the hostile ones a bad caller might send. From Keystone's testkit/Fuzz

local Rng = require("./rng")

local SPECIAL_NUMBERS = { 0, -0, 1, -1, 0.5, 2 ^ 31, -2 ^ 31, 2 ^ 53, 1e308, -1e308, math.huge, -math.huge, 0 / 0 }
local SPECIAL_STRINGS = { "", " ", "%", "%s+", "\0", "🙂", string.rep("A", 10000), "nil", "true", "__index" }

local random = {}

function random.new(seed: number): any
	local rng = Rng.stream(seed, "random")
	local self = {}

	function self.int(_: any, min: number, max: number): number
		return rng:int(min, max)
	end

	function self.number(_: any, min: number?, max: number?): number
		return rng:range(min or -1e6, max or 1e6)
	end

	function self.chance(_: any, probability: number): boolean
		return rng:chance(probability)
	end

	function self.pick(_: any, items: { any }): any
		return rng:pick(items)
	end

	-- Any bytes, or a string known to break things
	function self.text(_: any, maxLength: number?): string
		if maxLength == nil and rng:chance(0.5) then
			return rng:pick(SPECIAL_STRINGS)
		end
		local chars: { string } = {}
		for index = 1, rng:int(0, maxLength or 40) do
			chars[index] = string.char(rng:int(0, 255))
		end
		return table.concat(chars)
	end

	function self.hostileNumber(_: any): number
		if rng:chance(0.4) then
			return rng:pick(SPECIAL_NUMBERS)
		end
		return rng:range(-1e6, 1e6)
	end

	-- Any value at all, nil included, with tables up to depth levels deep
	function self.any(_: any, depth: number?): any
		local remaining = depth or 3
		local kind = rng:int(1, if remaining > 0 then 7 else 5)
		if kind == 1 then
			return nil
		elseif kind == 2 then
			return rng:chance(0.5)
		elseif kind == 3 then
			return self:hostileNumber()
		elseif kind == 4 then
			return self:text()
		elseif kind == 5 then
			return function() end
		elseif kind == 6 then
			local array = {}
			for index = 1, rng:int(0, 6) do
				array[index] = self:any(remaining - 1)
			end
			if rng:chance(0.2) then
				array[rng:int(10, 20)] = true
			end
			return array
		end
		local map = {}
		for _ = 1, rng:int(0, 6) do
			local key: any = if rng:chance(0.7) then self:text() else self:hostileNumber()
			if key == key then
				map[key] = self:any(remaining - 1)
			end
		end
		return map
	end

	-- A damaged copy of a valid table: one field removed or replaced, or an unexpected one added
	function self.mutate(_: any, valid: { [any]: any }): { [any]: any }
		local copy: { [any]: any } = table.clone(valid)
		local keys: { any } = {}
		for key in copy do
			table.insert(keys, key)
		end
		table.sort(keys, function(a, b)
			return type(a) .. tostring(a) < type(b) .. tostring(b)
		end)
		local action = rng:int(1, 3)
		if action == 1 and #keys > 0 then
			copy[rng:pick(keys)] = nil
		elseif action == 2 and #keys > 0 then
			local key = rng:pick(keys)
			copy[key] = self:any(1)
		else
			copy[`unexpected_{rng:int(1, 1000)}`] = self:any(1)
		end
		return copy
	end

	return self
end

return random
