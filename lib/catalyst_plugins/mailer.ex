defmodule Catalyst.Plugins.Mailer do
  use Catalyst.Plugin
  alias Catalyst.Execution

  @impl true
  def run(execution, _opts \\ []) do
    app_module = Execution.app_module(execution)
    app_module_name = Execution.app_module_name(execution)
    app_path = Execution.app_path(execution)
    otp_app = Execution.otp_app(execution)

    mailer_module = Module.concat([app_module, "Mailer"])
    mailer_root = Path.join(["lib", app_path <> "_mailer"])

    template_actions =
      Enum.map(~w[layouts/default_layout.ex email.ex], fn target ->
        {Actions.AddFile,
         path: Path.join(mailer_root, target), content: read_template!(target, app_module_name)}
      end)

    mailer_content = """
    defmodule #{inspect(mailer_module)} do
      use Swoosh.Mailer, otp_app: #{inspect(otp_app)}

      alias #{inspect(mailer_module)}.Email
    end
    """

    template_actions ++
      [
        {Actions.AddDependency, name: :swoosh, version: "~> 1.16", opts: []},
        {Actions.AddConfig, module: mailer_module, opts: [adapter: Swoosh.Adapters.Local]},
        {Actions.AddConfig, [app: :swoosh, module: :api_client, opts: false]},
        {Actions.AddFile, path: Path.join(mailer_root, "mailer.ex"), content: mailer_content},
        {Actions.MixTask, name: "deps.get"}
      ]
  end

  defp read_template!(path, app_module) do
    Application.app_dir(:catalyst_plugins, ["priv", "templates", "mailer", path])
    |> File.read!()
    |> String.replace("Catalyst", app_module)
  end
end
