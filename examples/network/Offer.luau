-- A sample server rule: an offer to a player goes through only if they confirm before it closes
local Offer = {}

-- remotes: { offer, confirm }. allowance(player) is how much longer to wait for that player, in seconds
function Offer.new(task, remotes, window, allowance)
	local confirmed = {}
	local result = { accepted = 0, expired = 0 }

	remotes.confirm.OnServerEvent:Connect(function(player)
		confirmed[player] = true
	end)

	function result.sendTo(player)
		confirmed[player] = false
		remotes.offer:FireClient(player)
		task.delay(window + allowance(player), function()
			if confirmed[player] then
				result.accepted += 1
			else
				result.expired += 1
			end
		end)
	end

	return result
end

return Offer
