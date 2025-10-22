--!strict
local Signal = require(script.Parent.Parent.Signal)

local function DeepEqual(t1: any?, t2: any?)
	if t1 == t2 then
		return true
	end
	if typeof(t1) ~= "table" or typeof(t2) ~= "table" then
		return false
	end
	for k, v in pairs(t1) do
		if not DeepEqual(v, t2[k]) then
			return false
		end
	end
	for k in pairs(t2) do
		if t1[k] == nil then
			return false
		end
	end
	return true
end

local function deepCopy(originalTable: any): any?
	if typeof(originalTable) ~= "table" then
		warn(`Table expected, got {typeof(originalTable)}`)
		return nil
	end

	local newTable = {}

	for key, value in pairs(originalTable) do
		if typeof(value) == "table" then
			newTable[key] = deepCopy(value)
		else
			newTable[key] = value
		end
	end

	return newTable
end

local function isList(tbl)
	if type(tbl) ~= "table" then
		return false
	end

	local count = 0
	local maxIndex = 0

	for k in pairs(tbl) do
		if type(k) ~= "number" then
			return false
		else
			if k > maxIndex then
				maxIndex = k
			end
			count += 1
		end
	end

	-- Check if keys are contiguous from 1 to maxIndex
	return maxIndex == count
end

local Data = {}

Data.__index = Data

function Data.new(data): Data
	local self = {
		_Data = {
			Saved = data,
			Temporary = {},
		},
		_Changed = Signal.new(),
	}

	local Signal = self._Changed
	self.Changed = {}
	function self.Changed:Connect(callback)
		assert(callback and typeof(callback) == "function", "You need to connect a fucntion")
		Signal:Connect(function(changedPath, newValue: any, oldValue: any)
			callback(changedPath, newValue, oldValue)
		end)
	end

	setmetatable(self, Data)
	return self
end

function Data._set(self: Data, path: string?, data: any)
	local playerData = self._Data
	if not playerData then
		warn("Player Data Is Empty! for some reason...")
		return
	end

	local oldData = self:_get(path)
	if DeepEqual(oldData, data) then
		return
	end

	local stringPath
	if path then
		stringPath = path
		local path = string.split(path, ".")
		if path[1] ~= "Temporary" then
			table.insert(path, 1, "Saved")
		else
			stringPath = "Temporary." .. stringPath
		end

		local index
		for i, p in ipairs(path) do
			if i == #path then
				index = p
				break
			elseif playerData[p] == nil then
				warn(`The Path: {p} does not exist`)
				return
			end

			playerData = playerData[p]
		end

		if typeof(playerData[index]) == "table" and (#playerData == nil and not next(playerData[index])) then
			local isList = isList(data)

			if isList then
				if typeof(data) ~= "table" then
					table.insert(playerData[index], data)
				else
					for _, v in pairs(data) do
						table.insert(playerData[index], v)
					end
				end
			else
				if typeof(data) == "table" then
					for i, v in pairs(data) do
						playerData[index][i] = v
					end
				end
			end
		else
			playerData[index] = data
		end
	else
		playerData = data
		stringPath = ""
	end

	self._Changed:Fire(stringPath, data, oldData)
end

function Data._get(self: Data, targetPath: string?): any?
	local playerData = deepCopy(self._Data)
	if not playerData then
		warn("Player Data Is Empty! for some reason...")
		return
	end

	local path
	local index
	if targetPath then
		path = string.split(targetPath, ".")
		if path[1] ~= "Temporary" then
			table.insert(path, 1, "Saved")
		end
	else
		return playerData
	end

	for i, p in ipairs(path) do
		if i == #path then
			index = p
			break
		elseif playerData[p] == nil then
			warn(`The Path: {p} does not exist`)
			return nil
		end

		playerData = playerData[p]
	end

	return playerData[index]
end

function Data.ListenToChange(self: Data, targetPath: string)
	local signal = self._Changed

	if not self:_get(targetPath) then
		warn(`You tried to listen to change of a path that does not exist. Path: {targetPath}`)
		return {}
	end

	local filteredSignal = {}

	function filteredSignal:Connect(callback: (newValue: any, oldValue: any) -> ())
		signal:Connect(function(path, newValue: any, oldValue: any)
			if path == targetPath then
				callback(newValue, oldValue)
			end
		end)
	end

	return filteredSignal
end

type Changed = {
	Connect: (self: any, callback: (path: string | { string }, newValue: any, oldValue: any) -> ()) -> (),
}

export type Data = typeof(setmetatable(
	{} :: {
		_Data: { [any]: any },
		_Changed: Signal.signal,

		Changed: Changed,
		ListenToChange: (
			self: Data,
			targetPath: string
		) -> { Connect: (self: any, callback: (newValue: any, oldValue: any) -> ()) -> () },
	},
	Data
))

return Data
