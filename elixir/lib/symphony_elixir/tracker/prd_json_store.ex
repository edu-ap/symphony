defmodule SymphonyElixir.Tracker.PrdJsonStore do
  @moduledoc """
  Single-writer agent that owns the on-disk PRD JSON file. All
  mutations go through here so concurrent ticks of the Symphony
  orchestrator cannot interleave writes. Reads re-load from disk so
  external edits (a human, a Lean 4 MatterState oracle process)
  are picked up `monotonically` [advance-only, no rollback].

  The store is started lazily on first use rather than from the
  application supervisor so it stays a no-op when a different
  tracker.kind is configured.
  """

  use Agent

  alias SymphonyElixir.Config

  def start_link(_) do
    Agent.start_link(fn -> nil end, name: __MODULE__)
  end

  def read do
    ensure_started!()

    case File.read(path()) do
      {:ok, raw} ->
        case Jason.decode(raw) do
          {:ok, %{"tickets" => tickets}} when is_list(tickets) -> {:ok, tickets}
          {:ok, list} when is_list(list) -> {:ok, list}
          {:ok, _} -> {:error, :prd_json_shape_invalid}
          {:error, e} -> {:error, {:prd_json_decode_error, e}}
        end

      {:error, :enoent} ->
        {:ok, []}

      {:error, e} ->
        {:error, {:prd_json_read_error, e}}
    end
  end

  def update(fun) when is_function(fun, 1) do
    ensure_started!()

    Agent.get_and_update(__MODULE__, fn _ ->
      case read() do
        {:ok, tickets} ->
          new_tickets = fun.(tickets)
          payload = Jason.encode!(%{"tickets" => new_tickets}, pretty: true)

          case File.write(path(), payload) do
            :ok -> {:ok, nil}
            {:error, e} -> {{:error, {:prd_json_write_error, e}}, nil}
          end

        {:error, _} = e ->
          {e, nil}
      end
    end)
  end

  defp ensure_started! do
    case Process.whereis(__MODULE__) do
      nil ->
        {:ok, _} = start_link([])
        :ok

      _ ->
        :ok
    end
  end

  defp path do
    Config.settings!()
    |> get_in([Access.key(:tracker), Access.key(:prd_json_path)]) ||
      System.get_env("SYMPHONY_PRD_JSON_PATH") ||
      "prd.json"
  end
end
