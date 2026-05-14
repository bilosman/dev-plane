defmodule DevPlane.ServiceStoreTest do
  @moduledoc false

  use ExUnit.Case, async: true

  alias DevPlane.ServiceStore

  test "saves and loads card definitions" do
    path = Path.join(System.tmp_dir!(), "dev_plane_services_#{System.unique_integer([:positive])}.json")
    on_exit(fn -> File.rm(path) end)

    services = [
      %{
        name: "server",
        command: "python3 -m http.server 8899",
        executable: "python3",
        args: ["-m", "http.server", "8899"],
        cwd: File.cwd!()
      }
    ]

    ServiceStore.save(services, path)

    assert ServiceStore.load(path) == [
             %{
               name: "server",
               command: "python3 -m http.server 8899",
               executable: "python3",
               args: ["-m", "http.server", "8899"],
               cwd: File.cwd!(),
               custom?: false
             }
           ]
  end
end
