local Scheduler = {}
Scheduler.__index = Scheduler

export type Scheduler = typeof(setmetatable(
	{} :: {
		updateList: { [string]: any },
	},
	Scheduler
))

function Scheduler.new(): Scheduler
	local self = {
		updateList = {},
	}

	setmetatable(self, Scheduler)
	return self
end

function Scheduler.isExist(self: Scheduler, path: string)
	return not (self.updateList[path] == nil)
end

function Scheduler.remove(self: Scheduler, path)
	self.updateList[path] = nil
end

function Scheduler.add(self: Scheduler, path: string, data: any)
	self.updateList[path] = data
end

function Scheduler.get(self: Scheduler)
	local newList = {}

	for path, data in pairs(self.updateList) do
		table.insert(newList, { path, data })
	end

	return newList
end

function Scheduler.clear(self: Scheduler)
	for path, _ in pairs(self.updateList) do
		self:remove(path)
	end
end

return Scheduler
