defmodule DevPlane.ProcessManagerTest do
  @moduledoc false

  use ExUnit.Case

  alias DevPlane.ProcessManager

  setup do
    name = :"process_manager_#{System.unique_integer([:positive])}"
    pid = start_supervised!({ProcessManager, name: name, services: [], persist?: false})

    %{manager: pid}
  end

  test "adds, edits, and removes cards", %{manager: manager} do
    assert :ok = ProcessManager.add_service(%{"name" => "wait", "command" => "sleep 30", "cwd" => "."}, manager)

    assert [%{name: "wait"}] = ProcessManager.services(manager)

    assert :ok =
             ProcessManager.update_service(
               "wait",
               %{"name" => "nap", "command" => "sleep 30", "cwd" => "."},
               manager
             )

    assert [%{name: "nap", executable: "sleep", args: ["30"]}] = ProcessManager.services(manager)

    assert :ok = ProcessManager.remove_service("nap", manager)
    assert [] = ProcessManager.services(manager)
  end

  test "starts and stops a real OS process", %{manager: manager} do
    assert :ok = ProcessManager.add_service(%{"name" => "wait", "command" => "sleep 30", "cwd" => "."}, manager)
    assert :ok = ProcessManager.start("wait", manager)

    snapshot = ProcessManager.snapshot(manager)
    assert %{os_pid: os_pid} = snapshot.running["wait"]
    assert is_integer(os_pid)

    assert :ok = ProcessManager.stop("wait", manager)

    snapshot = ProcessManager.snapshot(manager)
    refute Map.has_key?(snapshot.running, "wait")
  end

  test "removing a running card stops it before deleting it", %{manager: manager} do
    assert :ok = ProcessManager.add_service(%{"name" => "wait", "command" => "sleep 30", "cwd" => "."}, manager)
    assert :ok = ProcessManager.start("wait", manager)

    assert :ok = ProcessManager.remove_service("wait", manager)

    snapshot = ProcessManager.snapshot(manager)
    assert snapshot.services == []
    assert snapshot.running == %{}
  end

  test "does not edit a running card", %{manager: manager} do
    assert :ok = ProcessManager.add_service(%{"name" => "wait", "command" => "sleep 30", "cwd" => "."}, manager)
    assert :ok = ProcessManager.start("wait", manager)

    assert {:error, :running} =
             ProcessManager.update_service(
               "wait",
               %{"name" => "wait", "command" => "sleep 10", "cwd" => "."},
               manager
             )

    assert :ok = ProcessManager.stop("wait", manager)
  end
end
