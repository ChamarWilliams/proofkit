-- A fake clock: time only moves when a test calls advance, so results never depend on machine speed

local Clock = {}
Clock.__index = Clock

function Clock.new(startTime: number?)
	local self = setmetatable({ Now = startTime or 100, _queue = {}, _order = 0 }, Clock)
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
	self._order += 1
	table.insert(
		self._queue,
		{ Thread = thread, At = self.Now + math.max(0, seconds), Order = self._order, Args = { ... } }
	)
end

-- Moves time forward, running everything that falls due in order
function Clock:advance(seconds: number)
	local target = self.Now + seconds
	for _ = 1, 100000 do
		local nextIndex: number? = nil
		for index, item in self._queue do
			local best = nextIndex and self._queue[nextIndex]
			if
				item.At <= target
				and (not best or item.At < best.At or (item.At == best.At and item.Order < best.Order))
			then
				nextIndex = index
			end
		end
		if not nextIndex then
			self.Now = target
			return
		end
		local item = table.remove(self._queue, nextIndex)
		self.Now = math.max(self.Now, item.At)
		self:_resume(item.Thread, table.unpack(item.Args))
	end
	error("The fake clock ran 100000 steps; something waits 0 seconds in a loop")
end

return Clock
