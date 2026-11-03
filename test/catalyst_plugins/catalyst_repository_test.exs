defmodule Catalyst.Plugins.CatalystRepositoryTest do
  use Catalyst.TestSupport.ProjectCase, async: true

  alias Catalyst.Actions
  alias Catalyst.Actions.Executor
  alias Catalyst.Errors.PluginError
  alias Catalyst.Execution
  alias Catalyst.Plugins.CatalystRepository
  alias Catalyst.Plugins.ElixirBase
  alias Catalyst.ValidationAction

  @moduletag setup_project: true

  @tag :capture_log
  test "scaffolds a Catalyst plugin repository", %{app_path: app_path} do
    execution = repository_execution(app_path)
    module_path = "sruplex/catalyst_plugins"
    generated_module = Path.join(app_path, "lib/#{module_path}.ex")
    generated_test = Path.join(app_path, "test/#{module_path}_test.exs")

    File.mkdir_p!(Path.dirname(generated_module))
    File.mkdir_p!(Path.dirname(generated_test))
    File.write!(generated_module, "defmodule Sruplex.CatalystPlugins do\nend\n")
    File.write!(generated_test, "defmodule Sruplex.CatalystPluginsTest do\nend\n")

    actions = CatalystRepository.run(execution, catalyst: [path: "../catalyst"])

    Enum.each(actions, fn
      {Actions.MixTask, _opts} -> :ok
      action -> Executor.run(action, execution)
    end)

    mix_source = File.read!(Path.join(app_path, "mix.exs"))
    readme = File.read!(Path.join(app_path, "README.md"))

    assert {:ok, _ast} = Code.string_to_quoted(mix_source)
    assert mix_source =~ ~s(catalyst: [path: "../catalyst"])
    assert mix_source =~ "aliases: aliases()"
    assert mix_source =~ "registry: registry"
    assert mix_source =~ ~s("registry.check": fn args ->)
    assert mix_source =~ ~s(Mix.Task.run("catalyst.registry")
    refute mix_source =~ ":ex_doc"
    refute mix_source =~ "package: package()"

    assert readme =~ "defmodule Sruplex.CatalystPlugins.MyPlugin"
    assert readme =~ "sources: [sruplex_catalyst_plugins:"
    assert readme =~ "mix registry"
    assert readme =~ "mix registry.check"

    refute File.exists?(generated_module)
    refute File.exists?(generated_test)
    assert File.exists?(Path.join(app_path, "lib/#{module_path}/.gitkeep"))
    assert File.exists?(Path.join(app_path, "test/#{module_path}/.gitkeep"))
    refute File.exists?(Path.join(app_path, ".github/workflows/ci.yml"))
    refute File.exists?(Path.join(app_path, "lib/mix/tasks/catalyst.registry.all.ex"))

    assert {Actions.MixTask, mix_task_opts} = List.last(actions)
    assert Keyword.fetch!(mix_task_opts, :name) == "deps.get"
  end

  test "only accepts Catalyst repository options" do
    assert CatalystRepository.opts_schema() == [
             catalyst: [
               type: {:one_of, [:string, :keyword]},
               default: ">= 1.0.0-beta.3 and < 2.0.0"
             ]
           ]
  end

  test "requires ElixirBase to be listed first", %{app_path: app_path} do
    execution =
      test_execution(app_path,
        app_name: "Sruplex Catalyst Plugins",
        app_module: Sruplex.CatalystPlugins,
        otp_app: :sruplex_catalyst_plugins
      )

    error = assert_raise PluginError, fn -> CatalystRepository.run(execution) end

    assert error.reason == :missing_elixir_base
    assert error.message =~ "must be listed after Catalyst.Plugins.ElixirBase"

    assert error.context == %{
             plugin: CatalystRepository,
             required_plugin: ElixirBase
           }
  end

  test "requires ElixirBase without a supervision tree", %{app_path: app_path} do
    execution =
      app_path
      |> repository_execution()
      |> Map.update!(:plugin_runs, fn [plugin_run] -> [%{plugin_run | opts: [sup: true]}] end)

    error = assert_raise PluginError, fn -> CatalystRepository.run(execution) end

    assert error.reason == :invalid_elixir_base_options
    assert error.message =~ "requires Catalyst.Plugins.ElixirBase with sup: false"

    assert error.context == %{
             plugin: CatalystRepository,
             required_plugin: ElixirBase,
             required_opts: [sup: false],
             opts: [sup: true]
           }
  end

  test "rejects existing projects", %{app_path: app_path} do
    execution = repository_execution(app_path, mode: :existing)
    error = assert_raise PluginError, fn -> CatalystRepository.run(execution) end

    assert error.reason == :unsupported_mode

    assert error.context == %{
             plugin: CatalystRepository,
             mode: :existing,
             allowed_modes: [:new]
           }
  end

  test "requires generated repositories to be formatted" do
    assert [%ValidationAction{} = validation] =
             CatalystRepository.post_validate(repository_execution("repo"), [])

    assert validation.required
    assert {Actions.MixTask, opts} = validation.action
    assert Keyword.fetch!(opts, :name) == "format"
    assert Keyword.fetch!(opts, :args) == ["--check-formatted"]
  end

  defp repository_execution(app_path, opts \\ []) do
    execution =
      test_execution(app_path,
        app_name: "Sruplex Catalyst Plugins",
        app_module: Sruplex.CatalystPlugins,
        otp_app: :sruplex_catalyst_plugins,
        mode: Keyword.get(opts, :mode, :new)
      )

    Execution.record_plugin_run(execution, %{
      plugin: ElixirBase,
      opts: [sup: false],
      status: :ok,
      actions_count: 5,
      validations_count: 0
    })
  end
end
