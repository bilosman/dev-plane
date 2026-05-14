defmodule DevPlane.ProcessManager do
  @moduledoc """
  Owns command cards and their local OS processes.

  This GenServer is the safety boundary between LiveView events and the host
  operating system. The UI may ask to add, edit, start, stop, restart, or remove
  a named card, but the actual executable, arguments, working directory, port,
  PID, and log stream are all managed here.
  """

  use GenServer

  alias DevPlane.ServiceStore
  alias DevPlane.Services

  @topic "processes"
  @max_logs 300

  @doc """
  Starts the process manager.

  Options:

    * `:name` - registered GenServer name, or `nil` for an unregistered test
      process.
    * `:services` - initial card list. When omitted, cards are loaded from
      `DevPlane.ServiceStore`.
    * `:persist?` - whether add/edit/remove operations write to disk.
  """
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts) do
    gen_server_opts =
      case Keyword.get(opts, :name, __MODULE__) do
        nil -> []
        name -> [name: name]
      end

    GenServer.start_link(__MODULE__, opts, gen_server_opts)
  end

  @doc """
  Subscribes the caller to card and process-state broadcasts.

  Subscribers receive `{:processes_changed, snapshot}` messages.
  """
  @spec subscribe() :: :ok | {:error, term()}
  def subscribe do
    Phoenix.PubSub.subscribe(DevPlane.PubSub, @topic)
  end

  @doc "Returns the current command cards."
  @spec services(GenServer.server()) :: [map()]
  def services(server \\ __MODULE__), do: GenServer.call(server, :services)

  @doc """
  Returns the public state used by the dashboard.

  The snapshot includes cards, visible process metadata, and recent logs. It
  deliberately omits Erlang port handles.
  """
  @spec snapshot(GenServer.server()) :: %{services: [map()], running: map(), logs: [String.t()]}
  def snapshot(server \\ __MODULE__) do
    GenServer.call(server, :snapshot)
  end

  @doc "Starts the named card if it exists and is not already running."
  @spec start(String.t(), GenServer.server()) :: :ok | {:error, term()}
  def start(name, server \\ __MODULE__) do
    GenServer.call(server, {:start, name})
  end

  @doc "Stops the named card if DevPlane currently owns a running process for it."
  @spec stop(String.t(), GenServer.server()) :: :ok
  def stop(name, server \\ __MODULE__) do
    GenServer.call(server, {:stop, name})
  end

  @doc "Stops and then starts the named card."
  @spec restart(String.t(), GenServer.server()) :: :ok
  def restart(name, server \\ __MODULE__) do
    GenServer.call(server, {:restart, name})
  end

  @doc "Clears the in-memory log buffer."
  @spec clear_logs(GenServer.server()) :: :ok
  def clear_logs(server \\ __MODULE__) do
    GenServer.call(server, :clear_logs)
  end

  @doc """
  Adds a new command card from form attributes.

  The card is validated by `DevPlane.Services.build_card/3` before it is stored.
  """
  @spec add_service(map(), GenServer.server()) :: :ok | {:error, term()}
  def add_service(attrs, server \\ __MODULE__) do
    GenServer.call(server, {:add_service, attrs})
  end

  @doc """
  Updates an existing command card.

  Running cards must be stopped first so the visible command always matches what
  DevPlane would launch next.
  """
  @spec update_service(String.t(), map(), GenServer.server()) :: :ok | {:error, term()}
  def update_service(name, attrs, server \\ __MODULE__) do
    GenServer.call(server, {:update_service, name, attrs})
  end

  @doc """
  Removes a command card.

  If the card is running, DevPlane first tries to stop the owned process and
  only removes the card after the process has left the running state.
  """
  @spec remove_service(String.t(), GenServer.server()) :: :ok | {:error, term()}
  def remove_service(name, server \\ __MODULE__) do
    GenServer.call(server, {:remove_service, name})
  end

  @impl true
  def init(opts) do
    services = Keyword.get(opts, :services) || load_services()

    {:ok,
     %{services: services, running: %{}, logs: [], persist?: Keyword.get(opts, :persist?, true)}}
  end

  @impl true
  def handle_call(:services, _from, state) do
    state = ensure_services(state)
    {:reply, state.services, state}
  end

  def handle_call(:snapshot, _from, state) do
    state = ensure_services(state)
    {:reply, public_state(state), state}
  end

  def handle_call({:start, name}, _from, state) do
    state = ensure_services(state)

    case do_start(name, state) do
      {:ok, next} ->
        broadcast(next)
        {:reply, :ok, next}

      {:error, reason, next} ->
        broadcast(next)
        {:reply, {:error, reason}, next}
    end
  end

  def handle_call({:stop, name}, _from, state) do
    state = ensure_services(state)
    next = do_stop(state, name)
    broadcast(next)
    {:reply, :ok, next}
  end

  def handle_call({:restart, name}, _from, state) do
    state
    |> ensure_services()
    |> do_stop(name)
    |> then(fn stopped ->
      case do_start(name, append_log(stopped, name, "restarting...")) do
        {:ok, next} -> next
        {:error, _reason, next} -> next
      end
    end)
    |> tap(&broadcast/1)
    |> then(&{:reply, :ok, &1})
  end

  def handle_call(:clear_logs, _from, state) do
    state = ensure_services(state)
    next = %{state | logs: []}
    broadcast(next)
    {:reply, :ok, next}
  end

  def handle_call({:add_service, attrs}, _from, state) do
    state = ensure_services(state)

    case Services.build_card(attrs, state.services) do
      {:ok, service} ->
        services = state.services ++ [service]
        save_services(state, services)

        next =
          state
          |> Map.put(:services, services)
          |> append_log("system", "added #{service.name}")

        broadcast(next)
        {:reply, :ok, next}

      {:error, reason} ->
        next = append_log(state, "system", "card not added: #{reason}")
        broadcast(next)
        {:reply, {:error, reason}, next}
    end
  end

  def handle_call({:update_service, name, attrs}, _from, state) do
    state = ensure_services(state)

    cond do
      Map.has_key?(state.running, name) ->
        next = append_log(state, name, "stop before editing")
        broadcast(next)
        {:reply, {:error, :running}, next}

      is_nil(get_service(state, name)) ->
        next = append_log(state, name, "card not found")
        broadcast(next)
        {:reply, {:error, :not_found}, next}

      true ->
        case Services.build_card(attrs, state.services, name) do
          {:ok, updated} ->
            services =
              Enum.map(state.services, fn service ->
                if service.name == name, do: updated, else: service
              end)

            save_services(state, services)

            next =
              state
              |> Map.put(:services, services)
              |> append_log("system", "updated #{name}")

            broadcast(next)
            {:reply, :ok, next}

          {:error, reason} ->
            next = append_log(state, "system", "card not updated: #{reason}")
            broadcast(next)
            {:reply, {:error, reason}, next}
        end
    end
  end

  def handle_call({:remove_service, name}, _from, state) do
    state = ensure_services(state)
    service = get_service(state, name)

    cond do
      is_nil(service) ->
        next = append_log(state, name, "card not found")
        broadcast(next)
        {:reply, {:error, :not_found}, next}

      true ->
        stopped = if Map.has_key?(state.running, name), do: do_stop(state, name), else: state

        if Map.has_key?(stopped.running, name) do
          next = append_log(stopped, name, "remove cancelled")
          broadcast(next)
          {:reply, {:error, :running}, next}
        else
          services = Enum.reject(stopped.services, &(&1.name == name))
          save_services(stopped, services)

          next =
            stopped
            |> Map.put(:services, services)
            |> append_log("system", "removed #{name}")

          broadcast(next)
          {:reply, :ok, next}
        end
    end
  end

  @impl true
  def handle_info({port, {:data, data}}, state) do
    state = ensure_services(state)

    case service_name_for_port(state, port) do
      nil ->
        {:noreply, state}

      name ->
        next =
          data
          |> String.split(~r/\R/, trim: true)
          |> Enum.reduce(state, fn line, acc -> append_log(acc, name, line) end)

        broadcast(next)
        {:noreply, next}
    end
  end

  def handle_info({port, {:exit_status, status}}, state) do
    state = ensure_services(state)

    case service_name_for_port(state, port) do
      nil ->
        {:noreply, state}

      name ->
        next =
          state
          |> put_in([:running], Map.delete(state.running, name))
          |> append_log(name, "exited with status #{status}")

        broadcast(next)
        {:noreply, next}
    end
  end

  def handle_info(_message, state), do: {:noreply, state}

  defp ensure_services(state) do
    Map.put_new_lazy(state, :services, &load_services/0)
    |> Map.put_new(:persist?, true)
  end

  defp do_start(name, state) do
    cond do
      Map.has_key?(state.running, name) ->
        {:ok, append_log(state, name, "already running")}

      service = get_service(state, name) ->
        launch(service, state)

      true ->
        {:error, :unknown_service, append_log(state, name, "blocked unknown service")}
    end
  end

  defp launch(service, state) do
    case System.find_executable(service.executable) do
      nil ->
        {:error, :missing_executable,
         append_log(state, service.name, "missing executable: #{service.executable}")}

      executable ->
        port =
          Port.open({:spawn_executable, executable}, [
            :binary,
            :exit_status,
            :stderr_to_stdout,
            {:args, service.args},
            {:cd, service.cwd}
          ])

        os_pid = os_pid(port)

        running =
          Map.put(state.running, service.name, %{
            port: port,
            os_pid: os_pid,
            started_at: DateTime.utc_now(),
            service: service
          })

        next =
          state
          |> Map.put(:running, running)
          |> append_log(service.name, "started #{service.command}")

        {:ok, next}
    end
  rescue
    error ->
      {:error, :launch_failed,
       append_log(state, service.name, "failed to start: #{Exception.message(error)}")}
  end

  defp do_stop(state, name) do
    case Map.fetch(state.running, name) do
      {:ok, process} ->
        case terminate(process) do
          :ok ->
            state
            |> put_in([:running], Map.delete(state.running, name))
            |> append_log(name, "stopped")

          {:error, reason} ->
            append_log(state, name, "stop failed: #{reason}")
        end

      :error ->
        append_log(state, name, "not running")
    end
  end

  defp terminate(%{os_pid: os_pid, port: port}) do
    if is_integer(os_pid) do
      signal(os_pid, "TERM")

      unless wait_until_stopped(os_pid, 20) do
        signal(os_pid, "KILL")
        wait_until_stopped(os_pid, 10)
      end
    end

    close_port(port)
    :ok
  rescue
    error -> {:error, Exception.message(error)}
  end

  defp close_port(port) do
    Port.close(port)
  rescue
    ArgumentError -> :ok
    ErlangError -> :ok
  end

  defp signal(os_pid, signal) do
    case System.cmd("kill", ["-#{signal}", Integer.to_string(os_pid)], stderr_to_stdout: true) do
      {_output, 0} -> :ok
      {output, _status} -> {:error, String.trim(output)}
    end
  end

  defp wait_until_stopped(os_pid, attempts) do
    Enum.reduce_while(1..attempts, false, fn _attempt, _stopped? ->
      if alive?(os_pid) do
        Process.sleep(100)
        {:cont, false}
      else
        {:halt, true}
      end
    end)
  end

  defp alive?(os_pid) do
    case System.cmd("kill", ["-0", Integer.to_string(os_pid)], stderr_to_stdout: true) do
      {_output, 0} -> true
      _ -> false
    end
  end

  defp service_name_for_port(state, port) do
    Enum.find_value(state.running, fn {name, process} ->
      if process.port == port, do: name
    end)
  end

  defp public_state(state) do
    %{
      services: state.services,
      running:
        Map.new(state.running, fn {name, process} ->
          {name, Map.take(process, [:os_pid, :started_at])}
        end),
      logs: state.logs
    }
  end

  defp broadcast(state) do
    Phoenix.PubSub.broadcast(DevPlane.PubSub, @topic, {:processes_changed, public_state(state)})
  end

  defp append_log(state, service, message) do
    time = DateTime.utc_now() |> Calendar.strftime("%H:%M:%S")
    log = "#{time} [#{service}] #{message}"
    %{state | logs: [log | state.logs] |> Enum.take(@max_logs)}
  end

  defp os_pid(port) do
    case :erlang.port_info(port, :os_pid) do
      {:os_pid, pid} -> pid
      _ -> nil
    end
  end

  defp get_service(state, name) do
    Enum.find(state.services, &(&1.name == name))
  end

  defp load_services do
    case ServiceStore.load() do
      [] ->
        Services.defaults()

      stored ->
        if Enum.all?(stored, &Map.get(&1, :custom?, false)) do
          Services.defaults() ++ Enum.map(stored, &Map.delete(&1, :custom?))
        else
          stored
        end
    end
  end

  defp save_services(state, services) do
    if state.persist?, do: ServiceStore.save(services)
  end
end
