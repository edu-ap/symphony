defmodule SymphonyElixir.Tracker.PrdJson do
  @moduledoc """
  Flat-file tracker adapter — claritas downstream patch.

  Reads tickets from a JSON file on disk and writes state transitions
  + comments back to it `idempotently` [safe to repeat without change].
  Designed for two use cases:

    1. Local development without a Linear workspace.
    2. The `WSJF queue` ranking pattern from claritas Phase 2: tickets
       are scored offline by a `MatterState` oracle and the orchestrator
       just pops the highest-scoring eligible one.

  The file format is intentionally compatible with the canonical
  `Issue` struct so the rest of Symphony does not care which adapter
  is in use — `extensional` [observable-from-outside] parity with
  Linear.

  Concurrent writes are serialised through a single agent
  (`PrdJsonStore`) which holds the file lock. Read paths bypass the
  agent and re-read on every call so external edits (e.g. a human
  editing the JSON) are picked up on the next tick.
  """

  @behaviour SymphonyElixir.Tracker

  alias SymphonyElixir.Linear.Issue
  alias SymphonyElixir.Tracker.PrdJsonStore

  @impl true
  def fetch_candidate_issues do
    with {:ok, tickets} <- load() do
      {:ok,
       tickets
       |> Enum.filter(&candidate?/1)
       |> Enum.sort_by(&wsjf/1, :desc)
       |> Enum.map(&to_issue/1)}
    end
  end

  @impl true
  def fetch_issues_by_states(state_names) do
    wanted = MapSet.new(Enum.map(state_names, &normalize/1))

    with {:ok, tickets} <- load() do
      {:ok,
       tickets
       |> Enum.filter(fn t -> MapSet.member?(wanted, normalize(t["state"])) end)
       |> Enum.map(&to_issue/1)}
    end
  end

  @impl true
  def fetch_issue_states_by_ids(ids) do
    wanted = MapSet.new(ids)

    with {:ok, tickets} <- load() do
      {:ok,
       tickets
       |> Enum.filter(fn t -> MapSet.member?(wanted, t["id"]) end)
       |> Enum.map(&to_issue/1)}
    end
  end

  @impl true
  def create_comment(issue_id, body) do
    PrdJsonStore.update(fn tickets ->
      Enum.map(tickets, fn
        %{"id" => ^issue_id} = t ->
          comments = (t["comments"] || []) ++ [%{"body" => body, "ts" => now_iso8601()}]
          Map.put(t, "comments", comments)

        other ->
          other
      end)
    end)
  end

  @impl true
  def update_issue_state(issue_id, state_name) do
    PrdJsonStore.update(fn tickets ->
      Enum.map(tickets, fn
        %{"id" => ^issue_id} = t -> Map.put(t, "state", state_name)
        other -> other
      end)
    end)
  end

  # -- helpers ----------------------------------------------------------------

  defp load, do: PrdJsonStore.read()

  defp candidate?(%{"state" => state}) when is_binary(state) do
    s = normalize(state)
    s in ~w(backlog todo in_progress in\u00a0progress)
  end

  defp candidate?(_), do: false

  # WSJF — Weighted Shortest Job First. Higher score = picked sooner.
  # Numerator: business value + time criticality + risk reduction.
  # Denominator: job size. Same denotation as the SAFe formula.
  defp wsjf(%{} = t) do
    bv = num(t["business_value"], 1)
    tc = num(t["time_criticality"], 1)
    rr = num(t["risk_reduction"], 1)
    sz = max(num(t["job_size"], 1), 1)
    (bv + tc + rr) / sz
  end

  defp to_issue(%{} = t) do
    %Issue{
      id: t["id"],
      identifier: t["id"],
      title: t["title"] || "",
      description: t["description"] || "",
      state: t["state"] || "Backlog",
      url: t["url"] || ""
    }
  end

  defp normalize(s) when is_binary(s), do: s |> String.trim() |> String.downcase()
  defp normalize(_), do: ""

  defp num(v, _default) when is_number(v), do: v * 1.0
  defp num(_, default), do: default * 1.0

  defp now_iso8601, do: DateTime.utc_now() |> DateTime.to_iso8601()
end
