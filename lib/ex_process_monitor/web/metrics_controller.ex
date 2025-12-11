# lib/ex_process_monitor/web/metrics_controller.ex
defmodule ExProcessMonitor.Web.MetricsController do
  @moduledoc false
  use Plug.Router

  plug(:match)
  plug(:dispatch)

  get "/metrics" do
    # Trigger collection before serving
    ExProcessMonitor.Metrics.Collector.collect()

    metrics = Prometheus.Format.Text.format()

    conn
    |> put_resp_content_type("text/plain")
    |> send_resp(200, metrics)
  end

  get "/health" do
    send_resp(conn, 200, "OK")
  end

  get "/processes" do
    processes = ExProcessMonitor.top_processes(20)

    conn
    |> put_resp_content_type("application/json")
    |> send_resp(200, Jason.encode!(processes))
  end

  get "/processes/:pid" do
    case Regex.run(~r/<(\d+)\.(\d+)\.(\d+)>/, pid) do
      [_, a, b, c] ->
        pid = :"#{a}.#{b}.#{c}" |> String.to_charlist() |> :erlang.list_to_pid()

        case ExProcessMonitor.process_info(pid) do
          {:error, reason} ->
            send_resp(conn, 404, Jason.encode!(%{error: reason}))

          info ->
            send_resp(conn, 200, Jason.encode!(info))
        end

      _ ->
        send_resp(conn, 400, Jason.encode!(%{error: "Invalid PID format"}))
    end
  end

  match _ do
    send_resp(conn, 404, "Not Found")
  end
end
