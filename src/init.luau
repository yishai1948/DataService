local client = require(script.DataServiceClient)
local server = require(script.DataServiceServer)

export type Server = server.DataServiceServer
export type Client = client.DataServiceClient

return {
	client = client,
	server = server,
}
