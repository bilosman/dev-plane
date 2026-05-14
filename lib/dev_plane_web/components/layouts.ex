defmodule DevPlaneWeb.Layouts do
  @moduledoc """
  Layout templates used by the dashboard.

  `root.html.heex` owns the document shell and asset tags. `app.html.heex`
  wraps LiveView content inside the browser body.
  """
  use DevPlaneWeb, :html

  embed_templates "layouts/*"
end
