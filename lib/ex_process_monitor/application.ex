# lib/ex_process_monitor/application.ex
defmodule ExProcessMonitor.Application do
  @moduledoc false
  use Application

  @impl true
  def start(_type, _args) do
    children = [
      ExProcessMonitor.Supervisor
    ]

    opts = [strategy: :one_for_one, name: ExProcessMonitor.Supervisor]
    Supervisor.start_link(children, opts)
  end
end
