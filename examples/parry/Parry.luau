-- A sample server rule: a swing hits after its windup unless the defender's parry arrived first
local Parry = {}

-- remotes: { swing, parry }. allowance(player) is how much longer to wait for that player's parry, in seconds
function Parry.new(task, remotes, windup, allowance)
	local parried = {}
	local result = { hits = 0, parries = 0 }

	remotes.parry.OnServerEvent:Connect(function(player)
		parried[player] = true
	end)

	function result.swingAt(player)
		parried[player] = false
		remotes.swing:FireClient(player)
		task.delay(windup + allowance(player), function()
			if parried[player] then
				result.parries += 1
			else
				result.hits += 1
			end
		end)
	end

	return result
end

return Parry
