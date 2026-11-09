--!strict
local RunService = game:GetService("RunService")

local Hitbox = {}
Hitbox.__index = Hitbox

export type HitboxSettings = {
	CFrame: CFrame,
	Size: Vector3,
	OverlapParams: OverlapParams,
	Duration: number?,
	-- Opcional: devuelve el CFrame de cada frame (p. ej. delante del personaje) o nil para
	-- terminar antes de tiempo.
	Follow: (() -> CFrame?)?,
}

export type HitboxInstance = typeof(setmetatable(
	{} :: {
		_connection: RBXScriptConnection?,
		_hitTargets: { [Instance]: boolean },
		_lifetime: number,
		_duration: number,
		_follow: (() -> CFrame?)?,
		_stopped: boolean,

		CFrame: CFrame,
		Size: Vector3,
		OverlapParams: OverlapParams,

		OnHit: BindableEvent,
	}, Hitbox
	))

function Hitbox.new(settings: HitboxSettings): HitboxInstance
	return setmetatable({
		_connection = nil,
		_hitTargets = {},
		_lifetime = 0,
		_duration = settings.Duration or 0.5,
		_follow = settings.Follow,
		_stopped = false,

		CFrame = settings.CFrame,
		Size = settings.Size,
		OverlapParams = settings.OverlapParams,

		OnHit = Instance.new("BindableEvent"),
	}, Hitbox)
end

function Hitbox.UpdatePosition(self: HitboxInstance, newCFrame: CFrame)
	self.CFrame = newCFrame
end

function Hitbox.Start(self: HitboxInstance)
	if self._connection or self._stopped then return end

	self._connection = RunService.Heartbeat:Connect(function(dt: number)
		self._lifetime += dt
		if self._lifetime >= self._duration then
			self:Stop()
			return
		end

		local follow = self._follow
		if follow then
			local newCFrame = follow()
			if not newCFrame then
				self:Stop()
				return
			end
			self.CFrame = newCFrame
		end

		local parts = workspace:GetPartBoundsInBox(self.CFrame, self.Size, self.OverlapParams)

		for _, part in parts do
			local model = part:FindFirstAncestorOfClass("Model")
			if not model then continue end

			local humanoid = model:FindFirstChildOfClass("Humanoid")
			if humanoid and humanoid.Health > 0 and not self._hitTargets[model] then
				self._hitTargets[model] = true
				self.OnHit:Fire(model, humanoid)
			end
		end
	end)
end

function Hitbox.Stop(self: HitboxInstance)
	if self._stopped then return end
	self._stopped = true

	if self._connection then
		self._connection:Disconnect()
		self._connection = nil
	end

	self.OnHit:Destroy()
	table.clear(self._hitTargets)
end

return Hitbox
