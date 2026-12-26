-- A fake clock: time only moves when a test calls advance, so results never depend on machine speed

local Clock = {}
Clock.__index = Clock

function Clock.new(startTime: number?)
	local self = setmetatable({ Now = startTime or 100, _queue = {} }, Clock)
	self.task = {
		wait = function(seconds: number?)
			local startedAt = self.Now
			self:_schedule(coroutine.running(), seconds or 0)
			coroutine.yield()
			return self.Now - startedAt
		end,
		spawn = function(callback: any, ...: any)
			local thread = if type(callback) == "thread" then callback else coroutine.create(callback)
			self:_resume(thread, ...)
			return thread
		end,
		delay = function(seconds: number, callback: any, ...: any)
			local thread = coroutine.create(callback)
			self:_schedule(thread, seconds, ...)
			return thread
		end,
		defer = function(callback: any, ...: any)
			local thread = coroutine.create(callback)
			self:_schedule(thread, 0, ...)
			return thread
		end,
		cancel = function(thread: thread)
			for index, item in self._queue do
				if item.Thread == thread then
					table.remove(self._queue, index)
					return
				end
			end
		end,
	}
	self.os = {
		clock = function()
			return self.Now
		end,
		time = function()
			return math.floor(self.Now)
		end,
	}
	return self
end

function Clock:_resume(thread: thread, ...: any)
	local ok, err = coroutine.resume(thread, ...)
	if not ok then
		error(err, 0)
	end
end

function Clock:_schedule(thread: thread, seconds: number, ...: any)
	self:_insert(thread, self.Now + math.max(0, seconds), ...)
end

-- The queue stays sorted by time, and by the order added when times are equal
function Clock:_insert(thread: thread, at: number, ...: any)
	local low, high = 1, #self._queue + 1
	while low < high do
		local middle = (low + high) // 2
		if self._queue[middle].At <= at then
			low = middle + 1
		else
			high = middle
		end
	end
	table.insert(self._queue, low, { Thread = thread, At = at, Args = table.pack(...) })
end

-- Runs callback at an exact time, with no rounding from working out a delay
function Clock:schedule(at: number, callback: any, ...: any)
	self:_insert(coroutine.create(callback), math.max(self.Now, at), ...)
end

-- Moves time forward, running everything that falls due in order
function Clock:advance(seconds: number)
	local target = self.Now + seconds
	for _ = 1, 100000 do
		local item = self._queue[1]
		if not item or item.At > target then
			self.Now = target
			return
		end
		table.remove(self._queue, 1)
		self.Now = math.max(self.Now, item.At)
		self:_resume(item.Thread, table.unpack(item.Args, 1, item.Args.n))
	end
	error("The fake clock ran 100000 steps; something waits 0 seconds in a loop")
end

return Clock
