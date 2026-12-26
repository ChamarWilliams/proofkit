--!strict
-- Seeded random numbers (xorshift32), the same on every platform. From Keystone's util/Rng

export type Rng = {
	next: (self: Rng) -> number,
	range: (self: Rng, min: number, max: number) -> number,
	int: (self: Rng, min: number, max: number) -> number,
	chance: (self: Rng, probability: number) -> boolean,
	pick: <T>(self: Rng, items: { T }) -> T,
}

local Rng = {}
Rng.__index = Rng

-- A 32-bit number from any text (FNV-1a), so each test and each stream gets its own seed
function Rng.hash(text: string): number
	local hash = 2166136261
	for index = 1, #text do
		hash = bit32.bxor(hash, string.byte(text, index))
		hash = (bit32.lshift(hash, 24) + hash * 403) % 4294967296
	end
	return hash
end

function Rng.new(seed: number): Rng
	local state = bit32.band(math.floor(seed), 0xFFFFFFFF)
	if state == 0 then
		state = 0x2545F491
	end
	return (setmetatable({ _state = state }, Rng) :: any) :: Rng
end

-- The stream called name under this seed
function Rng.stream(seed: number, name: string): Rng
	return Rng.new(Rng.hash(`{seed}/{name}`))
end

-- A number in [0, 1)
function Rng.next(self: any): number
	local x = self._state
	x = bit32.bxor(x, bit32.lshift(x, 13))
	x = bit32.bxor(x, bit32.rshift(x, 17))
	x = bit32.bxor(x, bit32.lshift(x, 5))
	self._state = x
	return x / 4294967296
end

function Rng.range(self: any, min: number, max: number): number
	return min + (max - min) * self:next()
end

-- A whole number from min to max, both included
function Rng.int(self: any, min: number, max: number): number
	return min + math.floor(self:next() * (max - min + 1))
end

function Rng.chance(self: any, probability: number): boolean
	return self:next() < probability
end

function Rng.pick(self: any, items: { any }): any
	return items[self:int(1, #items)]
end

return Rng
