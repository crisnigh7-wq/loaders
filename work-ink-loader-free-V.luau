-- Stage 1: arm the anti-cheat bypass first (LuaProt FREE script, no key).
-- Runs before the key UI and before the hub so the bypass is live on every join.
local BYPASS_ID = "44584505490654696676"
local BYPASS_NODES = { "us-1", "eu-1" }

local httpRequest = http_request or (http and http.request) or request
local httpService = game:GetService("HttpService")

local function requestJson(url, payload)
	if type(httpRequest) ~= "function" then
		return nil
	end
	local body = httpService:JSONEncode(payload)
	local ok, res = pcall(httpRequest, { Url = url, url = url, Method = "POST", method = "POST", Body = body, body = body })
	if not ok then
		return nil
	end
	local raw
	if type(res) == "table" and type(res.Body) == "string" then
		raw = res.Body
	elseif type(res) == "string" then
		raw = res
	end
	if not raw then
		return nil
	end
	local okd, data = pcall(function()
		return httpService:JSONDecode(raw)
	end)
	if okd then
		return data
	end
	return raw
end

local function httpGet(url)
	if type(httpRequest) == "function" then
		local ok, res = pcall(httpRequest, { Url = url, url = url, Method = "GET", method = "GET" })
		if ok and type(res) == "table" and type(res.Body) == "string" and #res.Body > 0 then
			return res.Body
		end
		if ok and type(res) == "string" and #res > 0 then
			return res
		end
	end
	local ok, body = pcall(function()
		return game:HttpGet(url)
	end)
	if ok and type(body) == "string" and #body > 0 then
		return body
	end
	return nil
end

local function loadBypass()
	local lastReason = "no response"

	-- open a LuaProt session for the FREE script (v3 refuses without one)
	local sessionOpen = false
	for _, node in ipairs(BYPASS_NODES) do
		local chk = requestJson(("https://%s.luaprot.net/api/v1/sdk/check"):format(node), {
			scriptId = BYPASS_ID,
			key = "x",
			placeId = game.PlaceId,
		})
		if type(chk) == "table" and chk.status == "VALID" then
			sessionOpen = true
			break
		elseif type(chk) == "table" then
			lastReason = tostring(chk.status or "?") .. (chk.message and (": " .. tostring(chk.message)) or "")
		else
			lastReason = "sdk/check failed"
		end
	end
	if not sessionOpen then
		return false, lastReason
	end

	for _, node in ipairs(BYPASS_NODES) do
		local body = httpGet(("https://%s.luaprot.net/api/v3/scripts/%s?k=x"):format(node, BYPASS_ID))
		if type(body) == "string" and #body > 8 then
			local reason = body:match("local reason = %[%[(.-)%]%]")
			if reason then
				lastReason = reason
			else
				local fn = loadstring(body)
				if fn then
					local ok = pcall(fn)
					if ok then
						return true
					end
					lastReason = "script error"
				else
					lastReason = "loadstring failed"
				end
			end
		else
			lastReason = "empty fetch"
		end
	end
	return false, lastReason
end

local bypassArmed, bypassReason = loadBypass()

local function notify(text)
	pcall(function()
		game:GetService("StarterGui"):SetCore("SendNotification", {
			Title = "Fust Survival",
			Text = text,
			Duration = 6,
		})
	end)
end

-- Stage 2: hub (LuaProt keyed script)
local keySystem = loadstring(game:HttpGet("https://sdk.luaprot.net/key-ui.lua"))()
keySystem.scriptId = "10415885656031931119"
keySystem.keyURL = "https://luaprot.net/ad/16260ef8" -- workink
keySystem.scriptName = "Fust Survival free -- free version"

local function loadHub()
	if not bypassArmed then
		notify("Anti-cheat bypass unavailable (" .. tostring(bypassReason) .. ") - hub not loaded.")
		return
	end
	keySystem.sdk.scriptId = keySystem.scriptId
	keySystem.sdk:loadScript()
end

local FILE_NAME = "FustSurvivalFree_Workink_SavedKey_" .. keySystem.scriptId .. ".txt"

-- 1. Check for a saved key and validate it before showing the UI
if isfile and readfile and isfile(FILE_NAME) then
	local savedKey = readfile(FILE_NAME)
	if savedKey and savedKey ~= "" then
		keySystem.sdk.scriptId = keySystem.scriptId

		local result = keySystem.sdk:checkKey(savedKey)
		if result and result.status == "VALID" then
			loadHub()
			return
		end
	end
end

-- 2. Save the key locally when the user enters a valid key in the UI
keySystem.validCallback = function(enteredKey)
	if writefile and enteredKey then
		writefile(FILE_NAME, enteredKey)
	end
	loadHub()
end

-- 3. Open the key UI only if no valid saved key was found
keySystem:show()
