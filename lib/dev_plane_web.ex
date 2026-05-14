defmodule DevPlaneWeb do
  @moduledoc """
  Shared web interface definitions for DevPlane.

  Phoenix modules call this with `use DevPlaneWeb, :live_view`,
  `use DevPlaneWeb, :router`, and similar entrypoints. Each branch imports only
  the helpers needed for that kind of web module.

  The module also keeps tiny presentation helpers, such as log highlighting,
  near the HEEx layer rather than in the process-management domain.
  """

  @doc """
  Returns static path groups exposed by the endpoint and verified routes.
  """
  def static_paths, do: ~w(assets fonts images favicon.ico robots.txt)

  @doc """
  Imports the Phoenix router stack used by `DevPlaneWeb.Router`.
  """
  def router do
    quote do
      use Phoenix.Router, helpers: false

      # Import common connection and controller functions to use in pipelines
      import Plug.Conn
      import Phoenix.Controller
      import Phoenix.LiveView.Router
    end
  end

  @doc """
  Imports the Phoenix channel stack.

  DevPlane does not currently define channels directly, but keeping this branch
  makes the web boundary complete for future socket features.
  """
  def channel do
    quote do
      use Phoenix.Channel
    end
  end

  @doc """
  Imports the Phoenix controller stack.

  The current app is LiveView-first, but controller support remains available
  for future JSON or health-check endpoints.
  """
  def controller do
    quote do
      use Phoenix.Controller,
        formats: [:html, :json],
        layouts: [html: DevPlaneWeb.Layouts]

      import Plug.Conn

      unquote(verified_routes())
    end
  end

  @doc """
  Imports the Phoenix LiveView stack and DevPlane HTML helpers.
  """
  def live_view do
    quote do
      use Phoenix.LiveView,
        layout: {DevPlaneWeb.Layouts, :app}

      unquote(html_helpers())
    end
  end

  @doc """
  Imports the Phoenix LiveComponent stack and DevPlane HTML helpers.
  """
  def live_component do
    quote do
      use Phoenix.LiveComponent

      unquote(html_helpers())
    end
  end

  @doc """
  Imports Phoenix component helpers used by layout modules and templates.
  """
  def html do
    quote do
      use Phoenix.Component

      # Import convenience functions from controllers
      import Phoenix.Controller,
        only: [get_csrf_token: 0, view_module: 1, view_template: 1]

      # Include general helpers for rendering HTML
      unquote(html_helpers())
    end
  end

  defp html_helpers do
    quote do
      # HTML escaping functionality
      import Phoenix.HTML

      # Shortcut for generating JS commands
      alias Phoenix.LiveView.JS

      @doc """
      Highlights well-known service labels and URLs inside escaped log lines.

      The helper escapes the original log first, then applies a small set of
      presentation-only replacements. That keeps command output safe to render
      while still making the live log panel easier to scan.
      """
      def color_log(log) do
        Phoenix.HTML.raw(
          log
          |> Phoenix.HTML.html_escape()
          |> Phoenix.HTML.safe_to_string()
          |> String.replace("[backend]", "<span class='text-purple-400'>[backend]</span>")
          |> String.replace("[frontend]", "<span class='text-purple-400'>[frontend]</span>")
          |> String.replace("[redis]", "<span class='text-purple-400'>[redis]</span>")
          |> String.replace("[postgres]", "<span class='text-purple-400'>[postgres]</span>")
          |> String.replace(
            "http://localhost:4000",
            "<span class='text-green-400'>http://localhost:4000</span>"
          )
          |> String.replace(
            "http://localhost:5173/",
            "<span class='text-blue-400 underline'>http://localhost:5173/</span>"
          )
          |> String.replace("ready", "<span class='text-green-400'>ready</span>")
        )
      end

      # Routes generation with the ~p sigil
      unquote(verified_routes())
    end
  end

  @doc """
  Configures Phoenix verified routes for DevPlane.
  """
  def verified_routes do
    quote do
      use Phoenix.VerifiedRoutes,
        endpoint: DevPlaneWeb.Endpoint,
        router: DevPlaneWeb.Router,
        statics: DevPlaneWeb.static_paths()
    end
  end

  @doc "Dispatches `use DevPlaneWeb, which` to the matching web stack."
  defmacro __using__(which) when is_atom(which) do
    apply(__MODULE__, which, [])
  end
end
