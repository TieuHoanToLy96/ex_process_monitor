defmodule TestCpu.PrometheusExporter do
  @moduledoc """
  Xuất metrics CPU process sang Prometheus
  """

  use Prometheus.PlugExporter
  require Logger

  @registry :cpu_monitor_registry
  @interval 5_000 # 5 giây

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  def init(_opts) do
    # Đăng ký metrics
    register_metrics()

    # Bắt đầu timer thu thập metrics
    timer_ref = Process.send_after(self(), :collect, @interval)

    {:ok, %{timer_ref: timer_ref}}
  end

  defp register_metrics do
    # Gauge cho process metrics
    Prometheus.Gauge.new(
      name: :process_cpu_reductions,
      help: "Process CPU reductions",
      labels: [:pid, :node, :function, :registered_name]
    )

    Prometheus.Gauge.new(
      name: :process_memory_bytes,
      help: "Process memory usage in bytes",
      labels: [:pid, :node, :function]
    )

    Prometheus.Gauge.new(
      name: :process_message_queue,
      help: "Process message queue length",
      labels: [:pid, :node]
    )

    Prometheus.Gauge.new(
      name: :process_status,
      help: "Process status (1=running, 0=other)",
      labels: [:pid, :status]
    )

    # Counter cho stacktrace calls
    Prometheus.Counter.new(
      name: :stacktrace_function_calls,
      help: "Function calls in stacktrace",
      labels: [:module, :function, :arity, :file]
    )
  end

  def handle_info(:collect, state) do
    collect_and_export_metrics()

    # Lên lịch thu thập tiếp
    timer_ref = Process.send_after(self(), :collect, @interval)
    {:noreply, %{state | timer_ref: timer_ref}}
  end

  defp collect_and_export_metrics do
    try do
      # Lấy top 20 processes
      processes = TestCpu.get_top_processes_with_stacktrace(20)

      processes
      |> Enum.each(fn process ->
        export_process_metrics(process)
        export_stacktrace_metrics(process)
      end)

      # Xuất system metrics
      export_system_metrics()

    rescue
      error ->
        Logger.error("Failed to collect metrics: #{inspect(error)}")
    end
  end

  defp export_process_metrics(process) do
    labels = [
      pid: inspect(process.pid),
      node: process.node,
      function: process.current_function,
      registered_name: process.registered_name || "unnamed"
    ]

    # Set gauge values
    Prometheus.Gauge.set(
      [:process_cpu_reductions, labels],
      process.reductions || 0
    )

    Prometheus.Gauge.set(
      [:process_memory_bytes, [pid: inspect(process.pid), node: process.node, function: process.current_function]],
      process.memory || 0
    )

    Prometheus.Gauge.set(
      [:process_message_queue, [pid: inspect(process.pid), node: process.node]],
      process.message_queue_len || 0
    )

    # Status as boolean (1 for running)
    status_value = if process.status == :running, do: 1, else: 0
    Prometheus.Gauge.set(
      [:process_status, [pid: inspect(process.pid), status: Atom.to_string(process.status)]],
      status_value
    )
  end

  defp export_stacktrace_metrics(process) do
    if is_list(process.current_stacktrace) do
      process.current_stacktrace
      |> Enum.each(fn stack_item ->
        labels = [
          module: stack_item[:module] || "unknown",
          function: stack_item[:function] || "unknown",
          arity: to_string(stack_item[:arity] || 0),
          file: stack_item[:file] || "unknown"
        ]

        # Increment counter for each function in stacktrace
        Prometheus.Counter.inc([:stacktrace_function_calls, labels])
      end)
    end
  end

  defp export_system_metrics do
    # Tổng số processes
    total_processes = length(Process.list())
    Prometheus.Gauge.set([:total_processes, []], total_processes)

    # Memory hệ thống
    {:memory, memory} = :erlang.memory(:total)
    Prometheus.Gauge.set([:system_memory_total, []], memory)

    # CPU reductions tổng
    total_reductions =
      Process.list()
      |> Enum.map(fn pid ->
        case Process.info(pid, :reductions) do
          {:reductions, reductions} -> reductions
          _ -> 0
        end
      end)
      |> Enum.sum()

    Prometheus.Gauge.set([:system_total_reductions, []], total_reductions)
  end

  @doc """
  Khởi tạo endpoint HTTP cho Prometheus scrape
  """
  def setup_http_endpoint(port \\ 9568) do
    # Cấu hình Prometheus exporter
    Prometheus.Registry.register_collector(:prometheus_process_collector)

    # Tạo cowboy server đơn giản
    dispatch = :cowboy_router.compile([
      {:_, [
        {"/metrics", Prometheus.PlugExporter, []},
        {"/health", TestCpu.HealthHandler, []}
      ]}
    ])

    {:ok, _} = :cowboy.start_clear(
      :http_listener,
      [{:port, port}],
      %{env: %{dispatch: dispatch}}
    )

    Logger.info("Prometheus metrics endpoint started on port #{port}")
  end
end
