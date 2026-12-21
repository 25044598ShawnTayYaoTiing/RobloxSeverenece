--!strict

local WelcomeMessage = {}

function WelcomeMessage.response(): string
	return "Hello from the server. Client-server communication succeeded."
end

return WelcomeMessage
