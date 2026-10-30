defmodule Catalyst.Plugins.HexPackageTest do
  use Catalyst.TestSupport.ProjectCase, async: true

  alias Catalyst.Actions
  alias Catalyst.Actions.Executor
  alias Catalyst.Plugins.HexPackage
  alias Catalyst.PluginOptionParser
  alias Catalyst.ValidationAction

  @moduletag setup_project: true

  @tag :capture_log
  test "configures a project for Hex publishing", %{app_path: app_path} do
    execution =
      test_execution(app_path,
        app_name: "Sruplex Catalyst Plugins",
        app_module: Sruplex.CatalystPlugins,
        otp_app: :sruplex_catalyst_plugins
      )

    actions =
      HexPackage.run(
        execution,
        opts(
          description: "Private Catalyst plugins for Sruplex",
          source_url: "https://github.com/sruplex/catalyst-plugins",
          maintainers: ["Sruplex"],
          licenses: ["MIT"]
        )
      )

    Enum.each(actions, fn
      {Actions.MixTask, _opts} -> :ok
      action -> Executor.run(action, execution)
    end)

    mix_source = File.read!(Path.join(app_path, "mix.exs"))

    assert {:ok, _ast} = Code.string_to_quoted(mix_source)
    assert mix_source =~ ~s({:ex_doc, ">= 0.0.0", only: :dev, runtime: false})
    assert mix_source =~ ~s(description: "Private Catalyst plugins for Sruplex")
    assert mix_source =~ ~s(name: "Sruplex Catalyst Plugins")
    assert mix_source =~ ~s(source_url: "https://github.com/sruplex/catalyst-plugins")
    assert mix_source =~ ~s(homepage_url: "https://github.com/sruplex/catalyst-plugins")
    assert mix_source =~ ~s(main: "readme")
    assert mix_source =~ ~s(canonical: "https://hexdocs.pm/sruplex_catalyst_plugins")
    assert mix_source =~ "package: package()"
    assert mix_source =~ ~s(maintainers: ["Sruplex"])
    assert mix_source =~ ~s(licenses: ["MIT"])
  end

  test "supports a separate homepage URL", %{app_path: app_path} do
    execution =
      test_execution(app_path,
        app_name: "My Library",
        app_module: MyLibrary,
        otp_app: :my_library
      )

    actions =
      HexPackage.run(
        execution,
        opts(
          description: "My reusable library",
          source_url: "https://github.com/example/my_library",
          homepage_url: "https://example.com/my_library",
          licenses: ["Apache-2.0"]
        )
      )

    assert {Actions.PatchFile, opts} =
             Enum.find(actions, fn
               {Actions.PatchFile, opts} ->
                 opts[:target] == {:keyword, :project, :homepage_url}

               _other ->
                 false
             end)

    assert Keyword.fetch!(opts, :content) ==
             {:__block__, [], ["https://example.com/my_library"]}
  end

  test "validates generated documentation" do
    assert [%ValidationAction{} = validation] = HexPackage.post_validate(nil, [])

    assert validation.required
    assert {Actions.MixTask, opts} = validation.action
    assert Keyword.fetch!(opts, :name) == "docs"
  end

  defp opts(opts), do: PluginOptionParser.validate!(HexPackage, opts, %{})
end
