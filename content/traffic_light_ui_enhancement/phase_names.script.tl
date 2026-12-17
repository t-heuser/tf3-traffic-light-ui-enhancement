-- Stores user-defined traffic light phase names in the savegame.
-- The engine's TrafficLightState has no name field, so names live here, keyed by node entity and phase index.
-- The GUI (phase_names_ui.tl, used by ui_enhancement.script.tl) sends the complete name list of a node after every rename/move/insert/remove.
-- It also stores the savegame's red phase settings (red_phase.tl), sent with the same event: existing savegames are
-- subscribed to that event already, and update() only subscribes when there are no subscriptions at all.

local record RedPhaseSettings
	name : string -- "" = default name
	duration : integer
	canSkip : boolean
	minDuration : integer -- nil in settings stored before it existed = mod parameter default
end

local record PhaseNamesState
	nodes : {string : {string}} -- tostring(node entity) -> names by phase index ("" = unnamed)
	redPhase : RedPhaseSettings -- nil = mod parameter defaults
end

local EVENT_ID = "TrafficLightUiEnhancement"
local EVENT_SET_NAMES = "tlueSetNames"

-- either node + names, or redPhase
local record SetNamesParam
	node : integer
	names : {string}
	redPhase : RedPhaseSettings
end

local phaseNamesScript : GameScript<PhaseNamesState> = {
	update = function(_userParams : table, state : GameScriptState<PhaseNamesState>, _dt : number) : any
		if not state:hasEventSubscriptions() then
			state:subscribeToEvent(EVENT_SET_NAMES)
		end
	end,

	handleEvent = function(_userParams : table, state : GameScriptState<PhaseNamesState>, _src : string, id : string, name : string, param : SetNamesParam) : any
		if id ~= EVENT_ID or name ~= EVENT_SET_NAMES or param == nil then
			return
		end

		if param.redPhase ~= nil then
			local r = param.redPhase
			local s = state:get() or {}
			s.redPhase = {
				name = tostring(r.name or ""),
				duration = math.max(1, math.floor(tonumber(r.duration) or 1)),
				canSkip = r.canSkip == true,
				minDuration = r.minDuration ~= nil and math.max(0, math.floor(tonumber(r.minDuration) or 0)) or nil,
			}
			state:set(s)
			return
		end

		if param.node == nil then
			return
		end

		local s = state:get() or {}
		s.nodes = s.nodes or {}

		local names : {string} = {}
		local any = false
		for i, n in ipairs(param.names or {}) do
			names[i] = n
			if n ~= "" then any = true end
		end
		s.nodes[tostring(param.node)] = any and names or nil

		state:set(s)
	end,
}

return phaseNamesScript
