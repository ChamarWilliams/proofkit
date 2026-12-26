-- Stand-in for a Roblox event that counts its live connections and calls them in the order they connected

local Signal = {}
Signal.__index = Signal

function Signal.new(clock: any?)
	return setmetatable({ Count = 0, _connections = {}, _clock = clock }, Signal)
end

function Signal:Connect(callback: (...any) -> ())
	local connection = { Connected = true, _callback = callback }
	table.insert(self._connections, connection)
	self.Count += 1
	connection.Disconnect = function()
		if not connection.Connected then
			return
		end
		connection.Connected = false
		table.remove(self._connections, table.find(self._connections, connection) :: number)
		self.Count -= 1
	end
	return connection
end

function Signal:Fire(...: any)
	-- A copy, so a listener can connect or disconnect while this runs
	for _, connection in table.clone(self._connections) do
		if connection.Connected then
			if self._clock then
				self._clock.task.spawn(connection._callback, ...)
			else
				connection._callback(...)
			end
		end
	end
end

return Signal
