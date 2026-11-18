defmodule Catalyst.Plugins.SentryTest do
  use Catalyst.TestSupport.ProjectCase, async: true

  alias Catalyst.Actions
  alias Catalyst.Plugins.Sentry

  test "uses Sentry's built-in JSON and Finch defaults" do
    dependencies =
      "."
      |> test_execution(app_module: Breshna, otp_app: :breshna)
      |> Sentry.run()
      |> Enum.filter(&match?({Actions.AddDependency, _opts}, &1))
      |> Enum.map(fn {Actions.AddDependency, opts} ->
        {Keyword.fetch!(opts, :name), Keyword.fetch!(opts, :version)}
      end)

    assert dependencies == [sentry: "~> 13.2", finch: "~> 0.21"]
  end
end
