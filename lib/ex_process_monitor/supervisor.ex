# lib/ex_process_monitor/supervisor.ex
defmodule ExProcessMonitor.Supervisor do
  @moduledoc false
  use Supervisor

  @default_metrics_port 9568
  @default_collect_interval 5000

  def start_link(opts) do
    Supervisor.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @impl true
  def init(_opts) do
    config = Application.get_all_env(:ex_process_monitor)

    children = [
      {ExProcessMonitor.Metrics.Collector,
       interval: config[:collect_interval] || @default_collect_interval},
      {ExProcessMonitor.Web.MetricsController,
       port: config[:metrics_port] || @default_metrics_port},
      {ExProcessMonitor.Metrics.FunctionTracer, []}
    ]

    Supervisor.init(children, strategy: :one_for_one)
  end
end
