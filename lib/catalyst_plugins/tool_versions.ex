defmodule Catalyst.Plugins.ToolVersions do
  use Catalyst.Plugin

  @impl true
  def opts_schema do
    [
      elixir: [type: :string, default: "1.19.5-otp-28"],
      erlang: [type: :string, default: "28.5"]
    ]
  end

  @impl true
  def run(_execution, opts \\ []) do
    [
      {Actions.AddFile,
       path: ".tool-versions",
       content: """
       elixir #{Keyword.fetch!(opts, :elixir)}
       erlang #{Keyword.fetch!(opts, :erlang)}
       """}
    ]
  end
end
