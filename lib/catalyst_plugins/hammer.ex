defmodule Catalyst.Plugins.Hammer do
  use Catalyst.Plugin
  alias Catalyst.Execution
  alias Catalyst.Errors.PluginError

  @impl true
  def run(execution, _opts \\ []) do
    module = Module.concat([Execution.app_module(execution), "RateLimiter"])
    otp_app = Execution.otp_app(execution)
    rate_limiter_path = "lib/#{otp_app}/rate_limiter.ex"

    [
      {Actions.AddDependency, name: :hammer, version: "~> 7.5", opts: []},
      {Actions.AddFile,
       path: rate_limiter_path,
       content: """
       defmodule #{inspect(module)} do
         use Hammer, backend: :ets
       end
       """},
      {Actions.PatchFile,
       path: "lib/#{otp_app}/application.ex",
       target: {:assign, :children},
       content: module,
       position: :end},
      {Actions.MixTask, name: "deps.get"}
    ]
  end

  @impl true
  def post_validate(execution, _opts) do
    [
      %Catalyst.ValidationAction{
        action:
          {Actions.Function,
           module: __MODULE__, function: :validate_rate_limiter_module!, args: [execution]},
        required: true
      }
    ]
  end

  def validate_rate_limiter_module!(execution) do
    rate_limiter_path =
      Execution.resolve_path(execution, "lib/#{Execution.otp_app(execution)}/rate_limiter.ex")

    unless File.exists?(rate_limiter_path) do
      raise PluginError.exception(
              reason: :rate_limiter_module_missing,
              context: %{path: rate_limiter_path},
              message: "Expected RateLimiter module file not found at #{rate_limiter_path}"
            )
    end

    :ok
  end
end
