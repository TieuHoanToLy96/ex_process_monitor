defmodule ExProcessMonitorTest do
  use ExUnit.Case
  doctest ExProcessMonitor

  test "greets the world" do
    assert ExProcessMonitor.hello() == :world
  end
end
