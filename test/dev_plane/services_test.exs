defmodule DevPlane.ServicesTest do
  @moduledoc false

  use ExUnit.Case, async: true

  alias DevPlane.Services

  describe "build_card/3" do
    test "parses commands without going through a shell" do
      assert {:ok, card} =
               Services.build_card(
                 %{"name" => "hello", "command" => "echo \"hello world\"", "cwd" => "."},
                 []
               )

      assert card.name == "hello"
      assert card.command == "echo \"hello world\""
      assert card.executable == "echo"
      assert card.args == ["hello world"]
      assert card.cwd == File.cwd!()
    end

    test "rejects duplicate names" do
      existing = [%{name: "redis"}]

      assert {:error, "a card named redis already exists"} =
               Services.build_card(%{"name" => "redis", "command" => "echo ok", "cwd" => "."}, existing)
    end

    test "allows an edit to keep the original name" do
      existing = [%{name: "redis"}]

      assert {:ok, card} =
               Services.build_card(
                 %{"name" => "redis", "command" => "echo updated", "cwd" => "."},
                 existing,
                 "redis"
               )

      assert card.name == "redis"
      assert card.args == ["updated"]
    end

    test "rejects missing executables" do
      assert {:error, "executable not found: definitely-not-a-real-dev-plane-command"} =
               Services.build_card(
                 %{
                   "name" => "missing",
                   "command" => "definitely-not-a-real-dev-plane-command",
                   "cwd" => "."
                 },
                 []
               )
    end

    test "rejects missing working directories" do
      assert {:error, "working directory does not exist"} =
               Services.build_card(
                 %{"name" => "bad cwd", "command" => "echo ok", "cwd" => "missing-directory"},
                 []
               )
    end
  end
end
