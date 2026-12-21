--!strict

local Validate = {}

export type RateLimiter = (key: any) -> boolean

function Validate.number(value: unknown, minValue: number, maxValue: number): number?
	if typeof(value) ~= "number" then
		return nil
	end
	if value ~= value or value == math.huge or value == -math.huge then
		return nil
	end
	if value < minValue or value > maxValue then
		return nil
	end
	return value
end

function Validate.integer(value: unknown, minValue: number, maxValue: number): number?
	local n = Validate.number(value, minValue, maxValue)
	if n == nil or n ~= math.floor(n) then
		return nil
	end
	return n
end

function Validate.string(value: unknown, maxLength: number): string?
	if typeof(value) ~= "string" then
		return nil
	end
	if #value == 0 or #value > maxLength then
		return nil
	end
	if utf8.len(value) == nil then
		return nil
	end
	return value
end

function Validate.integerArray(value: unknown, maxCount: number, minValue: number, maxValue: number): { number }?
	if typeof(value) ~= "table" then
		return nil
	end
	local raw = value :: { [any]: unknown }
	local result: { number } = {}
	local count = 0
	for k, v in pairs(raw) do
		count += 1
		if count > maxCount then
			return nil
		end
		if typeof(k) ~= "number" or k ~= math.floor(k) or k < 1 or k > maxCount then
			return nil
		end
		local item = Validate.integer(v, minValue, maxValue)
		if item == nil then
			return nil
		end
		result[k] = item
	end
	if #result ~= count then
		return nil
	end
	return result
end

function Validate.newRateLimiter(
	capacity: number,
	windowSeconds: number,
	clockFn: (() -> number)?
): (RateLimiter, (key: any) -> ())
	local getClock = clockFn or os.clock
	local refillRate = capacity / windowSeconds
	local buckets: { [any]: { tokens: number, last: number } } = {}

	local function allow(key: any): boolean
		local now = getClock()
		local bucket = buckets[key]
		if not bucket then
			bucket = { tokens = capacity, last = now }
			buckets[key] = bucket
		else
			local elapsed = math.max(0, now - bucket.last)
			bucket.tokens = math.min(capacity, bucket.tokens + elapsed * refillRate)
			bucket.last = now
		end
		if bucket.tokens >= 1 then
			bucket.tokens -= 1
			return true
		end
		return false
	end

	local function clear(key: any)
		buckets[key] = nil
	end

	return allow, clear
end

return Validate
