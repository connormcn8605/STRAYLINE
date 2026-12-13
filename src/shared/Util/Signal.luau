--!strict
-- Minimal signal for module-to-module events (no BindableEvents, no _G).

export type Connection = { Disconnect: (self: Connection) -> () }

export type Signal<T...> = {
	Connect: (self: Signal<T...>, fn: (T...) -> ()) -> Connection,
	Once: (self: Signal<T...>, fn: (T...) -> ()) -> Connection,
	Fire: (self: Signal<T...>, T...) -> (),
	DisconnectAll: (self: Signal<T...>) -> (),
}

local Signal = {}

function Signal.new<T...>(): Signal<T...>
	local handlers: { [number]: (T...) -> () } = {}
	local nextId = 0
	local self = {}

	function self.Connect(_: any, fn: (T...) -> ()): Connection
		nextId += 1
		local id = nextId
		handlers[id] = fn
		local conn = {}
		function conn.Disconnect(_: any)
			handlers[id] = nil
		end
		return conn :: any
	end

	function self.Once(s: any, fn: (T...) -> ()): Connection
		local conn: Connection
		conn = s:Connect(function(...: T...)
			conn:Disconnect()
			fn(...)
		end)
		return conn
	end

	function self.Fire(_: any, ...: T...)
		-- snapshot so handlers can disconnect during dispatch
		local list = table.clone(handlers)
		for _, fn in list do
			task.spawn(fn, ...)
		end
	end

	function self.DisconnectAll(_: any)
		table.clear(handlers)
	end

	return self :: any
end

return Signal
