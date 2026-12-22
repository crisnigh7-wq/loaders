-- Stage 1: arm the anti-cheat bypass first (LuaProt FREE script, no key).
-- Runs before the key UI and before the hub so the bypass is live on every join.
local BYPASS_ID = "44584505490654696676"
local BYPASS_NODES = { "us-1", "eu-1" }

local httpRequest = http_request or (http and http.request) or request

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
	local function rejected(body)
		return type(body) ~= "string" or #body < 8
			or body:find("has not been found", 1, true)
			or body:find("Script not found", 1, true)
			or body:find("Missing parameters", 1, true)
			or body:find("Report this error", 1, true)
			or body:find("Invalid key", 1, true)
			or body:find("Key expired", 1, true)
			or body:find("Key not found", 1, true)
			or body:find("Hwid not found", 1, true)
			or body:find("HWID not found", 1, true)
			or body:find("LuaProt: ", 1, true)
	end

	for _, node in ipairs(BYPASS_NODES) do
		local body = httpGet(("https://%s.luaprot.net/api/v3/scripts/%s?k=x"):format(node, BYPASS_ID))
		if not rejected(body) then
			local fn = loadstring(body)
			if fn then
				local ran = pcall(fn)
				if ran then
					return true
				end
			end
		end
	end
	return false
end

local bypassArmed = loadBypass()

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
		notify("Anti-cheat bypass unavailable - hub not loaded. Check connection and rejoin.")
		return
	end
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
