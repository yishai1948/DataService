--!strict

local ServerStorage = game:GetService("ServerStorage")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

export type DataOptions = {
	template: {},
	profileStoreIndex: string,
	reset: boolean?,
	useMock: boolean?,
	viewedUserId: number?,
	noSave: boolean?,
	leaderstats: { { Name: string, Path: string } }?,
}

if RunService:IsClient() then
	return {} :: DataServiceServer
end

local Packages = script.Parent.Parent
local Signal = require(Packages.Signal)
local Networker = require(Packages.Networker)
local ProfileStore = if RunService:IsServer() then require(Packages.ProfileStore) else nil :: any
local Data = require(script.Parent.Data)
local Scheduler = require(script.Parent.Scheduler)

local DATA_PREFIX = "PLAYER_"

local Consts = {
	BulkFire = true,
	BulkFireInterval = 1 / 20,
}

local DataServiceServer = {
	_profiles = {} :: { [Player]: { EndSession: ({}) -> () } },
	_data = {} :: { [Player]: Data.Data },
	_updates = {} :: { [Player]: Scheduler.Scheduler },
	options = nil :: DataOptions?,
	dataFullyLoaded = Signal.new() :: Signal.signal,
}

function DataServiceServer.init(self: DataServiceServer, dataOptions: DataOptions)
	self.options = dataOptions
	self.profileStore = ProfileStore.New("PlayerStore", dataOptions.template)
	self.networker = Networker.server.new("DataService", DataServiceServer, { self.get })

	for _, player in Players:GetPlayers() do
		task.spawn(function()
			self:_playerAdded(player)
		end)
	end

	Players.PlayerAdded:Connect(function(player)
		self:_playerAdded(player)
	end)

	Players.PlayerRemoving:Connect(function(player)
		self:_playerRemoving(player)
	end)

	task.spawn(function()
		if Consts.BulkFire then
			while task.wait(Consts.BulkFireInterval) do
				for player, scheduler in pairs(self._updates) do
					local data = scheduler:get()
					if not data or next(data) == nil then
						continue
					end

					self.networker:fire(player, "bulkSet", data)
					scheduler:clear()
				end
			end
		end
	end)
end

function DataServiceServer._playerAdded(self: DataServiceServer, player: Player)
	if self.options == nil then
		return
	end

	local userId = self.options.viewedUserId or player.UserId
	local index = DATA_PREFIX .. userId

	if self.options.reset and not self.options.viewedUserId and not self.options.useMock then
		self.profileStore:RemoveAsync(index)
	end

	local profile = if self.options.useMock
		then self.profileStore.Mock:StartSessionAsync(`{index}`, {
			Cancel = function()
				return player.Parent ~= Players
			end,
		})
		elseif self.options.viewedUserId or self.options.noSave then self.profileStore:GetAsync(`{index}`)
		else self.profileStore:StartSessionAsync(`{index}`, {
			Cancel = function()
				return player.Parent ~= Players
			end,
		})

	if not profile then
		player:Kick(`Profile load fail - Please rejoin`)
		return
	end

	profile:AddUserId(player.UserId)
	profile:Reconcile()
	profile.OnSessionEnd:Connect(function()
		self._profiles[player] = nil
		player:Kick()
	end)

	if not player:IsDescendantOf(Players) then
		profile:EndSession(`Profile session end - Please rejoin`)
		return
	end

	self._profiles[player] = profile
	self._data[player] = Data.new(profile.Data)
	self._updates[player] = Scheduler.new()

	if self.options.leaderstats ~= nil then
		self:addLeaderboard(player)
	end

	self.dataFullyLoaded:Fire(player)
	self.networker:fire(player, "init", profile.Data)
end

function DataServiceServer._playerRemoving(self: DataServiceServer, player: Player)
	if not self.options or self.options.noSave or self.options.viewedUserId then
		return
	end

	local profile = self._profiles[player]
	if not profile then
		return
	end

	profile:EndSession()
	self._data[player] = nil
end

function DataServiceServer.addLeaderboard(self: DataServiceServer, player: Player)
	if not self.options then
		return
	end

	assert(
		self.options.leaderstats ~= nil,
		"There are not leaderstats declared, pls declare them first (in dataOptions)"
	)

	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	leaderstats.Parent = player

	local playerData = self._data[player]

	local InstanceMap = {
		number = "IntValue",
		string = "StringValue",
		boolean = "BoolValue",
	}

	for _, stat in pairs(self.options.leaderstats) do
		local value = playerData:_get(stat.Path)
		if not value then
			warn(`Path: {stat.Path} does not exist`)
			continue
		end

		local instanceType = InstanceMap[typeof(value)]

		local instanceValue = Instance.new(instanceType)
		instanceValue.Name = stat.Name
		instanceValue.Value = value
		instanceValue.Parent = leaderstats

		playerData:ListenToChange(stat.Path):Connect(function(newValue, oldValue)
			assert(
				typeof(instanceValue.Value) == typeof(newValue),
				"The type: " .. typeof(newValue) .. "does not match the instance value's type (" .. instanceType .. ")"
			)
			instanceValue.Value = newValue
		end)
	end
end

function DataServiceServer.update<T>(
	self: DataServiceServer,
	player: Player,
	path: string,
	callback: (T) -> T,
	dontReplicate: boolean?
)
	local oldValue = self:get(player, path)
	if oldValue then
		local newValue = callback(oldValue)
		self:set(player, path, newValue, dontReplicate)
	end
end

function DataServiceServer.set(
	self: DataServiceServer,
	player: Player,
	path: string,
	data: any,
	dontReplicate: boolean?
)
	local playerData = self:getData(player)
	if not dontReplicate then
		if Consts.BulkFire then
			self._updates[player]:add(path, data)
		else
			self.networker:fire(player, "set", path, data)
		end
	end

	playerData:_set(path, data)
end

function DataServiceServer.setValues(
	self: DataServiceServer,
	player: Player,
	path: Path,
	values: { [string]: any },
	dontReplicate: boolean?
)
	local playerData = self:getData(player)
	if not dontReplicate then
		if Consts.BulkFire then
			for key, data in pairs(values) do
				self._updates[player]:add(`{path}.{key}`, data)
			end
		else
			self.networker:fire(player, "setValue", path, values)
		end
	end

	playerData:_setValues(path, values)
end

function DataServiceServer.get(self: DataServiceServer, player: Player, path: string?)
	local playerData = self:getData(player)
	if not playerData then
		warn("no player data!!!")
		return
	end

	return playerData:_get(path)
end

-- only used to gain access to Events/Signals and ListenToChange, pls do not directly change the data by using _set nor _get
function DataServiceServer.getData(self: DataServiceServer, player: Player)
	return self._data[player]
end

export type DataServiceServer = typeof(DataServiceServer)

return DataServiceServer
