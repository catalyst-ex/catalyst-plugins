defmodule Catalyst.Plugins.PhoenixBaseTest do
  use Catalyst.TestSupport.ProjectCase, async: true

  alias Catalyst.Actions
  alias Catalyst.Errors.PluginError
  alias Catalyst.Plugins.PhoenixBase
  alias Catalyst.ValidationAction

  test "converts keyword flags to phx.new argv" do
    execution =
      test_execution("my_app", app_name: "My App", app_module: "MyApp", otp_app: :my_app)

    opts = [
      flags: [
        install: false,
        umbrella: true,
        module: "MyApp",
        database: :sqlite3,
        no_mailer: true,
        no_ecto: true,
        no_assets: true,
        no_version_check: true,
        no_dashboard: nil
      ]
    ]

    actions = PhoenixBase.run(execution, opts)

    assert {Actions.MixTask, phx_new_opts} = Enum.find(actions, &phx_new_action?/1)

    assert Keyword.get(phx_new_opts, :name) == "phx.new"
    args = Keyword.fetch!(phx_new_opts, :args)

    assert args == [
             "my_app",
             "--no-install",
             "--umbrella",
             "--module",
             "MyApp",
             "--database",
             "sqlite3",
             "--no-mailer",
             "--no-ecto",
             "--no-assets",
             "--no-version-check"
           ]
  end

  test "keeps backward compatibility with raw string flags" do
    execution =
      test_execution("my_app", app_name: "My App", app_module: "MyApp", otp_app: :my_app)

    opts = [flags: ["--no-install", "--no-ecto", "--module", "MyApp"]]

    actions = PhoenixBase.run(execution, opts)

    assert {Actions.MixTask, phx_new_opts} = Enum.find(actions, &phx_new_action?/1)

    assert Keyword.get(phx_new_opts, :name) == "phx.new"
    ["my_app" | flags] = Keyword.fetch!(phx_new_opts, :args)
    assert flags == ["--no-install", "--no-ecto", "--module", "MyApp"]
  end

  test "supports explicit no_* false as positive flag" do
    execution =
      test_execution("my_app", app_name: "My App", app_module: "MyApp", otp_app: :my_app)

    opts = [flags: [no_install: false, no_ecto: false]]

    actions = PhoenixBase.run(execution, opts)

    assert {Actions.MixTask, phx_new_opts} = Enum.find(actions, &phx_new_action?/1)

    assert Keyword.get(phx_new_opts, :name) == "phx.new"
    args = Keyword.fetch!(phx_new_opts, :args)
    assert args == ["my_app", "--install", "--ecto"]
  end

  test "rejects existing projects" do
    execution =
      test_execution("my_app",
        app_name: "My App",
        app_module: "MyApp",
        otp_app: :my_app,
        mode: :existing
      )

    opts = [flags: [install: false]]

    error = assert_raise PluginError, fn -> PhoenixBase.run(execution, opts) end

    assert error.reason == :unsupported_mode

    assert error.message ==
             "Catalyst.Plugins.PhoenixBase only supports mode :new, got: :existing"

    assert error.context == %{
             plugin: PhoenixBase,
             mode: :existing,
             allowed_modes: [:new]
           }
  end

  test "ensures the requested phx_new archive before scaffolding" do
    execution =
      test_execution("my_app", app_name: "My App", app_module: "MyApp", otp_app: :my_app)

    actions = PhoenixBase.run(execution, phoenix: "1.8.1", flags: [install: false])

    assert [
             {Actions.Function,
              [module: PhoenixBase, function: :ensure_phx_new!, args: ["1.8.1"]]},
             {Actions.MixTask, phx_new_opts}
             | _
           ] = actions

    assert Keyword.fetch!(phx_new_opts, :name) == "phx.new"
  end

  test "post_validate verifies phx.new/deps.get side effects in new mode" do
    execution =
      test_execution("my_app",
        app_name: "My App",
        app_module: "MyApp",
        otp_app: :my_app,
        mode: :new
      )

    validations = PhoenixBase.post_validate(execution, [])

    assert [%ValidationAction{} = validation] = validations
    assert validation.required
    assert {Actions.Function, validation_opts} = validation.action
    assert Keyword.get(validation_opts, :module) == Catalyst.Plugins.PhoenixBase
    assert Keyword.get(validation_opts, :function) == :validate_scaffolded_project!
    assert Keyword.get(validation_opts, :args) == [execution]
  end

  test "post_validate rejects existing projects" do
    execution =
      test_execution("my_app",
        app_name: "My App",
        app_module: "MyApp",
        otp_app: :my_app,
        mode: :existing
      )

    error = assert_raise PluginError, fn -> PhoenixBase.post_validate(execution, []) end

    assert error.reason == :unsupported_mode

    assert error.message ==
             "Catalyst.Plugins.PhoenixBase only supports mode :new, got: :existing"

    assert error.context == %{
             plugin: PhoenixBase,
             mode: :existing,
             allowed_modes: [:new]
           }
  end

  defp phx_new_action?({Actions.MixTask, opts}), do: Keyword.get(opts, :name) == "phx.new"
  defp phx_new_action?(_action), do: false
end
