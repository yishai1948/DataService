local Cache = {}
Cache.__index = Cache

export type Cache = typeof(setmetatable(
	{} :: {
		Cached: {},
	},
	Cache
))

function Cache.new(): Cache
	local self = {
		Cached = {},
	}

	setmetatable(self, Cache)
	return self
end

function Cache.timer(self: Cache, key)
	local cache = self.Cached[key]
	if not cache then
		return
	end

	local time = cache[2]
	task.delay(0.5, function()
		if time ~= cache[2] then
			self:remove(key)
		end
	end)
end

function Cache.cache(self: Cache, key, value)
	self.Cached[key] = { value, os.clock() }
	self:timer()
end

function Cache.get(self: Cache, key, activateTimer: boolean)
	local cache = self.Cached[key]
	if cache then
		cache[2] = os.clock()

		if activateTimer then
			self:timer()
		end

		return cache[1]
	end

	return nil
end

function Cache.remove(self: Cache, key)
	self.Cached[key] = nil
end

return Cache
