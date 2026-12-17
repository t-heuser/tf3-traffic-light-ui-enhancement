-- traffic_light_ui_enhancement: "Add/Update Red Phases" (a red phase after every phase, existing red phases set to the
-- configured values) and its per-savegame settings.
-- Settings: the mod parameters (mod.json) give the defaults; once changed in the traffic light window they are stored in the
-- savegame by phase_names.script.tl and win over the parameters from then on.
-- Used by ui_enhancement.script.tl; the RedPhase and RedPhaseSettings records there must match the ones below.

local engine_react_util = ug_require "::/gui/main/engine_react_util.tl" as EngineReactUtil
local table_util = ug_require "::/scripts/table_util.tl" as TableUtil

-- must match phase_names.script.tl; the settings travel with the names event (see there why)
local PHASE_NAMES_SCRIPT = "traffic_light_ui_enhancement_1::/traffic_light_ui_enhancement/phase_names.gs"
local EVENT_ID = "TrafficLightUiEnhancement"
local EVENT_NAME = "tlueSetNames"

local MOD_ID = "traffic_light_ui_enhancement_1"
local DEFAULT_DURATION = 2
local MAX_PARAM_DURATION = 10 -- values "1 s" .. "10 s" of the mod parameter red_phase_duration
local MAX_PARAM_MIN_DURATION = 10 -- values "0 s" .. "10 s" of the mod parameter red_phase_min_duration

local record RedPhaseSettings
	name : string -- "" = default name (tlue_red_phase_default_name)
	duration : integer
	canSkip : boolean
	minDuration : integer -- only used when canSkip; always <= duration
end

-- the mod parameters are fixed while a game runs
local paramDefaultsCache : RedPhaseSettings = nil

local function paramDefaults() : RedPhaseSettings
	if paramDefaultsCache then
		return paramDefaultsCache
	end
	local ok, all = pcall(api.engine.config.getModParams)
	if not ok or not all then
		return { name = "", duration = DEFAULT_DURATION, canSkip = false, minDuration = 0 } -- not cached, try again next time
	end
	local params = all[MOD_ID] as {string : any}
	local duration = DEFAULT_DURATION
	local canSkip = false
	local minDuration = 0
	if params then
		-- params come back as 1-based index into "values": duration index n = n s, min. duration index n = n - 1 s;
		-- skip 1 = Off, 2 = On
		local d = params["red_phase_duration"] as integer
		if d and d >= 1 and d <= MAX_PARAM_DURATION then
			duration = math.floor(d)
		end
		canSkip = params["red_phase_skip"] == 2
		local m = params["red_phase_min_duration"] as integer
		if m and m >= 1 and m <= MAX_PARAM_MIN_DURATION + 1 then
			minDuration = math.floor(m) - 1
		end
	end
	paramDefaultsCache = { name = "", duration = duration, canSkip = canSkip, minDuration = math.min(minDuration, duration) }
	return paramDefaultsCache
end

-- stored settings (plain table from the savegame) over the parameter defaults
local function resolve(stored : {string : any}) : RedPhaseSettings
	local defaults = paramDefaults()
	if not stored then
		return defaults
	end
	local result : RedPhaseSettings = { name = defaults.name, duration = defaults.duration, canSkip = defaults.canSkip, minDuration = defaults.minDuration }
	if type(stored.name) == "string" then
		result.name = stored.name as string
	end
	if type(stored.duration) == "number" and (stored.duration as number) >= 1 then
		result.duration = math.floor(stored.duration as number)
	end
	if type(stored.canSkip) == "boolean" then
		result.canSkip = stored.canSkip as boolean
	end
	if type(stored.minDuration) == "number" and (stored.minDuration as number) >= 0 then
		result.minDuration = math.floor(stored.minDuration as number)
	end
	result.minDuration = math.min(result.minDuration, result.duration)
	return result
end

local function settingsEqual(a : RedPhaseSettings, b : RedPhaseSettings) : boolean
	return a.name == b.name and a.duration == b.duration and a.canSkip == b.canSkip and a.minDuration == b.minDuration
end

local record RedPhaseStateSlice
	redPhase : {string : any}
end

