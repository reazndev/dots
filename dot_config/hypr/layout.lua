-- Switch between the dwindle and master layouts. The choice is saved so a config reload keeps it,
-- and every switch sends a "layout" custom event so the quickshell bar button can follow.

local state_path = (os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/hypr/layout"
local layouts = { dwindle = true, master = true }

local function current()
    return hl.get_config("general.layout")
end

local function saved()
    local file = io.open(state_path)
    if not file then return nil end
    local name = file:read("*l")
    file:close()
    return layouts[name] and name or nil
end

local function set(name)
    hl.config({ general = { layout = name } })
    os.execute("mkdir -p '" .. state_path:match("(.*)/") .. "'")
    local file = io.open(state_path, "w")
    if file then
        file:write(name, "\n")
        file:close()
    end
    hl.dispatch(hl.dsp.event("layout," .. name))
end

-- Global, so the bar can run `hyprctl eval 'toggle_layout()'`.
function toggle_layout()
    set(current() == "master" and "dwindle" or "master")
end

local initial = saved()
if initial then hl.config({ general = { layout = initial } }) end

return {
    toggle = toggle_layout,
    -- A bind action that depends on the layout, e.g. { master = ..., dwindle = ... }.
    -- A layout without an entry does nothing.
    per_layout = function(actions)
        return function()
            local action = actions[current()]
            if action then hl.dispatch(action) end
        end
    end,
}
