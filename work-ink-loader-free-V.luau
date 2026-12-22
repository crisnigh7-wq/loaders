-- luau | file: loaders/work-ink-loader-free-V.luau | target: Real 3.4.4 / Lynx / Potassium | Fust Survival
-- v2 lobby-aware loader.
--   Lobby (ReplicatedStorage.Fust.Mode == "Lobby"):
--     prefetch the LuaProt bypass body, cache it, queue a small bootstrap with
--     queue_on_teleport and notify "Ready - join a server".
--   In-game (after teleport or direct join):
--     pre-arm the Actor canary, start the cached LuaProt bypass on a worker
--     thread, wait up to 6 s for getgenv().__fust_bypass, then load the hub
--     through the official LuaProt SDK even if the bypass main VM is stuck.
--   Loader events append to fust-loader.log in the executor workspace.
--   Bypass fetching is a direct LuaProt v3 request (executor request() carries
--   the HWID header); sdk/check is only a fallback, it never gates the bypass.

local BYPASS_ID = "44584505490654696676"
local HUB_ID = "10415885656031931119"
local NODES = { "us-1", "eu-1" }
local BYPASS_KEY = "x"
local KEY_URL = "https://luaprot.net/ad/16260ef8"
local SCRIPT_NAME = "Fust Survival free"
local KEY_FILE = "FustSurvivalFree_Workink_SavedKey_" .. HUB_ID .. ".txt"
local KEY_FILE_ALT = "FustSurvivalFree_SavedKey_" .. HUB_ID .. ".txt"
local BYPASS_CACHE = "FustSurvivalFree_BypassCache_" .. BYPASS_ID .. ".txt"
local LOG_FILE = "fust-loader.log"
local SDK_URL = "https://sdk.luaprot.net/key-ui.lua"

local function genv()
  local ok, g = pcall(getgenv)
  if ok and type(g) == "table" then
    return g
  end
  return _G
end

local G = genv()
local RS = game:GetService("ReplicatedStorage")
local HS = game:GetService("HttpService")
local SG = game:GetService("StarterGui")
local Players = game:GetService("Players")

local req
if type(http_request) == "function" then
  req = http_request
elseif type(request) == "function" then
  req = request
elseif syn and type(syn.request) == "function" then
  req = syn.request
elseif http and type(http.request) == "function" then
  req = http.request
elseif fluxus and type(fluxus.request) == "function" then
  req = fluxus.request
else
  req = G.request
end

local function log_event(msg)
  local okd, stamp = pcall(function()
    return os.date("%H:%M:%S")
  end)
  local line = ("[%s %.2f] %s\n"):format(tostring(stamp or "?"), os.clock(), tostring(msg))
  pcall(function()
    if type(appendfile) == "function" then
      appendfile(LOG_FILE, line)
    elseif type(writefile) == "function" then
      local prev = ""
      if type(isfile) == "function" and type(readfile) == "function" and isfile(LOG_FILE) then
        prev = readfile(LOG_FILE) or ""
      end
      if #prev > 180000 then
        prev = prev:sub(-120000)
      end
      writefile(LOG_FILE, prev .. line)
    end
  end)
end

local function notify(text)
  pcall(function()
    SG:SetCore("SendNotification", {
      Title = "Fust Survival",
      Text = tostring(text),
      Duration = 7,
    })
  end)
end

local REJECT = {
  "local reason = [=[",
  "Hwid not found",
  "HWID not found",
  "Invalid key",
  "Key expired",
  "Key not found",
  "Missing parameters",
  "has not been found",
  "Script not found",
  "No session found",
  "session not found",
  "Report this error",
  "Place not allowed",
  "not allowed in this place",
  "Internal Server Error",
}

local function rejected(body)
  if type(body) ~= "string" or #body < 512 then
    return true
  end
  for i = 1, #REJECT do
    if string.find(body, REJECT[i], 1, true) then
      return true
    end
  end
  return false
end

local function read_file(name)
  if type(isfile) ~= "function" or type(readfile) ~= "function" then
    return nil
  end
  local okE, exists = pcall(isfile, name)
  if not okE or not exists then
    return nil
  end
  local okR, data = pcall(readfile, name)
  if okR and type(data) == "string" then
    return data
  end
  return nil
