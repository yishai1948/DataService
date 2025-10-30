local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Packages = script.Parent.Parent
local Data = require(script.Parent.Data)
local Signal = require(Packages.Signal)
local Networker = require(Packages.Networker)

local waitSignal = Signal.new()

local DataServiceClient = {
	_data = nil :: Data.Data?,
}

function DataServiceClient.init(self: DataServiceClient, data: any?)
	if data then
		self._data = Data.new(data)
		waitSignal:Fire()
		return
	else
		self.networker = Networker.client.new("DataService", DataServiceClient)
	end

	self:waitForData()
end

function DataServiceClient.fetch(self: DataServiceClient, path: string, noReplicate: boolean?)
	local data = self.networker:invoke("get", path)

	if not noReplicate then
		local playerData = self._data
		if not playerData then
			return
		end

		playerData:_set(path, data)
	end

	return data
end

function DataServiceClient.update<T>(self: DataServiceClient, path: string, callback: (T) -> T)
	local playerData = self._data
	if not playerData then
		return
	end

	local oldValue = playerData:get(path)
	if oldValue then
		local newValue = callback(oldValue)
		playerData:_set(path, newValue)
	end
end

function DataServiceClient.bulkSet(self: DataServiceClient, bulkData: { { any } })
	for _, data in pairs(bulkData) do
		self:set(data[1], data[2])
	end
end

function DataServiceClient.set(self: DataServiceClient, path: string, data: { any })
	self:waitForData()

	local playerData = self._data
	playerData:_set(path, data)
end

function DataServiceClient.setValues(self: DataServiceClient, path: string, values: { [string]: any })
	self:waitForData()

	local playerData = self._data
	playerData:_setValues(path, values)
end

function DataServiceClient.get(self: DataServiceClient, path: string)
	self:waitForData()

	local playerData = self._data
	return playerData:_get(path)
end

function DataServiceClient.waitForData(self: DataServiceClient)
	if self._data then
		return
	end

	waitSignal:Wait()
end

-- only used to gain access to Events/Signals and ListenToChange, pls do not directly change the data by using _set nor _get
function DataServiceClient.getData(self: DataServiceClient)
	self:waitForData()

	return self._data :: Data.Data
end

export type DataServiceClient = typeof(DataServiceClient)

return DataServiceClient
