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
        eye_height = 1.0,
        chase_speed = 3.5,
        catch_radius = 0.8,
    },
}

local style = { color = Vector4(1, 1, 0.2, 1)}
local view_style = { color = Vector4(1, 0.5, 0.5, 1) }   -- view cone while the target is not seen
local see_style = { color = Vector4(1, 0.1, 0.1, 1) }    -- view cone while it is
local see_color = Vector4(0.55, 0.20, 0.25, 1)           -- tint of the guard model while it chases
local caught_color = Vector4(0.15, 0.15, 0.15, 1)        -- tint of the guard model once it has caught the target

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

local states = {}

states.idle = {
    enter  = function(self) self.waited = 0 end,
    update = function(self, dt)
        if self.sees_target then
            self:change_state("chase")
            return
        end
        if self.waited > self.wait_time then
            self:change_state("walk")
            return
        end
        -- Turn on the spot towards the next point, so the guard sets off facing it
        local to_point = self.route[self.index].position - self.entity.position
        self:rotate(to_point:normalized(), dt)
        self.waited = self.waited + dt
    end,
    exit   = function(self) end,
}

states.walk = {
    enter  = function(self) end,
    update = function(self, dt)
        if self.sees_target then
            self:change_state("chase")
            return
        end

        local point = self.route[self.index].position
        local distance = ((point - self.entity.position) * Vector3(1, 0, 1)).length
        if distance < self.arrive_radius then
            self.index = self.index + self.dir
            if self.index > #self.route then
                self.index = #self.route - 1
                self.dir = -1
            end
            if self.index == 1 then
                self.dir = 1
            end
            self:change_state("idle")
            return
        end

        -- arrive_factor: 1 outside slow_radius, falls linearly to 0 at the point, so the guard stops softly
        local arrive_factor = math.min(1, distance / self.slow_radius)
        self:move_to(point, self.speed * arrive_factor, dt)
    end,
    exit   = function(self) end,
}

states.chase = {
    enter  = function(self) self.entity.color = see_color end,
    update = function(self, dt)
        local thief = self.target.position
        local distance = ((thief - self.entity.position) * Vector3(1, 0, 1)).length
        if distance < self.catch_radius then
            self:change_state("caught")
            return
        end
        -- Lost sight: back to what the guard did before the chase; self.index still names its point
        if not self.sees_target then
            self:change_state(self.prev_state)
            return
        end
        -- No slowing down near the thief: the chase has to reach it, not stop softly next to it
        self:move_to(thief, self.chase_speed, dt)
        elm.debug.line(self.entity.position, thief, see_style)
    end,
    exit   = function(self) self.entity.color = self.base_color end,
}

-- The end of this guard's game: it stands still, the other guards go on
states.caught = {
    enter  = function(self) self.entity.color = caught_color end,
    update = function(self, dt) end,
    exit   = function(self) end,
}

-- Turn towards a position and step where the guard faces now, at most `speed` m/s.
-- The caller decides the speed: slowing down near the position is its business, not this method's.
function Guard:move_to(position, speed, dt)
    local to_position = (position - self.entity.position) * Vector3(1, 0, 1)

    -- Turn first: how far the position is to the side, then at most one frame of turning towards it
    local angle_diff = self:rotate(to_position:normalized(), dt)

    -- turn_factor: 1 with the position straight ahead, 0 with it to the side or behind
    local turn_factor = math.max(0, math.cos(angle_diff))

    -- Never step further than the position is: no jumping over it at any speed or FPS
    local step = math.min(speed * turn_factor * dt, to_position.length)
    self.entity.position = self.entity.position + vector_from_angle(self.angle) * step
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
    -- The ray aims at the middle of the target's collider; a target without one is aimed at its feet
    self.target_height = 0
    if self.target ~= nil and self.target.collider ~= nil then
        self.target_height = self.target.collider.offset.y
    end
    
    self.index = 1
    self.dir = 1
    -- Start from where the guard faces in the scene: its +Z turned by its rotation, back to an angle
    local facing = self.entity.rotation:rotate(Vector3.forward())
    self.angle = math.atan(facing.x, facing.z)
    self.sees_target = false
    -- The colour the guard has in the scene: it comes back when the chase ends
    self.base_color = self.entity.color
    self.state = "walk"
    self.prev_state = "walk"
    self.state_time = 0
    states[self.state].enter(self)
end

-- The only way to switch states: exit of the old one, then enter of the new one, and one line in the log
function Guard:change_state(name)
    if states[name] == nil then
        print("Guard " .. self.entity.name .. ": no state '" .. tostring(name) .. "'")
        return
    end
    print(self.entity.name .. ": " .. self.state .. " -> " .. name)
    states[self.state].exit(self)
    self.prev_state = self.state
    self.state = name
    self.state_time = 0
    states[name].enter(self)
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
    -- Look first, once per frame: movement, colour and drawing all read this result
    self.sees_target = self:can_see()

    self.state_time = self.state_time + dt
    states[self.state].update(self, dt)

    self:show()
end

-- What the guard shows every frame: the text above it and the view cone. The colour is set by the states
function Guard:show()
    self:draw_status()
    self:draw_view()
end

-- Above the head (the guard is 1.2 m tall): the state, how long the guard is in it, and state details
function Guard:draw_status()
    local text = string.format("%s %.1f", self.state, self.state_time)
    if self.state == "walk" then
        text = text .. " -> point " .. self.index
    elseif self.state == "idle" then
        text = text .. string.format(" / %.1f", self.wait_time)
    end
    if self.sees_target then
        text = text .. " SEE"
    end
    elm.debug.text(self.entity.position + Vector3(0, 1.8, 0), text, style)
end

function Guard:draw_view()
    -- Everything at one height above the floor, so the lines do not merge with it
    local lift = Vector3(0, 0.5, 0)
    local origin = self.entity.position + lift
    local half = self.view_angle / 2
    local color = self.sees_target and see_style or view_style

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

function Guard:can_see()
    if self.target == nil then
        return false
    end
    local offset = self.target.position - self.entity.position
    -- Multiplying by (1, 0, 1) drops the height: range and angle are checked on the floor plane
    local to_target = offset * Vector3(1, 0, 1)
    if to_target.length > self.view_distance then
        return false
    end

    local look = vector_from_angle(self.angle)
    local facing_dot = look:dot(to_target:normalized())
    if facing_dot < math.cos(self.view_angle / 2) then
        return false
    end

    -- From the guard's eyes to the middle of the target: a ray direction is always end minus start
    local eye = self.entity.position + Vector3(0, self.eye_height, 0)
    local aim = self.target.position + Vector3(0, self.target_height, 0)
    local sight = aim - eye
    local hit = elm.physics.raycast(eye, sight, sight.length, self.entity)
    return hit == self.target
end

return Guard