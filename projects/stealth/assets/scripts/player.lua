local input = elm.input
local Vector3 = elm.math.Vector3

local Player = {
    props = {
        speed = 6,        
    },
}

function Player:on_start()
    self.collider = self.entity.collider
    if not self.collider then
        print("Player " .. self.entity.name .. " must have a collider")        
    end
end

function Player:on_update(dt)
    local move = self:read_direction()
    if move.length == 0 then
        return
    end
    local direction = move:normalized()
    local step = self.speed * dt
    local position = self.entity.position

    -- Look ahead from where the thief stands now, as far as the body edge will be after this step
    local origin = position + Vector3(0, self.collider.offset.y, 0)
    local reach = step + self.collider.radius
    elm.debug.ray(origin, direction, reach)
    local hit, _, _, distance = elm.physics.raycast(origin, direction, reach, self.entity)

    -- A wall ahead: go only as far as the body edge touches it
    if hit then
        step = math.max(0, distance - self.collider.radius)
    end
    local angle = math.atan(direction.x, direction.z)
    local rotation = elm.math.Quaternion.from_axis_angle(Vector3.up(), angle)
    self.entity.position = position + direction * step
    self.entity.rotation = rotation
end

function Player:read_direction()
    local forward = elm.camera.forward()
    local right = elm.camera.right()
    forward.y, right.y = 0, 0
    -- The camera looks down at 75 degrees, so its forward is short after dropping y: bring both to length 1
    forward = forward:normalized()
    right = right:normalized()
    local ahead = input.axis("MoveForward")
    local side = input.axis("MoveRight")
    if input.is_down(input.key.Up) then ahead = ahead + 1 end
    if input.is_down(input.key.Down) then ahead = ahead - 1 end
    if input.is_down(input.key.Right) then side = side + 1 end
    if input.is_down(input.key.Left) then side = side - 1 end
    return forward * ahead + right * side
end

return Player
