defmodule Catalyst.Plugins.HexPackage do
  use Catalyst.Plugin

  alias Catalyst.Execution

  @impl true
  def opts_schema do
    [
      description: [type: :string, required: true],
      source_url: [type: :string, required: true],
      homepage_url: [type: :string],
      maintainers: [type: :list, default: []],
      licenses: [type: :list, required: true],
      files: [type: :list, default: ~w(.formatter.exs mix.exs lib priv README.md LICENSE*)]
    ]
  end

  @impl true
  def run(execution, opts) do
    app = Execution.otp_app(execution)
    name = Execution.app_name(execution)
    description = Keyword.fetch!(opts, :description)
    source_url = Keyword.fetch!(opts, :source_url)
    homepage_url = Keyword.get(opts, :homepage_url, source_url)
    maintainers = Keyword.fetch!(opts, :maintainers)
    licenses = Keyword.fetch!(opts, :licenses)
    files = Keyword.fetch!(opts, :files)

    package_function = """
    defp package do
      [
        name: #{inspect(app)},
        maintainers: #{inspect(maintainers)},
        licenses: #{inspect(licenses)},
        files: #{inspect(files)},
        links: %{"Source" => #{inspect(source_url)}}
      ]
    end
    """

    docs = [
      main: "readme",
      canonical: "https://hexdocs.pm/#{app}",
      extras: ["README.md"]
    ]

    [
      {Actions.AddDependency,
       name: :ex_doc, version: ">= 0.0.0", opts: [only: :dev, runtime: false]},
      {Actions.PatchFile,
       path: "mix.exs",
       target: {:keyword, :project, :description},
       content: {:__block__, [], [description]}},
      {Actions.PatchFile,
       path: "mix.exs", target: {:keyword, :project, :name}, content: {:__block__, [], [name]}},
      {Actions.PatchFile,
       path: "mix.exs",
       target: {:keyword, :project, :source_url},
       content: {:__block__, [], [source_url]}},
      {Actions.PatchFile,
       path: "mix.exs",
       target: {:keyword, :project, :homepage_url},
       content: {:__block__, [], [homepage_url]}},
      {Actions.PatchFile, path: "mix.exs", target: {:keyword, :project, :docs}, content: docs},
      {Actions.PatchFile,
       path: "mix.exs", target: {:keyword, :project, :package}, content: {:package, [], []}},
      {Actions.PatchFile,
       path: "mix.exs", target: :defmodule, content: Code.string_to_quoted!(package_function)},
      {Actions.MixTask, name: "deps.get"}
    ]
  end

  @impl true
  def post_validate(_execution, _opts) do
    [
      %Catalyst.ValidationAction{
        action: {Actions.MixTask, name: "docs"},
        required: true
      }
    ]
  end
end
