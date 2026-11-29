defmodule Catalyst.Plugins.ToolVersionsTest do
  use Catalyst.TestSupport.ProjectCase, async: true

  @moduletag setup_project: true

  alias Catalyst.Actions.Executor
  alias Catalyst.PluginOptionParser
  alias Catalyst.Plugins.ToolVersions

  @tag :capture_log
  test "creates .tool-versions with default versions", %{app_path: app_path} do
    execution = test_execution(app_path)

    execution
    |> ToolVersions.run(opts())
    |> Enum.each(&Executor.run(&1, execution))

    assert File.read!(Path.join(app_path, ".tool-versions")) == """
           elixir 1.19.5-otp-28
           erlang 28.5
           """
  end

  @tag :capture_log
  test "overwrites an existing .tool-versions file", %{app_path: app_path} do
    execution = test_execution(app_path)
    path = Path.join(app_path, ".tool-versions")
    File.write!(path, "nodejs 24.0.0\n")

    execution
    |> ToolVersions.run(opts(elixir: "1.20.5-otp-29", erlang: "29.1.2"))
    |> Enum.each(&Executor.run(&1, execution))

    assert File.read!(path) == """
           elixir 1.20.5-otp-29
           erlang 29.1.2
           """
  end

  defp opts(opts \\ []), do: PluginOptionParser.validate!(ToolVersions, opts, %{})
end
