# lib/ex_process_monitor.ex
defmodule ExProcessMonitor do
  @moduledoc """
  ExProcessMonitor - Real-time Elixir Process Monitoring

  ## Installation

  1. Add to mix.exs:
      ```elixir
      {:ex_process_monitor, "~> 0.1.0"}
      ```

  2. Configure in config.exs:
      ```elixir
      config :ex_process_monitor,
        metrics_port: 9568,
        collect_interval: 5000,
        top_processes_limit: 50,
        enabled: true
      ```

  3. Start in your application:
      ```elixir
      # In your application.ex
      children = [
        # ... other children
        {ExProcessMonitor.Supervisor, []}
      ]
      ```

  ## Usage

  Access metrics at: http://localhost:9568/metrics

  ## Grafana Dashboard

  Import dashboard from: `priv/dashboards/elixir_process_monitor.json`
  """

  @doc """
  Manually trigger metrics collection
  """
  def collect_metrics do
    ExProcessMonitor.Metrics.Collector.collect()
  end

  @doc """
  Get top CPU processes
  """
  def top_processes(limit \\ 10) do
    ExProcessMonitor.Metrics.Collector.get_top_processes(limit)
  end

  @doc """
  Get process details by PID
  """
  def process_info(pid) when is_pid(pid) do
    ExProcessMonitor.Metrics.Collector.get_process_details(pid)
  end

  @doc """
  Start tracing specific function
  """
  def trace_function(module, function, arity, duration_ms \\ 5000) do
    ExProcessMonitor.Metrics.FunctionTracer.trace(
      module,
      function,
      arity,
      duration_ms
    )
  end

  @doc """
  Stop all tracing
  """
  def stop_tracing do
    ExProcessMonitor.Metrics.FunctionTracer.stop_all()
  end

  @doc """
  Get current configuration
  """
  def config do
    Application.get_all_env(:ex_process_monitor)
  end
end
