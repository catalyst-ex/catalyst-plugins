defmodule Catalyst.Plugins.CatalystRepository do
  use Catalyst.Plugin

  alias Catalyst.Execution

  @default_catalyst_requirement ">= 1.0.0-beta.3 and < 2.0.0"

  @impl true
  def opts_schema do
    [
      catalyst: [type: {:one_of, [:string, :keyword]}, default: @default_catalyst_requirement]
    ]
  end

  @impl true
  def run(execution, opts \\ []) do
    otp_app = Execution.otp_app(execution)
    module_name = Execution.app_module_name(execution)
    plugin_glob = "lib/#{otp_app}/plugins/*.ex"

    catalyst_dependency =
      case Keyword.fetch!(opts, :catalyst) do
        requirement when is_binary(requirement) -> {:catalyst, requirement}
        dependency_opts when is_list(dependency_opts) -> {:catalyst, dependency_opts}
      end

    readme_actions(execution) ++
      [
        {Actions.AddFile,
         path: "lib/#{otp_app}/plugins/hello.ex", content: plugin_template(module_name)},
        {Actions.PatchFile,
         path: "mix.exs", target: :deps, content: Macro.escape(catalyst_dependency)},
        {Actions.AddAlias,
         key: :"registry.update",
         commands: ["catalyst.registry --out registry.json #{plugin_glob}"]},
        {Actions.AddAlias,
         key: :"registry.check",
         commands: ["catalyst.registry --check --out registry.json #{plugin_glob}"]},
        {Actions.MixTask, name: "deps.get"}
      ]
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

  defp readme_actions(execution) do
    otp_app = Execution.otp_app(execution)
    repository_path = execution |> Execution.app_path() |> Path.basename()

    readme = """
    # #{Execution.app_name(execution)}

    ## Adding plugins

    A new plugin has been scaffolded under `lib/#{otp_app}/plugins/hello.ex`.
    Start by editing it or creating a new plugin.

    ## Registry

    Generate `registry.json` after adding or changing a plugin:

    ```sh
    mix registry.update
    ```

    ## Local testing

    Point Catalyst at your local plugin repo by adding it in `.catalyst.exs`:

    ```elixir
    [
      registries: ["../#{repository_path}/registry.json"],
      sources: [#{otp_app}: [path: "../#{repository_path}"]]
    ]
    ```
    """

    if Execution.mode(execution) == :new do
      [{Actions.AddFile, path: "README.md", content: readme}]
    else
      []
    end
  end

  defp plugin_template(module_name) do
    """
    defmodule #{module_name}.Plugins.Hello do
      use Catalyst.Plugin

      @impl true
      def opts_schema do
        [name: [type: :string, default: "user"]]
      end

      @impl true
      def run(_execution, opts) do
        [
          {Actions.Function, module: __MODULE__, function: :print_name, args: [opts]}
        ]
      end

      def print_name([name: name]), do: IO.puts("Hello \#{name}!")
    end
    """
  end
end