end

local function write_file(name, data)
  if type(writefile) == "function" and type(data) == "string" and #data > 0 then
    pcall(writefile, name, data)
  end
end

local function normalize_key(s)
  return (tostring(s or ""):gsub("%s+", ""))
end

local function read_key()
  for _, name in ipairs({ KEY_FILE, KEY_FILE_ALT }) do
    local data = read_file(name)
    if type(data) == "string" then
      local key = normalize_key(data)
      if key ~= "" then
        return key
      end
    end
  end
  return ""
end

local function write_key(key)
  write_file(KEY_FILE, normalize_key(key))
end

local function url_encode(key)
  if HS and type(HS.UrlEncode) == "function" then
    local ok, enc = pcall(HS.UrlEncode, HS, key)
    if ok and type(enc) == "string" then
      return enc
    end
  end
  return tostring(key)
end

local function http_get(url)
  if type(req) == "function" then
    local ok, res = pcall(req, { Url = url, url = url, Method = "GET", method = "GET" })
    if ok then
      if type(res) == "table" then
        local b = res.Body or res.body
        if type(b) == "string" and #b > 0 then
          return b
        end
      elseif type(res) == "string" and #res > 0 then
        return res
      end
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

-- returns body, reason, got_response
local function fetch_script(id, key)
  local encoded = url_encode(key)
  local last_reason = "no response"
  local got = false
  for _, node in ipairs(NODES) do
    local body = http_get(("https://%s.luaprot.net/api/v3/scripts/%s?k=%s"):format(node, id, encoded))
    if type(body) == "string" and #body > 0 then
      got = true
      if not rejected(body) then
        return body, nil, true
      end
      local r = body:match("local reason = %[%[(.-)%]%]")
      last_reason = r or ("rejected chunk (" .. #body .. " B)")
    end
  end
  return nil, last_reason, got
end

local function open_session(id, key)
  if type(req) ~= "function" then
    return false, "no request"
  end
  local last = "no response"
  for _, node in ipairs(NODES) do
    local url = ("https://%s.luaprot.net/api/v1/sdk/check"):format(node)
    local okE, payload = pcall(function()
      return HS:JSONEncode({ scriptId = id, key = key, placeId = game.PlaceId })
    end)
    if okE then
      local ok, res = pcall(req, {
        Url = url,
        url = url,
        Method = "POST",
        method = "POST",
        Body = payload,
        body = payload,
      })
      local raw
      if ok and type(res) == "table" then
        raw = res.Body or res.body
      elseif ok and type(res) == "string" then
        raw = res
      end
      if type(raw) == "string" and #raw > 0 then
        local okd, data = pcall(function()
          return HS:JSONDecode(raw)
        end)
        if okd and type(data) == "table" then
          if data.status == "VALID" then
            return true, nil
          end
          last = tostring(data.status or "?") .. (data.message and (": " .. tostring(data.message)) or "")
        else
          last = "non-json response"
        end
      end
    end
  end
  return false, last
end

local function fust_mode()
  local fust = RS:FindFirstChild("Fust")
  if not fust then
    return nil
  end
  local mode = fust:FindFirstChild("Mode")
  if not mode then
    return nil
  end
  local v = tostring(mode.Value)
  if v == "" then
    return nil
  end
  return v
end

local function wait_for_mode(max_wait)
  local started = os.clock()
  local v = fust_mode()
  while v == nil and os.clock() - started < max_wait do
    task.wait(0.1)
    v = fust_mode()
  end
  return v
end

local function queue_fn()
  local q = queue_on_teleport or queueonteleport
  if type(q) ~= "function" and syn and type(syn.queue_on_teleport) == "function" then
    q = syn.queue_on_teleport
  end
  if type(q) ~= "function" and fluxus and type(fluxus.queue_on_teleport) == "function" then
    q = fluxus.queue_on_teleport
  end
  if type(q) ~= "function" then
    local g = genv()
    if type(g.queue_on_teleport) == "function" then
      q = g.queue_on_teleport
    elseif type(g.queueonteleport) == "function" then
      q = g.queueonteleport
    end
  end
  return q
end

local BOOT_TEMPLATE = [======[
-- luau | Fust post-teleport bootstrap (queue_on_teleport / in-game boot)
local function genv()
  local ok, g = pcall(getgenv)
  if ok and type(g) == "table" then
    return g
  end
  return _G
end

local G = genv()
if G.__fust_loader_booted then
  return true, "already"
end
G.__fust_loader_booted = true

local BYPASS_ID = @BYPASS_ID@
local HUB_ID = @HUB_ID@
local KEY = @KEY@
local BYPASS_KEY = "x"
local KEY_URL = @KEY_URL@
local SCRIPT_NAME = @SCRIPT_NAME@
local BYPASS_CACHE = @BYPASS_CACHE@
local LOG_FILE = @LOG_FILE@
local SDK_URL = @SDK_URL@
local NODES = { "us-1", "eu-1" }

local RS = game:GetService("ReplicatedStorage")
local HS = game:GetService("HttpService")
local SG = game:GetService("StarterGui")
local Players = game:GetService("Players")

local req
if type(http_request) == "function" then
  req = http_request
elseif type(request) == "function" then
  req = request
elseif syn and type(syn.request) == "function" then
  req = syn.request
elseif http and type(http.request) == "function" then
  req = http.request
elseif fluxus and type(fluxus.request) == "function" then
  req = fluxus.request
else
  req = G.request
end

local function log_event(msg)
  local okd, stamp = pcall(function()
    return os.date("%H:%M:%S")
  end)
  local line = ("[%s %.2f] %s\n"):format(tostring(stamp or "?"), os.clock(), tostring(msg))
  pcall(function()
    if type(appendfile) == "function" then
      appendfile(LOG_FILE, line)
    elseif type(writefile) == "function" then
      local prev = ""
      if type(isfile) == "function" and type(readfile) == "function" and isfile(LOG_FILE) then
        prev = readfile(LOG_FILE) or ""
      end
      if #prev > 180000 then
        prev = prev:sub(-120000)
      end
      writefile(LOG_FILE, prev .. line)
    end
  end)
end

local function notify(text)
  pcall(function()
    SG:SetCore("SendNotification", {
      Title = "Fust Survival",
      Text = tostring(text),
      Duration = 7,
    })
  end)
end

local REJECT = {
  "local reason = [=[",
  "Hwid not found",
  "HWID not found",
  "Invalid key",
  "Key expired",
  "Key not found",
  "Missing parameters",
  "has not been found",
  "Script not found",
  "No session found",
  "session not found",
  "Report this error",
  "Place not allowed",
  "not allowed in this place",
  "Internal Server Error",
}

local function rejected(body)
  if type(body) ~= "string" or #body < 512 then
    return true
  end
  for i = 1, #REJECT do
    if string.find(body, REJECT[i], 1, true) then
      return true
    end
  end
  return false
end

local function read_file(name)
  if type(isfile) ~= "function" or type(readfile) ~= "function" then
    return nil
  end
  local okE, exists = pcall(isfile, name)
  if not okE or not exists then
    return nil
  end
  local okR, data = pcall(readfile, name)
  if okR and type(data) == "string" then
    return data
  end
  return nil
end

local function write_file(name, data)
  if type(writefile) == "function" and type(data) == "string" and #data > 0 then
    pcall(writefile, name, data)
  end
end

local function url_encode(key)
  if HS and type(HS.UrlEncode) == "function" then
    local ok, enc = pcall(HS.UrlEncode, HS, key)
    if ok and type(enc) == "string" then
      return enc
    end
  end
  return tostring(key)
end

local function http_get(url)
  if type(req) == "function" then
    local ok, res = pcall(req, { Url = url, url = url, Method = "GET", method = "GET" })
    if ok then
      if type(res) == "table" then
        local b = res.Body or res.body
        if type(b) == "string" and #b > 0 then
          return b
        end
      elseif type(res) == "string" and #res > 0 then
        return res
      end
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

-- returns body, reason, got_response
local function fetch_script(id, key)
  local encoded = url_encode(key)
  local last_reason = "no response"
  local got = false
  for _, node in ipairs(NODES) do
    local body = http_get(("https://%s.luaprot.net/api/v3/scripts/%s?k=%s"):format(node, id, encoded))
    if type(body) == "string" and #body > 0 then
      got = true
      if not rejected(body) then
        return body, nil, true
      end
      local r = body:match("local reason = %[%[(.-)%]%]")
      last_reason = r or ("rejected chunk (" .. #body .. " B)")
    end
  end
  return nil, last_reason, got
end

local function open_session(id, key)
  if type(req) ~= "function" then
    return false, "no request"
  end
  local last = "no response"
  for _, node in ipairs(NODES) do
    local url = ("https://%s.luaprot.net/api/v1/sdk/check"):format(node)
    local okE, payload = pcall(function()
      return HS:JSONEncode({ scriptId = id, key = key, placeId = game.PlaceId })
    end)
    if okE then
      local ok, res = pcall(req, {
        Url = url,
        url = url,
        Method = "POST",
        method = "POST",
        Body = payload,
        body = payload,
      })
      local raw
      if ok and type(res) == "table" then
        raw = res.Body or res.body
      elseif ok and type(res) == "string" then
        raw = res
      end
      if type(raw) == "string" and #raw > 0 then
        local okd, data = pcall(function()
          return HS:JSONDecode(raw)
        end)
        if okd and type(data) == "table" then
          if data.status == "VALID" then
            return true, nil
          end
          last = tostring(data.status or "?") .. (data.message and (": " .. tostring(data.message)) or "")
        else
          last = "non-json response"
        end
      end
    end
  end
  return false, last
end

local STALL_CODE = [==[
local calls = 0
local ok, err = pcall(function()
  local MicroProfilerService = game:GetService("MicroProfilerService")
  local Original = MicroProfilerService.GetDataSize
  local hooked = hookfunction(Original, function(...)
    calls += 1
    return 0
  end)
end)
]==]

local function prestall_actors()
  local runactor = (type(run_on_actor) == "function" and run_on_actor)
    or (type(runonactor) == "function" and runonactor)
    or (type(rawget) == "function" and type(rawget(genv(), "run_on_actor")) == "function" and rawget(genv(), "run_on_actor"))
    or nil
  local getactors = (type(getactors) == "function" and getactors)
    or (type(get_actors) == "function" and get_actors)
    or nil
  if not runactor then
    log_event("prestall: run_on_actor unavailable")
    return
  end
  local seen = {}
  local armed, failed = 0, 0
  local function arm(actor)
    if seen[actor] then
      return
    end
    if typeof(actor) ~= "Instance" or not actor:IsA("Actor") then
      return
    end
    seen[actor] = true
    local ok, err = pcall(runactor, actor, STALL_CODE)
    if ok then
      armed += 1
    else
      failed += 1
      if failed <= 3 then
        log_event("prestall: run_on_actor failed: " .. tostring(err))
      end
    end
  end
  local RF = game:GetService("ReplicatedFirst")
  pcall(function()
    RF.DescendantAdded:Connect(function(child)
      arm(child)
    end)
  end)
  if getactors then
    local ok, list = pcall(getactors)
    if ok and type(list) == "table" then
      for _, a in pairs(list) do
        arm(a)
      end
    end
  end
  pcall(function()
    for _, d in ipairs(RF:GetDescendants()) do
      if typeof(d) == "Instance" and d:IsA("Actor") then
        arm(d)
      end
    end
  end)
  log_event(("prestall: armed=%d failed=%d"):format(armed, failed))
end

local function set_key(k)
  pcall(function()
    local g = genv()
    g.lp_key = k
    _G.lp_key = k
  end)
  lp_key = k
end

local function load_bypass()
  local body = read_file(BYPASS_CACHE)
  if rejected(body) then
    body = nil
  end
  if body then
    log_event(("bypass cache hit %d B"):format(#body))
  else
    log_event("bypass cache miss; fetching")
    local fresh, why = fetch_script(BYPASS_ID, BYPASS_KEY)
    if not fresh then
      local sok, sreason = open_session(BYPASS_ID, BYPASS_KEY)
      log_event(("bypass direct fetch failed (%s); session=%s %s"):format(tostring(why), tostring(sok), tostring(sreason or "")))
      fresh, why = fetch_script(BYPASS_ID, BYPASS_KEY)
    end
    if not fresh then
      return false, "bypass fetch failed: " .. tostring(why)
    end
    body = fresh
    write_file(BYPASS_CACHE, body)
    log_event(("bypass fetched %d B"):format(#body))
  end

  set_key(BYPASS_KEY)
  local t0 = os.clock()
  log_event(("bypass loadstring start %d B"):format(#body))
  local fn, cerr = loadstring(body)
  if type(fn) ~= "function" then
    return false, "bypass loadstring failed: " .. tostring(cerr)
  end
  local t_compile = os.clock()
  log_event(("bypass compiled in %.3fs; starting on worker thread"):format(t_compile - t0))

  local state = { done = false, ok = false, err = nil }
  task.spawn(function()
    local ok, err = pcall(fn)
    state.done = true
    state.ok = ok
    state.err = err
    local dt = os.clock() - t_compile
    if ok then
      log_event(("bypass thread returned after %.2fs"):format(dt))
    else
      log_event(("bypass error after %.2fs: %s"):format(dt, tostring(err)))
    end
  end)

  -- Never park the hub behind the bypass's main-VM discovery. The actor
  -- pre-arm is already live; wait only briefly for the full bypass marker.
  local grace = 6
  local deadline = os.clock() + grace
  while os.clock() < deadline do
    local b = genv().__fust_bypass
    if type(b) == "table" then
      log_event(("bypass armed in %.2fs version=%s hooks=%s executor=%s"):format(
        os.clock() - t_compile, tostring(b.version), tostring(b.reportHooks), tostring(b.executor)))
      return true
    end
    if state.done then
      break
    end
    task.wait(0.1)
  end

  local b = genv().__fust_bypass
  if type(b) == "table" then
    log_event(("bypass armed in %.2fs version=%s hooks=%s executor=%s"):format(
      os.clock() - t_compile, tostring(b.version), tostring(b.reportHooks), tostring(b.executor)))
    return true
  end
  if not state.done then
    log_event(("bypass still running after %.2fs; pre-arm holds, loading hub"):format(os.clock() - t_compile))
    return true
  end
  if not state.ok then
    return false, "bypass error: " .. tostring(state.err)
  end
  log_event(("bypass thread ended after %.2fs without __fust_bypass; loading hub"):format(os.clock() - t_compile))
  return true
end

local function load_hub(key)
  local src = http_get(SDK_URL)
  if type(src) ~= "string" or #src < 500 then
    return false, "key-ui fetch failed"
  end
  local fn, cerr = loadstring(src)
  if type(fn) ~= "function" then
    return false, "key-ui compile failed: " .. tostring(cerr)
  end
  local ok, ks = pcall(fn)
  if not ok or type(ks) ~= "table" or type(ks.sdk) ~= "table" then
    return false, "key-ui init failed: " .. tostring(ks)
  end
  ks.scriptId = HUB_ID
  ks.keyURL = KEY_URL
  ks.scriptName = SCRIPT_NAME
  ks.sdk.scriptId = HUB_ID
  local okc, res = pcall(function()
    return ks.sdk:checkKey(key)
  end)
  if not okc then
    return false, "checkKey error: " .. tostring(res)
  end
  if type(res) ~= "table" or res.status ~= "VALID" then
    local detail = type(res) == "table" and (res.message or res.status) or res
    return false, "Key rejected: " .. tostring(detail)
  end
  log_event("hub key VALID; loadScript")
  G.__fust_hub_started = true
  local okl, errl = pcall(function()
    ks.sdk:loadScript()
  end)
  if not okl then
    G.__fust_hub_started = false
    return false, "loadScript error: " .. tostring(errl)
  end
  log_event("hub loaded")
  return true
end

local t_start = os.clock()
do
  local mode = "?"
  local fust_here, items_here = false, false
  pcall(function()
    local fust = RS:FindFirstChild("Fust")
    fust_here = fust ~= nil
    items_here = fust_here and fust:FindFirstChild("Items") ~= nil
    local m = fust and fust:FindFirstChild("Mode")
    if m then
      mode = tostring(m.Value)
    end
  end)
  local exec = "?"
  pcall(function()
    local ok, name = pcall(identifyexecutor)
    if ok and name then
      exec = tostring(name)
    end
  end)
  log_event(("boot start place=%s job=%s mode=%s exec=%s fust=%s items=%s"):format(
    tostring(game.PlaceId), tostring(game.JobId), mode, exec, tostring(fust_here), tostring(items_here)))
end

-- Pre-arm the Actor injection canary before the protected chunk runs.
if not G.__fust_prestall_installed then
  G.__fust_prestall_installed = true
  prestall_actors()
end

-- Wait briefly for ReplicatedStorage.Fust/Items so the protected chunk does not
-- sit in its own 10s gate while the client is being checked.
do
  local started = os.clock()
  local fust, items
  while os.clock() - started < 4 do
    fust = RS:FindFirstChild("Fust")
    items = fust and fust:FindFirstChild("Items")
    if items then
      break
    end
    task.wait(0.05)
  end
  log_event(("world present: fust=%s items=%s waited=%.2fs"):format(
    tostring(fust ~= nil), tostring(items ~= nil), os.clock() - started))
end

-- Stage 1: bypass first, cached or fetched, synchronous.
if not G.__fust_bypass_done then
  local okb, errb = load_bypass()
  if not okb then
    G.__fust_loader_booted = false
    log_event("FAIL bypass: " .. tostring(errb))
    notify("Anti-cheat bypass unavailable (" .. tostring(errb) .. ") - hub not loaded.")
    return false, "bypass", tostring(errb)
  end
  G.__fust_bypass_done = true
end

if KEY == "" then
  G.__fust_loader_booted = false
  log_event("no key; key panel needed")
  return true, "no_key"
end

-- Stage 2: hub via the official LuaProt SDK.
if not G.__fust_hub_started then
  local okh, errh = load_hub(KEY)
  if not okh then
    G.__fust_loader_booted = false
    log_event("FAIL hub: " .. tostring(errh))
    notify("Hub load failed: " .. tostring(errh))
    return false, "hub", tostring(errh)
  end
end

log_event(("boot done in %.2fs"):format(os.clock() - t_start))
return true, "ok"
]======]

local function make_boot(key)
  local src = BOOT_TEMPLATE
  local replacements = {
    BYPASS_ID = string.format("%q", BYPASS_ID),
    HUB_ID = string.format("%q", HUB_ID),
    KEY = string.format("%q", tostring(key or "")),
    KEY_URL = string.format("%q", KEY_URL),
    SCRIPT_NAME = string.format("%q", SCRIPT_NAME),
    BYPASS_CACHE = string.format("%q", BYPASS_CACHE),
    LOG_FILE = string.format("%q", LOG_FILE),
    SDK_URL = string.format("%q", SDK_URL),
  }
  for token, value in pairs(replacements) do
    src = src:gsub("@" .. token .. "@", function()
      return value
    end)
  end
  return src
end

local function try_boot(key)
  local src = make_boot(key)
  local fn, cerr = loadstring(src)
  if type(fn) ~= "function" then
    log_event("boot compile failed: " .. tostring(cerr))
    return true, false, "compile", tostring(cerr)
  end
  local ok, res, tag, err = pcall(fn)
  if ok then
    return true, res, tag, err
  end
  log_event("boot pcall error: " .. tostring(res))
  return true, false, "error", tostring(res)
end

-- Lobby flow ---------------------------------------------------------------
local function lobby_queue(key)
  -- Validate the hub key first; opens a LuaProt session for the hub too.
  local key_ok, key_reason = open_session(HUB_ID, key)
  if not key_ok then
    log_event("lobby: key check failed: " .. tostring(key_reason))
    return false, "key check: " .. tostring(key_reason)
  end

  -- Prefetch the bypass body while still in the lobby.
  local fresh, why = fetch_script(BYPASS_ID, BYPASS_KEY)
  if not fresh then
    local sok = open_session(BYPASS_ID, BYPASS_KEY)
    log_event(("lobby: bypass direct fetch failed (%s); session=%s"):format(tostring(why), tostring(sok)))
    fresh, why = fetch_script(BYPASS_ID, BYPASS_KEY)
  end
  if fresh then
    write_file(BYPASS_CACHE, fresh)
    log_event(("lobby: bypass prefetched %d B"):format(#fresh))
  else
    local cached = read_file(BYPASS_CACHE)
    if rejected(cached) then
      log_event("lobby: bypass fetch failed and no cache: " .. tostring(why))
      return false, "bypass fetch: " .. tostring(why)
    end
    log_event(("lobby: bypass fetch failed (%s); using cache %d B"):format(tostring(why), #cached))
  end

  local q = queue_fn()
  if type(q) ~= "function" then
    G.__fust_lobby_queued = key
    log_event("lobby: queue_on_teleport unavailable; cache saved for autoexec rerun")
    notify("Bypass cached - join a server to arm")
    return true
  end

  local qok, qerr = pcall(q, make_boot(key))
  if not qok then
    log_event("lobby: queue_on_teleport failed: " .. tostring(qerr))
    return false, "queue failed: " .. tostring(qerr)
  end
  G.__fust_lobby_queued = key
  log_event("lobby: boot queued; ready for server join")
  notify("Fust Survival ready - join a server")
  return true
end

local function build_key_panel(initial_status, on_submit)
  if G.__fust_key_panel then
    pcall(function()
      G.__fust_key_panel:Destroy()
    end)
  end

  local parent
  if type(gethui) == "function" then
    local ok, res = pcall(gethui)
    if ok and res then
      parent = res
    end
  end
  parent = parent or game:GetService("CoreGui") or Players.LocalPlayer:WaitForChild("PlayerGui")

  local gui = Instance.new("ScreenGui")
  gui.Name = "FustLoaderKeyPanel"
  gui.ResetOnSpawn = false
  gui.IgnoreGuiInset = true
  gui.DisplayOrder = 100
  G.__fust_key_panel = gui

  local frame = Instance.new("Frame")
  frame.AnchorPoint = Vector2.new(0.5, 0.5)
  frame.Position = UDim2.fromScale(0.5, 0.5)
  frame.Size = UDim2.new(0, 380, 0, 178)
  frame.BackgroundColor3 = Color3.fromRGB(20, 20, 22)
  frame.BorderSizePixel = 0
  frame.Parent = gui
  Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)

  local title = Instance.new("TextLabel")
  title.Position = UDim2.fromOffset(16, 12)
  title.Size = UDim2.new(1, -32, 0, 26)
  title.BackgroundTransparency = 1
  title.Font = Enum.Font.GothamBold
  title.TextSize = 17
  title.TextXAlignment = Enum.TextXAlignment.Left
  title.TextColor3 = Color3.fromRGB(240, 240, 240)
  title.Text = SCRIPT_NAME .. " key"
  title.Parent = frame

  local box = Instance.new("TextBox")
  box.Position = UDim2.fromOffset(16, 46)
  box.Size = UDim2.new(1, -32, 0, 34)
  box.BackgroundColor3 = Color3.fromRGB(34, 34, 38)
  box.BorderSizePixel = 0
  box.ClearTextOnFocus = false
  box.Font = Enum.Font.Gotham
  box.TextSize = 15
  box.TextColor3 = Color3.fromRGB(240, 240, 240)
  box.PlaceholderText = "Paste key here"
  box.Text = read_key()
  box.Parent = frame
  Instance.new("UICorner", box).CornerRadius = UDim.new(0, 6)

  local status = Instance.new("TextLabel")
  status.Position = UDim2.fromOffset(16, 88)
  status.Size = UDim2.new(1, -32, 0, 20)
  status.BackgroundTransparency = 1
  status.Font = Enum.Font.Gotham
  status.TextSize = 13
  status.TextXAlignment = Enum.TextXAlignment.Left
  status.TextColor3 = Color3.fromRGB(190, 190, 190)
  status.Text = initial_status or "Saved key missing or invalid"
  status.Parent = frame

  local loadBtn = Instance.new("TextButton")
  loadBtn.Position = UDim2.fromOffset(16, 122)
  loadBtn.Size = UDim2.fromOffset(156, 34)
  loadBtn.BackgroundColor3 = Color3.fromRGB(220, 90, 55)
  loadBtn.BorderSizePixel = 0
  loadBtn.Font = Enum.Font.GothamBold
  loadBtn.TextSize = 15
  loadBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
  loadBtn.Text = "Load"
  loadBtn.Parent = frame
  Instance.new("UICorner", loadBtn).CornerRadius = UDim.new(0, 6)

  local getBtn = Instance.new("TextButton")
  getBtn.Position = UDim2.fromOffset(184, 122)
  getBtn.Size = UDim2.fromOffset(180, 34)
  getBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 56)
  getBtn.BorderSizePixel = 0
  getBtn.Font = Enum.Font.GothamBold
  getBtn.TextSize = 14
  getBtn.TextColor3 = Color3.fromRGB(240, 240, 240)
  getBtn.Text = "Get key (copy URL)"
  getBtn.Parent = frame
  Instance.new("UICorner", getBtn).CornerRadius = UDim.new(0, 6)

  getBtn.MouseButton1Click:Connect(function()
    if type(setclipboard) == "function" then
      pcall(setclipboard, KEY_URL)
      status.Text = "URL copied - paste key above when you have it"
    else
      status.Text = KEY_URL
    end
  end)

  box.FocusLost:Connect(function()
    if #box.Text > 0 then
      loadBtn:Activate()
    end
  end)

  local busy = false
  loadBtn.MouseButton1Click:Connect(function()
    if busy then
      return
    end
    local key = normalize_key(box.Text)
    if key == "" then
      status.Text = "Enter a key first"
      return
    end
    busy = true
    status.Text = "Checking key..."
    task.spawn(function()
      local ok, err = on_submit(key)
      busy = false
      if ok then
        status.Text = "Ready"
        task.delay(2, function()
          if gui.Parent then
            gui:Destroy()
          end
        end)
      else
        status.Text = "Rejected: " .. tostring(err)
      end
    end)
  end)

  gui.Parent = parent
end

-- Route --------------------------------------------------------------------
local mode = wait_for_mode(7)
do
  local exec = "?"
  pcall(function()
    local ok, name = pcall(identifyexecutor)
    if ok and name then
      exec = tostring(name)
    end
  end)
  local cached = read_file(BYPASS_CACHE)
  log_event(("loader start mode=%s place=%s exec=%s cache=%s"):format(
    tostring(mode), tostring(game.PlaceId), exec, cached and (#cached .. " B") or "none"))
end

if mode == "Lobby" then
  local key = read_key()
  if key == "" then
    log_event("lobby: no saved key; panel")
    build_key_panel(nil, function(newKey)
      local ok, reason = lobby_queue(newKey)
      if ok then
        write_key(newKey)
        return true
      end
      return false, reason
    end)
    return
  end
  if G.__fust_lobby_queued == key then
    log_event("lobby: already queued for saved key")
    return
  end
  local ok, reason = lobby_queue(key)
  if not ok then
    log_event("lobby: queue failed: " .. tostring(reason))
    build_key_panel("Saved key rejected: " .. tostring(reason), function(newKey)
      local ok2, reason2 = lobby_queue(newKey)
      if ok2 then
        write_key(newKey)
        return true
      end
      return false, reason2
    end)
  end
  return
end

-- In-game / post-teleport flow --------------------------------------------
local function run_game()
  local key = read_key()
  local ok, res, tag, err = try_boot(key)
  if ok and res == true then
    if tag == "no_key" then
      build_key_panel(nil, function(newKey)
        local ok2, res2, tag2, err2 = try_boot(newKey)
        if ok2 and res2 == true then
          write_key(newKey)
          return true
        end
        return false, tostring(err2 or tag2 or res2)
      end)
    end
    return
  end
  if ok and res == false then
    if tag == "hub" and tostring(err):find("Key rejected", 1, true) then
      build_key_panel("Saved key rejected: " .. tostring(err), function(newKey)
        local ok2, res2, tag2, err2 = try_boot(newKey)
        if ok2 and res2 == true then
          write_key(newKey)
          return true
        end
        return false, tostring(err2 or tag2 or res2)
      end)
    else
      notify("Fust load failed: " .. tostring(err or tag or res))
    end
    return
  end
  notify("Fust loader error: " .. tostring(res))
end

run_game()
