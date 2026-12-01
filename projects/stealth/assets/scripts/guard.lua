local Vector3 = elm.math.Vector3
local Vector4 = elm.math.Vector4

local Guard = {
    props = {
        speed = 2,
        speed_rotation = 2.8,
        arrive_radius = 0.5,
        slow_radius = 0.05,
        route_name = "",
    },
}

local function wrap_angle(angle)
    if angle > math.pi then
        return angle - 2 * math.pi
    elseif angle < -math.pi then
        return angle + 2 * math.pi
    else
        return angle
    end
end

function Guard:on_start()
    if self.route_name == "" then
        print("Guard " .. self.entity.name .. " must have a route_name")
        return
    end
    local route = elm.scene.find(self.route_name)
    if route == nil then
        print("Route don`t find")
        return    
    end
    self.route = route:children()
    if #self.route == 0 then
        print("Empty route.")
        return
    end
        
    self.index = 1
    -- Start from where the guard faces in the scene: its +Z turned by its rotation, back to an angle
    local facing = self.entity.rotation:rotate(Vector3.forward())
    self.angle = math.atan(facing.x, facing.z)
    self.walk = true    
end

function Guard:on_update(dt)
    if self.index == nil then
        return    
    end
    local style = { color = Vector4(1, 1, 0.2, 1)}
    elm.debug.text(self.entity.position, " Mode " .. tostring(self.walk), style) 
    if self.walk == true then
        local target = self.route[self.index]
        local to_target = (target.position - self.entity.position)
        local direction = (to_target):normalized()
        if to_target.length < self.arrive_radius then
            if self.index == 2 then
                self.walk = false
            end
            self.index = self.index + 1
               
            if self.index > #self.route then
                self.index = 1                       
            end        
        end
    
        -- Turn first: how far the target is to the side, then at most one frame of turning towards it
        local target_angle = math.atan(direction.x, direction.z)
        local angle_diff = wrap_angle(target_angle - self.angle)
        local turn = elm.math.clamp(angle_diff, -self.speed_rotation * dt, self.speed_rotation * dt)
        self.angle = wrap_angle(self.angle + turn)
        self.entity.rotation = elm.math.Quaternion.from_axis_angle(Vector3.up(), self.angle)

        -- Then step where the guard faces now
        local facing = Vector3(math.sin(self.angle), 0, math.cos(self.angle))
        self.entity.position = self.entity.position + facing * math.max(0, math.cos(angle_diff)) * self.speed * dt
    end
end

return Guard