defmodule Catalyst.Plugins.HammerTest do
  use Catalyst.TestSupport.ProjectCase, async: true

  @moduletag setup_project: true

  alias Catalyst.Actions
  alias Catalyst.Actions.Executor
  alias Catalyst.Errors.PluginError
  alias Catalyst.Plugins.Hammer
  alias Catalyst.ValidationAction

  @tag :capture_log
  test "applies hammer plugin actions end to end", %{app_path: app_path} do
    execution = test_execution(app_path)
    application_path = Path.join([app_path, "lib", "tmp", "application.ex"])

    File.mkdir_p!(Path.dirname(application_path))

    File.write!(application_path, """
    defmodule Tmp.Application do
      use Application

      def start(_type, _args) do
        children = []
        Supervisor.start_link(children, strategy: :one_for_one)
      end
    end
    """)

    actions = Hammer.run(execution)

    Enum.each(actions, fn action ->
      if match?({Actions.MixTask, _}, action) do
        :ok
      else
        Executor.run(action, execution)
      end
    end)

    mix_source = File.read!(Path.join(app_path, "mix.exs"))
    rate_limiter_source = File.read!(Path.join([app_path, "lib", "tmp", "rate_limiter.ex"]))
    application_source = File.read!(application_path)

    assert mix_source =~ ~s({:hammer, "~> 7.5"})
    assert rate_limiter_source =~ "defmodule Tmp.RateLimiter do"
    assert rate_limiter_source =~ "use Hammer, backend: :ets"
    assert application_source =~ "Tmp.RateLimiter"

    assert {Actions.MixTask, deps_opts} = Enum.find(actions, &match?({Actions.MixTask, _}, &1))
    assert Keyword.get(deps_opts, :name) == "deps.get"
  end

  test "post_validate returns required rate limiter validation action", %{app_path: app_path} do
    execution = test_execution(app_path)

    validations = Hammer.post_validate(execution, [])

    assert [%ValidationAction{} = validation] = validations
    assert validation.required

    assert {Actions.Function, validation_opts} = validation.action
    assert Keyword.get(validation_opts, :module) == Hammer
    assert Keyword.get(validation_opts, :function) == :validate_rate_limiter_module!
    assert Keyword.get(validation_opts, :args) == [execution]
  end

  @tag :capture_log
  test "validate_rate_limiter_module! passes when generated file exists", %{app_path: app_path} do
    execution = test_execution(app_path)

    Executor.run(
      {
        Actions.AddFile,
        path: "lib/tmp/rate_limiter.ex", content: "defmodule Tmp.RateLimiter do\nend\n"
      },
      execution
    )

    assert :ok == Hammer.validate_rate_limiter_module!(execution)
  end

  test "validate_rate_limiter_module! raises when generated file is missing", %{
    app_path: app_path
  } do
    execution = test_execution(app_path)

    assert_raise PluginError, fn ->
      Hammer.validate_rate_limiter_module!(execution)
    end
  end
end
