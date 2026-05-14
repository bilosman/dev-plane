defmodule DevPlaneWeb.Endpoint do
  @moduledoc """
  Phoenix endpoint for HTTP, static assets, sessions, and LiveView sockets.

  The endpoint is intentionally small: it serves the compiled dashboard assets,
  connects LiveView clients, and forwards requests into `DevPlaneWeb.Router`.
  """

  use Phoenix.Endpoint, otp_app: :dev_plane

  # LiveView uses this signed cookie session for CSRF and socket connection
  # metadata. DevPlane does not store command-card state in the session.
  @session_options [
    store: :cookie,
    key: "_dev_plane_key",
    signing_salt: System.get_env("DEV_PLANE_SESSION_SIGNING_SALT") || "dev_plane_session_salt",
    same_site: "Lax"
  ]

  socket "/live", Phoenix.LiveView.Socket,
    websocket: [connect_info: [session: @session_options]],
    longpoll: [connect_info: [session: @session_options]]

  # Serve built assets and public files from priv/static.
  plug Plug.Static,
    at: "/",
    from: :dev_plane,
    gzip: false,
    only: DevPlaneWeb.static_paths()

  # Development-only reload plugs keep the dashboard responsive while editing.
  if code_reloading? do
    socket "/phoenix/live_reload/socket", Phoenix.LiveReloader.Socket
    plug Phoenix.LiveReloader
    plug Phoenix.CodeReloader
  end

  plug Plug.RequestId
  plug Plug.Telemetry, event_prefix: [:phoenix, :endpoint]

  plug Plug.Parsers,
    parsers: [:urlencoded, :multipart, :json],
    pass: ["*/*"],
    json_decoder: Phoenix.json_library()

  plug Plug.MethodOverride
  plug Plug.Head
  plug Plug.Session, @session_options
  plug DevPlaneWeb.Router
end
