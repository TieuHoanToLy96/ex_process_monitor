# lib/ex_process_monitor/metrics/collector.ex
defmodule ExProcessMonitor.Metrics.Collector do
  @moduledoc false
  use GenServer
  require Logger
  require Prometheus.Metric

  def start_link(opts) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @impl true
  def init(opts) do
    interval = opts[:interval] || 5000
    setup_metrics()
    schedule_collect(interval)
    {:ok, %{interval: interval}}
  end

  def setup_metrics do
    # Process metrics
    Prometheus.Metric.Gauge.declare([
      name: :ex_process_monitor_reductions_per_second,
      help: "Process reductions per second (CPU proxy)",
      labels: [:pid, :registered_name, :current_function, :node]
    ])

    Prometheus.Metric.Counter.declare([
      name: :ex_process_monitor_reductions_total,
      help: "Total reductions per process",
      labels: [:pid, :registered_name, :current_function, :node]
    ])

    Prometheus.Metric.Gauge.declare([
      name: :ex_process_monitor_memory_bytes,
      help: "Process memory usage in bytes",
      labels: [:pid, :registered_name, :current_function, :node]
    ])

    Prometheus.Metric.Gauge.declare([
      name: :ex_process_monitor_message_queue_len,
      help: "Process message queue length",
      labels: [:pid, :registered_name, :current_function, :node]
    ])

    # System metrics
    Prometheus.Metric.Gauge.declare([
      name: :ex_process_monitor_system_cpu_percent,
      help: "System CPU utilization percentage",
      labels: [:node]
    ])

    Prometheus.Metric.Gauge.declare([
      name: :ex_process_monitor_process_count,
      help: "Total process count",
      labels: [:node]
    ])

    Prometheus.Metric.Gauge.declare([
      name: :ex_process_monitor_scheduler_utilization,
      help: "Scheduler utilization percentage",
      labels: [:scheduler_id, :node]
    ])
  end

  @impl true
  def handle_info(:collect, state) do
    collect()
    schedule_collect(state.interval)
    {:noreply, state}
  end

  def collect do
    try do
      collect_process_metrics()
      collect_system_metrics()
    rescue
      e ->
        Logger.error("Failed to collect metrics: #{inspect(e)}")
    end
  end

  defp collect_process_metrics do
    limit = Application.get_env(:ex_process_monitor, :top_processes_limit, 50)

    get_top_processes(limit)
    |> Enum.each(fn process ->
      labels = [
        pid: inspect(process.pid),
        registered_name: process.registered_name,
        current_function: process.current_function,
        node: Node.self() |> Atom.to_string()
      ]

      Prometheus.Gauge.set(
        [:ex_process_monitor_reductions_per_second, labels],
        process.reductions_per_sec
      )

      Prometheus.Counter.inc(
        [:ex_process_monitor_reductions_total, labels],
        process.reductions
      )

      Prometheus.Gauge.set(
        [:ex_process_monitor_memory_bytes, labels],
        process.memory
      )

      Prometheus.Gauge.set(
        [:ex_process_monitor_message_queue_len, labels],
        process.message_queue_len
      )
    end)
  end

  defp collect_system_metrics do
    node_label = [node: Node.self() |> Atom.to_string()]

    # System CPU
    case :cpu_sup.util() do
      {:all, busy, _, _} ->
        Prometheus.Gauge.set(
          [:ex_process_monitor_system_cpu_percent, node_label],
          busy
        )
    end

    # Process count
    Prometheus.Gauge.set(
      [:ex_process_monitor_process_count, node_label],
      :erlang.system_info(:process_count)
    )

    # Scheduler utilization
    :recon.scheduler_usage(1000)
    |> Enum.each(fn {scheduler_id, utilization} ->
      labels = [scheduler_id: scheduler_id, node: Node.self()]
      Prometheus.Gauge.set(
        [:ex_process_monitor_scheduler_utilization, labels],
        utilization
      )
    end)
  end

  def get_top_processes(limit) do
    :recon.proc_window(:reductions, limit, 5000)
    |> Enum.map(fn {pid, reductions, info} ->
      %{
        pid: pid,
        reductions: reductions,
        reductions_per_sec: reductions / 5,
        registered_name: get_registered_name(info),
        current_function: get_current_function(pid),
        memory: get_memory_usage(pid),
        message_queue_len: get_message_queue_len(pid)
      }
    end)
  end

  def get_process_details(pid) do
    case Process.info(pid, [
      :registered_name,
      :current_function,
      :initial_call,
      :reductions,
      :memory,
      :message_queue_len,
      :status,
      :heap_size,
      :total_heap_size,
      :garbage_collection
    ]) do
      info when is_list(info) ->
        info
        |> Enum.into(%{})
        |> Map.put(:pid, pid)
        |> Map.put(:node, Node.self())

      nil ->
        {:error, :process_not_found}
    end
  end

  defp get_registered_name(info) do
    case Keyword.get(info, :registered_name) do
      nil -> "unnamed"
      name -> Atom.to_string(name)
    end
  end

  defp get_current_function(pid) do
    case Process.info(pid, :current_function) do
      {:current_function, {module, function, arity}} ->
        "#{module}.#{function}/#{arity}"
      _ ->
        "unknown"
    end
  end

  defp get_memory_usage(pid) do
    case Process.info(pid, :memory) do
      {:memory, memory} -> memory
      _ -> 0
    end
  end

  defp get_message_queue_len(pid) do
    case Process.info(pid, :message_queue_len) do
      {:message_queue_len, len} -> len
      _ -> 0
    end
  end

  defp schedule_collect(interval) do
    Process.send_after(self(), :collect, interval)
  end
end
