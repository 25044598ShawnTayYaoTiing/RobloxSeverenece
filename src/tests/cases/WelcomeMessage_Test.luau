-- Verifies the server response contract stays stable and does not include client-supplied text.
return function(t)
	local WelcomeMessage =
		require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("WelcomeMessage"))
	local expect = t.expect

	-- The shared response is the fixed server acknowledgement shown by the demo UI.
	t.test("returns the server acknowledgement", function()
		expect.equal(WelcomeMessage.response(), "Hello from the server. Client-server communication succeeded.")
	end)
end
