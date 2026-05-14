defmodule DevPlane.Application do
  @moduledoc """
  OTP application entrypoint for DevPlane.

  The supervision tree keeps PubSub, the process manager, and the Phoenix
  endpoint alive. `DevPlane.ProcessManager` is supervised here so command cards
  and their owned OS process state are shared across LiveView connections.
  """

  use Application

  @impl true
  @doc false
  def start(_type, _args) do
    children = [
      {Phoenix.PubSub, name: DevPlane.PubSub},
      DevPlane.ProcessManager,
      DevPlaneWeb.Endpoint
    ]

    opts = [strategy: :one_for_one, name: DevPlane.Supervisor]
    Supervisor.start_link(children, opts)
  end

  @impl true
  @doc false
  def config_change(changed, _new, removed) do
    DevPlaneWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
