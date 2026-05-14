defmodule DevPlaneWeb.Router do
  @moduledoc """
  Routes browser traffic to the DevPlane dashboard.

  The app currently exposes a single LiveView at `/`; all command-card actions
  happen over that LiveView session.
  """

  use DevPlaneWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {DevPlaneWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  scope "/", DevPlaneWeb do
    pipe_through :browser

    live "/", DashboardLive
  end
end
