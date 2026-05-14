defmodule DevPlaneWeb.DashboardLive do
  @moduledoc """
  LiveView backing the command-card dashboard.

  The LiveView is deliberately thin: browser events are translated into
  `DevPlane.ProcessManager` calls, while process state arrives back through
  PubSub snapshots. This keeps OS process ownership out of the socket process.
  """

  use DevPlaneWeb, :live_view

  @tick_interval_ms 1_000

  alias DevPlane.ProcessManager

  def mount(_params, _session, socket) do
    if connected?(socket) do
      ProcessManager.subscribe()
      schedule_tick()
    end

    snapshot = ProcessManager.snapshot()

    {:ok,
     assign(socket,
       form: %{"name" => "", "command" => "", "cwd" => ""},
       editing: nil,
       edit_form: %{"name" => "", "command" => "", "cwd" => ""},
       services: snapshot.services,
       running: snapshot.running,
       logs: snapshot.logs,
       now: DateTime.utc_now()
     )}
  end

  @doc false
  def handle_event("validate_card", %{"card" => card}, socket) do
    {:noreply, assign(socket, form: card)}
  end

  @doc false
  def handle_event("add_card", %{"card" => card}, socket) do
    ProcessManager.add_service(card)
    {:noreply, assign(socket, form: %{"name" => "", "command" => "", "cwd" => ""})}
  end

  @doc false
  def handle_event("edit_card", %{"name" => name}, socket) do
    service = Enum.find(socket.assigns.services, &(&1.name == name))

    edit_form =
      if service do
        %{"name" => service.name, "command" => service.command, "cwd" => service.cwd}
      else
        socket.assigns.edit_form
      end

    {:noreply, assign(socket, editing: name, edit_form: edit_form)}
  end

  @doc false
  def handle_event("validate_edit", %{"card" => card}, socket) do
    {:noreply, assign(socket, edit_form: card)}
  end

  @doc false
  def handle_event("save_card", %{"original_name" => original_name, "card" => card}, socket) do
    case ProcessManager.update_service(original_name, card) do
      :ok ->
        {:noreply,
         assign(socket, editing: nil, edit_form: %{"name" => "", "command" => "", "cwd" => ""})}

      _error ->
        {:noreply, socket}
    end
  end

  @doc false
  def handle_event("cancel_edit", _params, socket) do
    {:noreply,
     assign(socket, editing: nil, edit_form: %{"name" => "", "command" => "", "cwd" => ""})}
  end

  @doc false
  def handle_event("remove_card", %{"name" => name}, socket) do
    ProcessManager.remove_service(name)

    {:noreply,
     if(socket.assigns.editing == name, do: assign(socket, :editing, nil), else: socket)}
  end

  @doc false
  def handle_event("start", %{"name" => name}, socket) do
    ProcessManager.start(name)
    {:noreply, socket}
  end

  @doc false
  def handle_event("stop", %{"name" => name}, socket) do
    ProcessManager.stop(name)
    {:noreply, socket}
  end

  @doc false
  def handle_event("restart", %{"name" => name}, socket) do
    ProcessManager.restart(name)
    {:noreply, socket}
  end

  @doc false
  def handle_event("clear_logs", _params, socket) do
    ProcessManager.clear_logs()
    {:noreply, socket}
  end

  @doc false
  def handle_info({:processes_changed, snapshot}, socket) do
    {:noreply,
     assign(socket,
       services: snapshot.services,
       running: snapshot.running,
       logs: snapshot.logs
     )}
  end

  @doc false
  def handle_info(:tick, socket) do
    schedule_tick()
    {:noreply, assign(socket, now: DateTime.utc_now())}
  end

  defp running?(running, name), do: Map.has_key?(running, name)

  defp running_count(running), do: map_size(running)

  defp stopped_count(running, services), do: length(services) - map_size(running)

  defp started_ago(%{started_at: started_at}, now) do
    seconds = DateTime.diff(now, started_at)

    if seconds < 60, do: "#{seconds}s ago", else: "#{div(seconds, 60)}m ago"
  end

  defp schedule_tick do
    Process.send_after(self(), :tick, @tick_interval_ms)
  end
end
