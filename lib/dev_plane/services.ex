defmodule DevPlane.Services do
  @moduledoc """
  Builds and validates command cards for DevPlane.

  A card is the saved description of a local program DevPlane can start. The
  module converts form input into a structured executable, arguments, and
  working directory so process launching can avoid `sh -c` style shell
  execution.
  """

  @typedoc "A command card that DevPlane can display, edit, and launch."
  @type card :: %{
          name: String.t(),
          command: String.t(),
          executable: String.t(),
          args: [String.t()],
          cwd: String.t()
        }

  @app_root File.cwd!()

  @default_services [
    %{
      name: "server",
      command: "python3 -m http.server 8899",
      executable: "python3",
      args: ["-m", "http.server", "8899"],
      cwd: @app_root
    },
    %{
      name: "website",
      command: "npm run dev",
      executable: "npm",
      args: ["run", "dev"],
      cwd: Path.join(@app_root, "assets")
    },
    %{
      name: "postgres",
      command: "docker compose up db",
      executable: "docker",
      args: ["compose", "up", "db"],
      cwd: @app_root
    },
    %{
      name: "custom command",
      command: "echo hello world",
      executable: "echo",
      args: ["hello", "world"],
      cwd: @app_root
    }
  ]

  @doc """
  Returns the first-run cards shown when no saved card file exists.

  These cards are intentionally ordinary cards. Once persisted, the user may
  edit or remove all of them from the UI.
  """
  @spec defaults() :: [card()]
  def defaults, do: @default_services

  @doc """
  Validates user input and returns a normalized command card.

  `existing_services` is used to prevent duplicate names. `original_name` is
  passed during edits so a card can keep its current name without tripping the
  duplicate-name check.
  """
  @spec build_card(map(), [card()], String.t() | nil) :: {:ok, card()} | {:error, String.t()}
  def build_card(attrs, existing_services, original_name \\ nil) do
    with {:ok, name} <- validate_name(attrs["name"], existing_services, original_name),
         {:ok, command, command_parts} <- parse_command(attrs["command"]),
         {:ok, cwd} <- validate_cwd(attrs["cwd"]) do
      [executable | args] = command_parts

      {:ok,
       %{
         name: name,
         command: command,
         executable: executable,
         args: args,
         cwd: cwd
       }}
    end
  end

  defp validate_name(name, existing_services, original_name) do
    name = name |> to_string() |> String.trim()

    cond do
      name == "" ->
        {:error, "name is required"}

      String.length(name) > 32 ->
        {:error, "name must be 32 characters or fewer"}

      Enum.any?(existing_services, &(&1.name == name and &1.name != original_name)) ->
        {:error, "a card named #{name} already exists"}

      true ->
        {:ok, name}
    end
  end

  defp parse_command(command) do
    command = command |> to_string() |> String.trim()

    parts =
      command
      |> OptionParser.split()

    case parts do
      [] -> {:error, "command is required"}
      [executable | _] -> validate_executable(command, parts, executable)
    end
  rescue
    _error -> {:error, "command could not be parsed"}
  end

  defp validate_executable(command, parts, executable) do
    cond do
      executable == "" ->
        {:error, "command is required"}

      String.contains?(executable, "/") and File.exists?(executable) ->
        {:ok, command, parts}

      System.find_executable(executable) ->
        {:ok, command, parts}

      true ->
        {:error, "executable not found: #{executable}"}
    end
  end

  defp validate_cwd(cwd) do
    cwd =
      case cwd |> to_string() |> String.trim() do
        "" -> @app_root
        path -> Path.expand(path, @app_root)
      end

    if File.dir?(cwd), do: {:ok, cwd}, else: {:error, "working directory does not exist"}
  end
end
