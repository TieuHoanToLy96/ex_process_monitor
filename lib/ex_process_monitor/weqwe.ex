defmodule TestCpu do
  require Logger

  @doc """
  Lấy top processes kèm thông tin chi tiết và stacktrace
  """
  def get_top_processes_with_stacktrace(limit, stacktrace_depth \\ 10) do
    :recon.proc_window(:reductions, limit, 5000)
    |> Enum.map(fn {pid, reductions, info} ->
      process_details = get_process_details_with_stacktrace(pid, stacktrace_depth)

      Map.merge(process_details, %{
        reductions_window: reductions,
        reductions_per_sec: reductions / 5,
        window_info: info
      })
    end)
  end

  @doc """
  Lấy chi tiết process kèm stacktrace
  """
  def get_process_details_with_stacktrace(pid, stacktrace_depth \\ 10) do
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
      :garbage_collection,
      :backtrace,
      :dictionary,
      :group_leader
    ]) do
      info when is_list(info) ->
        info_map = Enum.into(info, %{})

        %{
          pid: pid,
          node: Node.self(),
          registered_name: get_registered_name_from_info(info),
          current_function: format_mfa(info_map[:current_function]),
          initial_call: format_mfa(info_map[:initial_call]),
          reductions: info_map[:reductions] || 0,
          memory: info_map[:memory] || 0,
          message_queue_len: info_map[:message_queue_len] || 0,
          status: info_map[:status] || :unknown,
          heap_size: info_map[:heap_size] || 0,
          total_heap_size: info_map[:total_heap_size] || 0,
          garbage_collection: info_map[:garbage_collection] || %{},
          backtrace: parse_backtrace(info_map[:backtrace], stacktrace_depth),
          dictionary_size: length(info_map[:dictionary] || []),
          group_leader: inspect(info_map[:group_leader]),
          # Thông tin thêm về stacktrace hiện tại
          current_stacktrace: get_current_stacktrace(pid, stacktrace_depth),
          # Process state từ dictionary
          state: extract_state_from_dictionary(info_map[:dictionary])
        }

      nil ->
        %{
          pid: pid,
          error: :process_not_found,
          node: Node.self()
        }
    end
  end

  @doc """
  Lấy stacktrace hiện tại của process (nếu process đang chạy trong function)
  """
  def get_current_stacktrace(pid, depth \\ 10) do
    try do
      # Thử lấy current_stacktrace từ erlang process info
      case :erlang.process_info(pid, :current_stacktrace) do
        {:current_stacktrace, stacktrace} ->
          stacktrace
          |> Enum.take(depth)
          |> Enum.map(&format_stacktrace_item/1)

        _ ->
          # Fallback: lấy từ backtrace
          case Process.info(pid, :backtrace) do
            {:backtrace, trace} -> parse_backtrace(trace, depth)
            _ -> []
          end
      end
    rescue
      _ ->
        []
    end
  end

  @doc """
  Lấy stacktrace của function đang thực thi trong process
  """
  def get_function_stacktrace(pid, depth \\ 20) do
    get_current_stacktrace(pid, depth)
  end

  @doc """
  Lấy tất cả processes có stacktrace chi tiết
  """
  def get_all_processes_with_stacktrace(limit \\ 50, stacktrace_depth \\ 5) do
    Process.list()
    |> Enum.map(&get_process_details_with_stacktrace(&1, stacktrace_depth))
    |> Enum.sort_by(& &1.reductions, :desc)
    |> Enum.take(limit)
  end

  @doc """
  Tìm process đang thực thi một function cụ thể
  """
  def find_processes_by_function(module, function, arity \\ nil) do
    Process.list()
    |> Enum.filter(fn pid ->
      case Process.info(pid, :current_function) do
        {:current_function, {m, f, a}} ->
          cond do
            arity -> m == module and f == function and a == arity
            true -> m == module and f == function
          end
        _ -> false
      end
    end)
    |> Enum.map(&get_process_details_with_stacktrace(&1))
  end

  # Helper functions - FIXED VERSION

  defp parse_backtrace(nil, _depth), do: []
  defp parse_backtrace(backtrace, depth) when is_binary(backtrace) do
    backtrace
    |> String.split("\n")
    |> Enum.filter(&(String.trim(&1) != ""))
    |> Enum.map(&String.trim/1)
    |> Enum.take(depth)
  end
  defp parse_backtrace(_, _), do: []

  defp format_mfa(nil), do: "unknown"
  defp format_mfa({module, function, arity}) do
    "#{inspect(module)}.#{function}/#{arity}"
  end
  defp format_mfa(other), do: inspect(other)

  defp format_stacktrace_item({module, function, arity, location}) do
    file = location[:file] || "unknown"
    line = location[:line] || 0
    %{
      module: inspect(module),
      function: "#{function}/#{arity}",
      file: file,
      line: line,
      location: "#{file}:#{line}"
    }
  end
  defp format_stacktrace_item({module, function, arity}) do
    %{
      module: inspect(module),
      function: "#{function}/#{arity}",
      file: "unknown",
      line: 0
    }
  end
  defp format_stacktrace_item(other) do
    %{
      raw: inspect(other)
    }
  end

  defp extract_state_from_dictionary(nil), do: nil
  defp extract_state_from_dictionary(dict) do
    # Tìm state trong process dictionary (phổ biến trong GenServer)
    case Enum.find(dict, fn {key, _} ->
      key in ['$initial_call', '$ancestors', :"$initial_call", :"$ancestors"]
    end) do
      nil ->
        # Tìm các state quan trọng khác
        dict
        |> Enum.filter(fn {key, _} ->
          is_atom(key) and not String.starts_with?(Atom.to_string(key), "$")
        end)
        |> Enum.take(5)
        |> Enum.into(%{})

      {_, state} ->
        state
    end
  end

  # FIXED: Xử lý registered_name từ recon.proc_window và Process.info
  defp get_registered_name_from_info(info) when is_list(info) do
    case Keyword.get(info, :registered_name) do
      name when is_atom(name) -> Atom.to_string(name)
      [] -> "unnamed"  # recon.proc_window trả về []
      nil -> "unnamed" # Process.info trả về nil
      other -> inspect(other)
    end
  end

  # Function original nhưng sửa để tương thích
  def get_top_processes(limit) do
    :recon.proc_window(:reductions, limit, 5000)
    |> Enum.map(fn {pid, reductions, info} ->
      %{
        pid: pid,
        reductions: reductions,
        reductions_per_sec: reductions / 5,
        registered_name: get_registered_name_from_info(info),  # Sử dụng function đã fix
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
        info_map = Enum.into(info, %{})

        %{
          pid: pid,
          node: Node.self(),
          registered_name: get_registered_name_from_info(info),
          current_function: format_mfa(info_map[:current_function]),
          initial_call: format_mfa(info_map[:initial_call]),
          reductions: info_map[:reductions] || 0,
          memory: info_map[:memory] || 0,
          message_queue_len: info_map[:message_queue_len] || 0,
          status: info_map[:status] || :unknown,
          heap_size: info_map[:heap_size] || 0,
          total_heap_size: info_map[:total_heap_size] || 0,
          garbage_collection: info_map[:garbage_collection] || %{}
        }

      nil ->
        {:error, :process_not_found}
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
end
