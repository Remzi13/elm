local Vector3 = elm.math.Vector3
local Vector4 = elm.math.Vector4

local Guard = {
    props = {
        speed = 2,
        speed_rotation = 2.8,
        arrive_radius = 0.5,
        slow_radius = 1.5,
        route_name = "",
        wait_time = 1.5,
        view_distance = 6,
        view_angle = math.pi / 2,
        target_name = "thief",
    },
}

local style = { color = Vector4(1, 1, 0.2, 1)}

local function wrap_angle(angle)
    if angle > math.pi then
        return angle - 2 * math.pi
    elseif angle < -math.pi then
        return angle + 2 * math.pi
    else
        return angle
    end
end

local function vector_from_angle(angle)
    return Vector3(math.sin(angle), 0, math.cos(angle))
end

function Guard:on_start()
    if self.route_name == "" then
        print("Guard " .. self.entity.name .. " must have a route_name")
        return
    end
    local route = elm.scene.find(self.route_name)
    if route == nil then
        print("Guard " .. self.entity.name .. ": route '" .. self.route_name .. "' not found")
        return    
    end
    self.route = route:children()
    if #self.route == 0 then
        print("Guard " .. self.entity.name .. ": route '" .. self.route_name .. "' has no points")
        return
    end

    self.target = nil
    if self.target_name == "" then
        print("Guard " .. self.entity.name .. " must have a target_name")        
    else
        self.target = elm.scene.find(self.target_name)
        if self.target == nil then
            print("Guard " .. self.entity.name .. ": target '" .. self.target_name .. "' not found")
        end
    end
    
    self.index = 1
    self.dir = 1
    -- Start from where the guard faces in the scene: its +Z turned by its rotation, back to an angle
    local facing = self.entity.rotation:rotate(Vector3.forward())
    self.angle = math.atan(facing.x, facing.z)
    self.walk = true
    self.waited = 0
end

function Guard:rotate(direction, dt)
    local target_angle = math.atan(direction.x, direction.z)
    local angle_diff = wrap_angle(target_angle - self.angle)
    local turn = elm.math.clamp(angle_diff, -self.speed_rotation * dt, self.speed_rotation * dt)
    self.angle = wrap_angle(self.angle + turn)
    self.entity.rotation = elm.math.Quaternion.from_axis_angle(Vector3.up(), self.angle)
    return angle_diff
end

function Guard:on_update(dt)
    if self.index == nil then
        return    
    end
    local target = self.route[self.index]
    local to_target = (target.position - self.entity.position)
    local direction = (to_target):normalized()

    if self.walk == true then        
        
        if to_target.length < self.arrive_radius then            
            self.index = self.index + self.dir
            self.walk = false
            if self.index > #self.route then
                self.index = #self.route- 1                
                self.dir = -1
            end
            if self.index == 1 then 
                self.index = 1
                self.dir = 1
            end
            
            -- Arrived: stand still from this very frame, no extra turn or step
            self:draw_status()
            return
        end
    
        -- Turn first: how far the target is to the side, then at most one frame of turning towards it
        local angle_diff = self:rotate(direction, dt)
        
        -- Then step where the guard faces now. Two shares of the full speed, each from 0 to 1:
        -- turn_factor: 1 with the point straight ahead, 0 with it to the side or behind
        -- arrive_factor: 1 outside slow_radius, falls linearly to 0 at the point
        local turn_factor = math.max(0, math.cos(angle_diff))
        local arrive_factor = math.min(1, to_target.length / self.slow_radius)
        local speed = self.speed * turn_factor * arrive_factor

        -- Never step further than the point is: no jumping over arrive_radius at any speed or FPS
        local step = math.min(speed * dt, to_target.length)
        local facing = vector_from_angle(self.angle)
        self.entity.position = self.entity.position + facing * step
    else
        if self.waited > self.wait_time then
            self.waited = 0
            self.walk = true
        else
            local angle_diff = self:rotate(direction, dt)
            self.waited = self.waited + dt
        end
    end
    self:draw_status()
    self:draw_view()
end

-- Above the head (the guard is 1.2 m tall): the mode, and how long it has stood in a pause
function Guard:draw_status()
    local text
    if self.walk then
        text = "walk -> point " .. self.index
    else
        text = string.format("wait %.1f / %.1f", self.waited, self.wait_time)
    end
    elm.debug.text(self.entity.position + Vector3(0, 1.8, 0), text, style)
end

function Guard:draw_view()
    -- Everything at one height above the floor, so the lines do not merge with it
    local lift = Vector3(0, 0.5, 0)
    local origin = self.entity.position + lift
    local half = self.view_angle / 2
    local color = { color = Vector4(1, 0.5, 0.5, 1) }

    local left_end = origin + vector_from_angle(self.angle + half) * self.view_distance
    local right_end = origin + vector_from_angle(self.angle - half) * self.view_distance
    elm.debug.line(origin, left_end, color)
    elm.debug.line(origin, right_end, color)

    -- The far edge is an arc of radius view_distance, not a straight line: the range check is a circle.
    -- From the left border to the right one in `count` equal steps; each step is one short line.
    local count = 8
    local step = self.view_angle / count
    local previous = left_end
    for i = 1, count do
        local point = origin + vector_from_angle(self.angle + half - step * i) * self.view_distance
        elm.debug.line(previous, point, color)
        previous = point
    end
end

return Guard