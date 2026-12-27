--!strict
-- Seeded random numbers that are the same on every platform, using published algorithms:
-- xoshiro128** (Blackman and Vigna) for the sequence, SplitMix32 to seed it and FNV-1a to hash text

local TWO32 = 4294967296

-- a * b modulo 2^32. A plain multiply would lose the low bits in a double
local function multiply(a: number, b: number): number
	local low = (a % 65536) * b
	local high = ((a // 65536) * b) % 65536
	return (high * 65536 + low) % TWO32
end

local rng = {}

export type Stream = {
	float: (self: Stream) -> number,
	range: (self: Stream, min: number, max: number) -> number,
	int: (self: Stream, min: number, max: number) -> number,
	chance: (self: Stream, probability: number) -> boolean,
	pick: (self: Stream, items: { any }) -> any,
}

function rng.hash(text: string): number
	local hash = 2166136261
	for index = 1, #text do
		hash = multiply(bit32.bxor(hash, string.byte(text, index)), 16777619)
	end
	return hash
end

-- A sequence of its own for each pair of seed and name
function rng.stream(seed: number, name: string): Stream
	local mixer = rng.hash(`{seed}:{name}`)
	local function splitmix(): number
		mixer = (mixer + 0x9E3779B9) % TWO32
		local word = multiply(bit32.bxor(mixer, bit32.rshift(mixer, 16)), 0x21F0AAAD)
		word = multiply(bit32.bxor(word, bit32.rshift(word, 15)), 0x735A2D97)
		return bit32.bxor(word, bit32.rshift(word, 15))
	end
	local a, b, c, d = splitmix(), splitmix(), splitmix(), splitmix()

	local function word(): number
		local result = (bit32.lrotate((b * 5) % TWO32, 7) * 9) % TWO32
		local shifted = bit32.lshift(b, 9)
		c = bit32.bxor(c, a)
		d = bit32.bxor(d, b)
		b = bit32.bxor(b, c)
		a = bit32.bxor(a, d)
		c = bit32.bxor(c, shifted)
		d = bit32.lrotate(d, 11)
		return result
	end

	local stream = {} :: any

	-- From 0 up to, not including, 1
	function stream.float(_: any): number
		return word() / TWO32
	end

	function stream.range(self: any, min: number, max: number): number
		return min + (max - min) * self:float()
	end

	function stream.int(self: any, min: number, max: number): number
		return min + math.floor(self:float() * (max - min + 1))
	end

	function stream.chance(self: any, probability: number): boolean
		return self:float() < probability
	end

	function stream.pick(self: any, items: { any }): any
		return items[self:int(1, #items)]
	end

	return stream
end

return rng
