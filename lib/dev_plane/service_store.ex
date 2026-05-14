defmodule DevPlane.ServiceStore do
  @moduledoc """
  Persists command cards to disk as JSON.

  DevPlane keeps cards intentionally simple and local: no database, no remote
  sync, just a small JSON file under `priv/services.json` by default. Tests can
  pass an explicit path to avoid mutating the user's real card list.
  """

  @path Path.expand("priv/services.json", File.cwd!())

  @doc """
  Loads command cards from `path`.

  Missing files and malformed JSON are treated as an empty card list so the app
  can recover by falling back to its default cards.
  """
  @spec load(Path.t()) :: [map()]
  def load(path \\ path()) do
    with {:ok, body} <- File.read(path),
         {:ok, services} <- Jason.decode(body) do
      Enum.map(services, &normalize/1)
    else
      _ -> []
    end
  end

  @doc """
  Writes `services` to `path` as pretty-printed JSON.

  Only the durable card fields are stored; runtime-only fields such as ports,
  PIDs, and timestamps stay in `DevPlane.ProcessManager`.
  """
  @spec save([map()], Path.t()) :: :ok
  def save(services, path \\ path()) do
    File.mkdir_p!(Path.dirname(path))

    services
    |> Enum.map(&Map.take(&1, [:name, :command, :executable, :args, :cwd]))
    |> Jason.encode!(pretty: true)
    |> then(&File.write!(path, &1))
  end

  defp path do
    Application.get_env(:dev_plane, :service_store_path, @path)
  end

  defp normalize(service) do
    %{
      name: service["name"],
      command: service["command"],
      executable: service["executable"],
      args: service["args"] || [],
      cwd: service["cwd"] || File.cwd!(),
      custom?: Map.get(service, "custom?", false)
    }
  end
end
