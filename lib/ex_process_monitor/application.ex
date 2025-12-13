# lib/ex_process_monitor/application.ex
defmodule ExProcessMonitor.Application do
  @moduledoc false
  use Application

  @impl true
  def start(_, _) do
    children = [
    ]

    opts = [strategy: :one_for_one]
    Supervisor.start_link(children, opts)
  end
end
