# lib/ex_process_monitor/metrics/function_tracer.ex
defmodule ExProcessMonitor.Metrics.FunctionTracer do
  @moduledoc false
  use GenServer

  def start_link(opts) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @impl true
  def init(_opts) do
    setup_function_metrics()
    {:ok, %{tracers: %{}}}
  end

  defp setup_function_metrics do
    Prometheus.Metric.Counter.declare([
      name: :ex_process_monitor_function_calls_total,
      help: "Total function calls",
      labels: [:module, :function, :arity, :node]
    ])

    Prometheus.Metric.Histogram.declare([
      name: :ex_process_monitor_function_duration_seconds,
      help: "Function execution duration",
      labels: [:module, :function, :arity, :node],
      buckets: [0.01, 0.05, 0.1, 0.5, 1, 2, 5, 10]
    ])

    Prometheus.Metric.Gauge.declare([
      name: :ex_process_monitor_active_functions,
      help: "Currently executing functions",
      labels: [:module, :function, :arity, :pid, :node]
    ])
  end

  def trace(module, function, arity, duration_ms \\ 5000) do
    GenServer.call(__MODULE__, {:trace, module, function, arity, duration_ms})
  end

  def stop_all do
    GenServer.call(__MODULE__, :stop_all)
  end

  @impl true
  def handle_call({:trace, module, function, arity, duration_ms}, _from, state) do
    tracer_pid = start_tracer(module, function, arity, duration_ms)

    tracers = Map.put(
      state.tracers,
      {module, function, arity},
      tracer_pid
    )

    {:reply, {:ok, tracer_pid}, %{state | tracers: tracers}}
  end

  def handle_call(:stop_all, _from, state) do
    Enum.each(state.tracers, fn {_, pid} ->
      Process.exit(pid, :normal)
    end)

    {:reply, :ok, %{state | tracers: %{}}}
  end

  defp start_tracer(module, function, arity, duration_ms) do
    spawn_link(fn ->
      :recon_trace.calls(
        {{module, function, arity}, :return},
        [{:pid, :all}, {:timestamp, :trace}],
        duration_ms
      )

      handle_trace_messages(module, function, arity, System.monotonic_time())
    end)
  end

  defp handle_trace_messages(module, function, arity, start_time) do
    receive do
      {:trace, pid, :call, {^module, ^function, args}} ->
        record_function_start(pid, module, function, arity, length(args))
        handle_trace_messages(module, function, arity, start_time)

      {:trace, pid, :return_from, {^module, ^function, ^arity}, result} ->
        record_function_end(pid, module, function, arity, start_time)
        handle_trace_messages(module, function, arity, System.monotonic_time())

      _ ->
        handle_trace_messages(module, function, arity, start_time)
    after
      10_000 ->
        :ok
    end
  end

  defp record_function_start(pid, module, function, arity, _args_count) do
    labels = [
      module: inspect(module),
      function: Atom.to_string(function),
      arity: arity,
      pid: inspect(pid),
      node: Node.self()
    ]

    Prometheus.Counter.inc([:ex_process_monitor_function_calls_total, labels], 1)

    Prometheus.Gauge.set([:ex_process_monitor_active_functions, labels], 1)
  end

  defp record_function_end(pid, module, function, arity, start_time) do
    duration = System.monotonic_time() - start_time
    duration_sec = duration / 1_000_000_000

    labels = [
      module: inspect(module),
      function: Atom.to_string(function),
      arity: arity,
      pid: inspect(pid),
      node: Node.self()
    ]

    Prometheus.Histogram.observe(
      [:ex_process_monitor_function_duration_seconds, labels],
      duration_sec
    )

    Prometheus.Gauge.set([:ex_process_monitor_active_functions, labels], 0)
  end
end
