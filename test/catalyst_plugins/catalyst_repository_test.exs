defmodule Catalyst.Plugins.CatalystRepositoryTest do
  use Catalyst.TestSupport.ProjectCase, async: true

  import ExUnit.CaptureIO

  alias Catalyst.Actions
  alias Catalyst.Actions.Executor
  alias Catalyst.Plugins.CatalystRepository
  alias Catalyst.ValidationAction

  @moduletag setup_project: true

  @tag :capture_log
  test "scaffolds a Catalyst plugin repository", %{app_path: app_path} do
    execution = repository_execution(app_path)
    source_path = "sruplex_catalyst_plugins"
    generated_module = Path.join(app_path, "lib/#{source_path}.ex")
    generated_test = Path.join(app_path, "test/#{source_path}_test.exs")
    hello_plugin = Path.join(app_path, "lib/#{source_path}/plugins/hello.ex")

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
    assert mix_source =~ ~s("registry.update": [)
    assert mix_source =~ "catalyst.registry --out registry.json lib/#{source_path}/plugins/*.ex"
    assert mix_source =~ ~s("registry.check": [)

    assert mix_source =~
             "catalyst.registry --check --out registry.json lib/#{source_path}/plugins/*.ex"

    refute mix_source =~ ":ex_doc"
    refute mix_source =~ "package: package()"

    assert readme =~ "lib/#{source_path}/plugins/hello.ex"
    assert readme =~ "sources: [sruplex_catalyst_plugins:"
    assert readme =~ "mix registry.update"

    assert File.exists?(generated_module)
    assert File.exists?(generated_test)
    hello_source = File.read!(hello_plugin)

    assert {:ok, _ast} = Code.string_to_quoted(hello_source)
    assert hello_source =~ "defmodule Sruplex.CatalystPlugins.Plugins.Hello"
    assert hello_source =~ ~s(name: [type: :string, default: "user"])
    assert hello_source =~ "{Actions.Function,"
    assert hello_source =~ "function: :print_name"
    assert hello_source =~ "args: [opts]"
    assert hello_source =~ ~S|def print_name([name: name]), do: IO.puts("Hello #{name}!")|

    [{hello_module, _bytecode}] = Code.compile_string(hello_source)

    assert [{Actions.Function, function_opts}] =
             apply(hello_module, :run, [execution, [name: "Psy"]])

    assert capture_io(fn ->
             Executor.run({Actions.Function, function_opts}, execution)
           end) == "Hello Psy!\n"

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

  test "does not require a prior base plugin", %{app_path: app_path} do
    execution =
      test_execution(app_path,
        app_name: "Sruplex Catalyst Plugins",
        app_module: Sruplex.CatalystPlugins,
        otp_app: :sruplex_catalyst_plugins
      )

    assert execution.plugin_runs == []
    assert [_ | _] = CatalystRepository.run(execution, catalyst: [path: "../catalyst"])
  end

  @tag :capture_log
  test "supports existing repositories without replacing their files", %{app_path: app_path} do
    execution = repository_execution(app_path, mode: :existing)
    source_path = "sruplex_catalyst_plugins"
    module_file = Path.join(app_path, "lib/#{source_path}.ex")
    test_file = Path.join(app_path, "test/#{source_path}_test.exs")
    readme_file = Path.join(app_path, "README.md")

    File.mkdir_p!(Path.dirname(module_file))
    File.mkdir_p!(Path.dirname(test_file))
    File.write!(module_file, "existing module")
    File.write!(test_file, "existing test")
    File.write!(readme_file, "existing readme")

    execution
    |> CatalystRepository.run(catalyst: [path: "../catalyst"])
    |> Enum.each(fn
      {Actions.MixTask, _opts} -> :ok
      action -> Executor.run(action, execution)
    end)

    assert File.read!(module_file) == "existing module"
    assert File.read!(test_file) == "existing test"
    assert File.read!(readme_file) == "existing readme"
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
    test_execution(app_path,
      app_name: "Sruplex Catalyst Plugins",
      app_module: Sruplex.CatalystPlugins,
      otp_app: :sruplex_catalyst_plugins,
      mode: Keyword.get(opts, :mode, :new)
    )
  end
end