local record RedPhase
	use : function() : ReactStateT<RedPhaseSettings>
	send : function(settings : RedPhaseSettings)
	displayName : function(settings : RedPhaseSettings) : string
	apply : function(states : {Engine.Component.TrafficLightState}, names : {string}, numLockable : integer, settings : RedPhaseSettings) : {Engine.Component.TrafficLightState}, {string}, {integer : integer}, integer, integer
end

local red_phase : RedPhase = {
	-- hook: the effective settings of this savegame, refreshed every step
	use = function() : ReactStateT<RedPhaseSettings>
		return engine_react_util.useStepState(function() : RedPhaseSettings
			local scriptEntity = api.engine.system.gameScriptSystem.getEntityForGameScript(PHASE_NAMES_SCRIPT)
			if not scriptEntity then
				return resolve(nil)
			end
			local gameScript = api.engine.getComponent(scriptEntity, api.type.ComponentType.GAME_SCRIPT) as Engine.Component.GameScript<RedPhaseStateSlice>
			if not gameScript then
				return resolve(nil)
			end
			-- read only this entry natively instead of copying the whole state every step (as phase_names_ui.tl)
			local stateNative = gameScript.state_native
			if stateNative then
				local native = stateNative:findPath({"redPhase"}) as NativeLuaTable
				return resolve(native and native:asTable() as {string : any} or nil)
			end
			local s = gameScript.state
			return resolve(s and s.redPhase or nil)
		end, nil, settingsEqual)
	end,

	-- store the settings in the savegame
	send = function(settings : RedPhaseSettings)
		api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", EVENT_ID, EVENT_NAME, {
			redPhase = {
				name = settings.name,
				duration = settings.duration,
				canSkip = settings.canSkip,
				minDuration = settings.minDuration,
			},
		}))
	end,

	displayName = function(settings : RedPhaseSettings) : string
		return settings.name ~= "" and settings.name or _("tlue_red_phase_default_name")
	end,

	-- Sets every existing red phase (all lanes and crosswalks locked) to the configured name, duration and skipping; min.
	-- duration to the configured one if skipping is allowed, otherwise it is kept and only lowered to fit the duration. Then inserts a red phase after every phase that is not red itself and is
	-- not followed by a red phase already (cyclic: the first phase follows the last), so a second run changes nothing.
	-- Returns the new states, the new names, old index -> new index, the number of inserted and of changed red phases.
	apply = function(states : {Engine.Component.TrafficLightState}, names : {string}, numLockable : integer, settings : RedPhaseSettings) : {Engine.Component.TrafficLightState}, {string}, {integer : integer}, integer, integer
		local n = #states
		local function isRed(s : Engine.Component.TrafficLightState) : boolean
			return #s.lockedLanes == numLockable
		end

		local allLocked : {integer} = {}
		for i = 1, numLockable do
			allLocked[i] = i - 1
		end
		local name = settings.name ~= "" and settings.name or _("tlue_red_phase_default_name") -- = displayName

		local newStates : {Engine.Component.TrafficLightState} = {}
		local newNames : {string} = {}
		local newIndexOf : {integer : integer} = {}
		local inserted = 0
		local updated = 0
		for i, state in ipairs(states) do
			local copy = table_util.copy(state)
			local oldName = names[i] or ""
			local newName = oldName
			if isRed(state) then
				local minDuration = settings.canSkip and settings.minDuration or math.min(copy.minDuration, settings.duration)
				if oldName ~= name or copy.duration ~= settings.duration or copy.canSkip ~= settings.canSkip
						or copy.minDuration ~= minDuration then
					updated = updated + 1
				end
				copy.duration = settings.duration
				copy.minDuration = minDuration
				copy.canSkip = settings.canSkip
				newName = name
			end
			table.insert(newStates, copy)
			table.insert(newNames, newName)
			newIndexOf[i] = #newStates
			if not isRed(state) and not isRed(states[(i % n) + 1]) then
				local tls = api.type.TrafficLightState.new()
				tls.lockedLanes = table_util.copy(allLocked)
				tls.duration = settings.duration
				tls.minDuration = settings.canSkip and settings.minDuration or 0
				tls.canSkip = settings.canSkip
				table.insert(newStates, tls)
				table.insert(newNames, name)
				inserted = inserted + 1
			end
		end
		return newStates, newNames, newIndexOf, inserted, updated
	end,
}

return red_phase
