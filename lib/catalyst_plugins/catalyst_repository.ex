defmodule Catalyst.Plugins.CatalystRepository do
  use Catalyst.Plugin

  alias Catalyst.Errors.PluginError
  alias Catalyst.Execution
  alias Catalyst.Plugins.ElixirBase

  @default_catalyst_requirement ">= 1.0.0-beta.3 and < 2.0.0"

  @impl true
  def opts_schema do
    [
      catalyst: [type: {:one_of, [:string, :keyword]}, default: @default_catalyst_requirement]
    ]
  end

  @impl true
  def run(execution, opts \\ []) do
    mode = Execution.mode(execution)

    if mode == :new do
      case Enum.find(execution.plugin_runs, &(&1.plugin == ElixirBase)) do
        nil ->
          raise PluginError.exception(
                  reason: :missing_elixir_base,
                  context: %{plugin: __MODULE__, required_plugin: ElixirBase},
                  message: "#{inspect(__MODULE__)} must be listed after #{inspect(ElixirBase)}"
                )

        %{opts: opts} ->
          if Keyword.fetch!(opts, :sup) do
            raise PluginError.exception(
                    reason: :invalid_elixir_base_options,
                    context: %{
                      plugin: __MODULE__,
                      required_plugin: ElixirBase,
                      required_opts: [sup: false],
                      opts: opts
                    },
                    message:
                      "#{inspect(__MODULE__)} requires #{inspect(ElixirBase)} with sup: false"
                  )
          end
      end

      app_name = Execution.app_name(execution)
      app_path = Execution.app_path(execution)
      app_module = Execution.app_module(execution)
      otp_app = Execution.otp_app(execution)
      module_name = if is_atom(app_module), do: inspect(app_module), else: app_module
      module_path = Macro.underscore(module_name)

      catalyst_dependency =
        case Keyword.fetch!(opts, :catalyst) do
          requirement when is_binary(requirement) -> {:catalyst, requirement}
          dependency_opts when is_list(dependency_opts) -> {:catalyst, dependency_opts}
        end

      aliases_function = """
      defp aliases do
        registry = fn args ->
          case Path.wildcard(#{inspect("lib/#{module_path}/**/*.ex")}) do
            [] ->
              Mix.raise("No Catalyst plugins found under #{module_path}")

            plugin_files ->
              Mix.Task.run("catalyst.registry", ["--out", "registry.json" | args] ++ plugin_files)
          end
        end

        [
          registry: registry,
          "registry.check": fn args -> registry.(["--check" | args]) end
        ]
      end
      """

      assigns = %{
        app: otp_app,
        app_name: app_name,
        module_name: module_name,
        module_path: module_path,
        repository_path: Path.basename(app_path)
      }

      [
        {Actions.DeleteFile,
         path: Execution.resolve_path(execution, Path.join("lib", "#{module_path}.ex"))},
        {Actions.DeleteFile,
         path: Execution.resolve_path(execution, Path.join("test", "#{module_path}_test.exs"))},
        {Actions.PatchFile,
         path: "mix.exs", target: :deps, content: Macro.escape(catalyst_dependency)},
        {Actions.PatchFile,
         path: "mix.exs", target: {:keyword, :project, :aliases}, content: {:aliases, [], []}},
        {Actions.PatchFile,
         path: "mix.exs", target: :defmodule, content: Code.string_to_quoted!(aliases_function)},
        {Actions.AddFile, path: "README.md", content: render_template("README.md.eex", assigns)},
        {Actions.AddFile,
         path: ".formatter.exs",
         content: """
         [
           inputs: ["{mix,.formatter}.exs", "{config,lib,test}/**/*.{ex,exs}"]
         ]
         """},
        {Actions.AddFile, path: Path.join(["lib", module_path, ".gitkeep"]), content: ""},
        {Actions.AddFile, path: Path.join(["test", module_path, ".gitkeep"]), content: ""},
        {Actions.MixTask, name: "deps.get"}
      ]
    else
      raise PluginError.exception(
              reason: :unsupported_mode,
              context: %{plugin: __MODULE__, mode: mode, allowed_modes: [:new]}
            )
    end
  end

  @impl true
  def post_validate(_execution, _opts) do
    [
      %Catalyst.ValidationAction{
        action: {Actions.MixTask, name: "format", args: ["--check-formatted"]},
        required: true
      }
    ]
  end

  defp render_template(filename, assigns) do
    :catalyst_plugins
    |> Application.app_dir(["priv", "templates", "catalyst_repository", filename])
    |> EEx.eval_file(assigns: Map.to_list(assigns))
  end
end
