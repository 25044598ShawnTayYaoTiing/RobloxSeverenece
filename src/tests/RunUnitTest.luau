-- Runs ModuleScript test cases stored under ServerStorage.UnitTest.Cases.
-- Each case returns a function that registers independent tests with t.test().
local ServerStorage = game:GetService("ServerStorage")
local casesFolder = ServerStorage:WaitForChild("UnitTest"):WaitForChild("Cases")

local function formatValue(value)
	if type(value) == "string" then
		return string.format("%q", value)
	end
	return tostring(value)
end

local expect = {}

function expect.equal(actual, expected)
	if actual ~= expected then
		error(string.format("expected %s, got %s", formatValue(expected), formatValue(actual)), 2)
	end
end

function expect.truthy(value)
	if not value then
		error(string.format("expected truthy, got %s", formatValue(value)), 2)
	end
end

function expect.falsy(value)
	if value then
		error(string.format("expected falsy, got %s", formatValue(value)), 2)
	end
end

function expect.throws(callback)
	local succeeded, message = pcall(callback)
	if succeeded then
		error("expected the function to throw, but it returned normally", 2)
	end
	return message
end

local function runOne(callback, effectiveTimeout)
	local completed = false
	local succeeded = false
	local failure = nil
	local startedAt = os.clock()

	task.spawn(function()
		succeeded, failure = pcall(callback)
		completed = true
	end)

	local waited = 0
	while not completed and waited < effectiveTimeout do
		waited += task.wait()
	end

	local elapsed = waited > 0 and waited or (os.clock() - startedAt)
	if not completed then
		return "timeout", elapsed, string.format("exceeded %.1fs", effectiveTimeout)
	end
	if succeeded then
		return "pass", elapsed, ""
	end
	return "fail", elapsed, tostring(failure)
end

return function(filter: string?, timeoutSeconds: number?)
	local effectiveTimeout = timeoutSeconds or 5
	local totals = { run = 0, passed = 0, failed = 0 }
	local startedAt = os.clock()

	for _, caseModule in ipairs(casesFolder:GetDescendants()) do
		if caseModule:IsA("ModuleScript") and (filter == nil or string.find(caseModule.Name, filter, 1, true)) then
			local loaded, caseFunction = pcall(require, caseModule)
			if not loaded or type(caseFunction) ~= "function" then
				totals.run += 1
				totals.failed += 1
				warn(
					string.format(
						"[FAIL] %s | case did not return a function: %s",
						caseModule.Name,
						tostring(caseFunction)
					)
				)
			else
				local context = { expect = expect }
				function context.test(name, callback)
					totals.run += 1
					local status, elapsed, message = runOne(callback, effectiveTimeout)
					if status == "pass" then
						totals.passed += 1
						print(string.format("[PASS] %s > %s (%.3fs)", caseModule.Name, name, elapsed))
					else
						totals.failed += 1
						warn(
							string.format(
								"[%s] %s > %s (%.3fs) | %s",
								string.upper(status),
								caseModule.Name,
								name,
								elapsed,
								message
							)
						)
					end
				end

				local built, buildError = pcall(caseFunction, context)
				if not built then
					totals.run += 1
					totals.failed += 1
					warn(
						string.format(
							"[FAIL] %s | error while registering tests: %s",
							caseModule.Name,
							tostring(buildError)
						)
					)
				end
			end
		end
	end

	print(
		string.format(
			"[SUMMARY] %d run, %d passed, %d failed, %.3fs",
			totals.run,
			totals.passed,
			totals.failed,
			os.clock() - startedAt
		)
	)
	return totals
end
