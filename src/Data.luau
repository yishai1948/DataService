--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage.Packages.Signal)
local Cache = require(script.Parent.Cache)

local function findDataByPath(data, path)
	for i = 1, #path - 1 do
		local pathSegment = path[i]
		if data[pathSegment] == nil then
			warn(`The Path: {pathSegment} does not exist`)
			return
		end

		data = data[pathSegment]
	end

	return data
end

local function currectPath(path: string): ({ string }, string)
	if path == "" then
		return { "Saved" }, ""
	end

	local stringPath = path
	local path = string.split(path, ".")

	if path[1] ~= "Temporary" then
		table.insert(path, 1, "Saved")
	end

	return path, stringPath
end

local function deepEqual(t1: any?, t2: any?)
	if t1 == t2 then
		return true
	end
	if typeof(t1) ~= "table" or typeof(t2) ~= "table" then
		return false
	end
	for k, v in pairs(t1) do
		if not deepEqual(v, t2[k]) then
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

	for k in pairs(tbl) do
		if type(k) ~= "number" then
			return false
		end
	end

	return true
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
		_Cache = Cache.new(),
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

function Data.getDataByPath(self: Data, stringPath: string): (any?, string?)
	local playerData = self._Data
	if not playerData then
		warn("Player Data Is Empty! for some reason...")
		return nil, nil
	end

	local path = currectPath(stringPath)
	local index = path[#path]

	local data = self._Cache:get(stringPath)
	if not data then
		data = findDataByPath(playerData, path)
		if not data or not data[index] then
			return nil, nil
		end

		self._Cache:cache(stringPath, data)
	end

	return data, index
end

function Data._setValues(self: Data, stringPath: string, values: { [string]: any })
	local oldData = self:_get(stringPath)
	local playerData, index = self:getDataByPath(stringPath)
	if not playerData then
		return
	end

	playerData = playerData[index]
	if stringPath ~= "" then
		stringPath = `{stringPath}.`
	end

	for key, value in pairs(values) do
		if oldData and deepEqual(oldData[key], value) then
			continue
		end

		playerData[key] = value
		self._Changed:Fire(`{stringPath}{key}`, value, oldData and oldData[key] or nil)
	end
end

function Data._set(self: Data, path: string, data: any)
	local oldData = self:_get(path)
	if deepEqual(oldData, data) then
		return
	end

	local playerData, index = self:getDataByPath(path)
	if not playerData then
		return
	end

	playerData[index] = data
	self._Changed:Fire(path, data, oldData)
end

function Data._get(self: Data, stringPath: string?): any?
	local playerData = deepCopy(self._Data)
	if not playerData then
		warn("Player Data Is Empty! for some reason...")
		return
	end

	if not stringPath then
		return playerData
	end

	local playerData, index = self:getDataByPath(stringPath)
	if not playerData then
		return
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
		_Cache: Cache.Cache,

		Changed: Changed,
		ListenToChange: (
			self: Data,
			targetPath: string
		) -> { Connect: (self: any, callback: (newValue: any, oldValue: any) -> ()) -> () },
	},
	Data
))

return Data
