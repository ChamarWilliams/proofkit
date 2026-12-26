-- Stand-in for a Roblox event that counts its live connections

local Signal = {}
Signal.__index = Signal

function Signal.new(clock: any?)
	return setmetatable({ Count = 0, _callbacks = {}, _clock = clock }, Signal)
end

function Signal:Connect(callback: (...any) -> ())
	local connection = { Connected = true }
	self._callbacks[connection] = callback
	self.Count += 1
	connection.Disconnect = function()
		if not connection.Connected then
			return
		end
		connection.Connected = false
		self._callbacks[connection] = nil
		self.Count -= 1
	end
	return connection
end

function Signal:Fire(...: any)
	for _, callback in table.clone(self._callbacks) do
		if self._clock then
			self._clock.task.spawn(callback, ...)
		else
			callback(...)
		end
	end
end

return Signal
