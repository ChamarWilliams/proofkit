-- Stand-in for Roblox Instances: attributes, children, Parent and Destroy, for scripts that create or read them
local Signal = require("./Signal")

local FakeInstance = {}

local methods = {}

function methods:IsA(className: string): boolean
	return self.ClassName == className or (className == "BasePart" and self.ClassName == "Part")
end

function methods:GetAttribute(name: string): any
	return self.Attributes[name]
end

function methods:SetAttribute(name: string, value: any)
	self.Attributes[name] = value
end

function methods:GetChildren(): { any }
	local children = {}
	for _, child in FakeInstance.all do
		if child.Parent == self then
			table.insert(children, child)
		end
	end
	return children
end

function methods:FindFirstChild(name: string): any
	for _, child in self:GetChildren() do
		if child.Name == name then
			return child
		end
	end
	return nil
end

function methods:FindFirstChildOfClass(className: string): any
	for _, child in self:GetChildren() do
		if child.ClassName == className then
			return child
		end
	end
	return nil
end

function methods:WaitForChild(name: string): any
	return assert(self:FindFirstChild(name), `{self.Name} has no child called {name}`)
end

function methods:Destroy()
	if self.IsDestroyed then
		return
	end
	self.IsDestroyed = true
	self.Destroying:Fire()
	for _, child in self:GetChildren() do
		child:Destroy()
	end
	self.Parent = nil
end

FakeInstance.all = {} :: { any }

-- Forgets every earlier instance, so one test can't affect the next
function FakeInstance.reset()
	table.clear(FakeInstance.all)
end

function FakeInstance.new(className: string, properties: { [string]: any }?): any
	local instance = {
		ClassName = className,
		Name = className,
		Attributes = {},
		Destroying = Signal.new(),
		Triggered = Signal.new(),
		OnServerEvent = Signal.new(),
	}
	for name, value in properties or {} do
		instance[name] = value
	end
	table.insert(FakeInstance.all, instance)
	-- Reading a missing child by name works, as in character.Humanoid
	return setmetatable(instance, {
		__index = function(self, key)
			if methods[key] then
				return methods[key]
			end
			return if key == "Parent" then nil else methods.FindFirstChild(self, key)
		end,
	})
end

function FakeInstance.typeof(value: any): string
	return if type(value) == "table" and rawget(value, "ClassName") then "Instance" else typeof(value)
end

return FakeInstance
