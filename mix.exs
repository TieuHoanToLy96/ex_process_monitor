# mix.exs
defmodule ExProcessMonitor.MixProject do
  use Mix.Project

  def project do
    [
      app: :ex_process_monitor,
      version: "0.1.0",
      elixir: "~> 1.14",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      description: description(),
      package: package(),
      name: "ExProcessMonitor",
      source_url: "https://github.com/yourusername/ex_process_monitor"
    ]
  end

  def application do
    [
      extra_applications: [:logger],
      mod: {ExProcessMonitor.Application, []}
    ]
  end

  defp deps do
    [
      {:prometheus, "~> 4.10"},
      {:prometheus_ex, "~> 3.1"},
      {:prometheus_plugs, "~> 1.1"},
      {:prometheus_process_collector, "~> 1.4"},
      {:recon, "~> 2.5"},
      {:jason, "~> 1.4"},
      {:plug_cowboy, "~> 2.6", optional: true},
      {:telemetry, "~> 1.0", optional: true},
      {:ex_doc, "~> 0.29", only: :dev, runtime: false}
    ]
  end

  defp description do
    """
    Real-time Elixir/Erlang process monitoring with Prometheus and Grafana integration.
    Monitor CPU usage, memory, function calls, and process metrics.
    """
  end

  defp package do
    [
      maintainers: ["Your Name"],
      licenses: ["MIT"],
      links: %{"GitHub" => "https://github.com/yourusername/ex_process_monitor"},
      files: ~w(lib config priv mix.exs README.md)
    ]
  end
end
