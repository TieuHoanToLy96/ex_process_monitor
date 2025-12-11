# config/config.exs
import Config

config :ex_process_monitor,
  metrics_port: 9568,
  collect_interval: 5000,
  top_processes_limit: 50,
  enabled: true,
  function_tracing: false

# Prometheus configuration
config :prometheus, :metrics,
  default_labels: [app: "elixir_app"]

config :prometheus, Prometheus.MetricsCollector,
  cadence: :timer.seconds(5)
