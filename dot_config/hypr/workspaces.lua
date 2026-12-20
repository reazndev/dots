-- Route workspaces on startup, reload, and monitor hotplug.
local laptop_name = "eDP-1"
local rules = {}
local topology = nil

local function monitors()
    local laptop = hl.get_monitor(laptop_name)
    local external = nil
    for _, monitor in ipairs(hl.get_monitors()) do
        if monitor.name ~= laptop_name and not monitor.is_mirror then
            if not external or monitor.name == "HDMI-A-1"
                or (external.name ~= "HDMI-A-1" and monitor.name < external.name) then
                external = monitor
            end
        end
    end
    return laptop, external
end

local function apply()
    local laptop, external = monitors()
    local primary = external or laptop
    if not primary then return end
    local secondary = laptop or primary
    local current = primary.name .. ":" .. secondary.name
    if topology == current then return end
    topology = current

    for _, rule in ipairs(rules) do rule:set_enabled(false) end
    rules = {}
    local targets = {}
    for id = 1, 10 do
        local target = (id <= 4 or id == 10) and primary or secondary
        targets[tostring(id)] = target
        rules[#rules + 1] = hl.workspace_rule({
            workspace = tostring(id),
            monitor = target.name,
            default = id == 1 or (id == 5 and secondary.name ~= primary.name),
        })
    end

    -- Move existing workspaces as well as routing newly created ones.
    for _, workspace in ipairs(hl.get_workspaces()) do
        local target = targets[tostring(workspace.id)]
        if target and workspace.monitor and workspace.monitor.name ~= target.name then
            hl.dispatch(hl.dsp.workspace.move({ workspace = workspace, monitor = target.name }))
        end
    end
end

hl.on("hyprland.start", apply)
hl.on("config.reloaded", apply)
hl.on("monitor.layout_changed", apply)
apply()

