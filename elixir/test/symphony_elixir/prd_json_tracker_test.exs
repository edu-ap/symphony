defmodule SymphonyElixir.Tracker.PrdJsonTest do
  use ExUnit.Case, async: false

  alias SymphonyElixir.Linear.Issue
  alias SymphonyElixir.Tracker.{PrdJson, PrdJsonStore}

  setup do
    dir = System.tmp_dir!()
    path = Path.join(dir, "prd_#{:erlang.unique_integer([:positive])}.json")

    payload =
      Jason.encode!(%{
        "tickets" => [
          %{
            "id" => "T-1",
            "title" => "Pull MatterState",
            "description" => "",
            "state" => "Backlog",
            "business_value" => 8,
            "time_criticality" => 5,
            "risk_reduction" => 3,
            "job_size" => 4
          },
          %{
            "id" => "T-2",
            "title" => "Refactor doc graph",
            "description" => "",
            "state" => "Backlog",
            "business_value" => 2,
            "time_criticality" => 1,
            "risk_reduction" => 1,
            "job_size" => 8
          },
          %{
            "id" => "T-3",
            "title" => "Already shipped",
            "description" => "",
            "state" => "Done",
            "business_value" => 9,
            "time_criticality" => 9,
            "risk_reduction" => 9,
            "job_size" => 1
          }
        ]
      })

    File.write!(path, payload)
    System.put_env("SYMPHONY_PRD_JSON_PATH", path)

    # Force a fresh agent so the path env var is picked up.
    case Process.whereis(PrdJsonStore) do
      nil -> :ok
      pid -> Agent.stop(pid)
    end

    on_exit(fn ->
      File.rm_rf!(path)
      System.delete_env("SYMPHONY_PRD_JSON_PATH")
    end)

    {:ok, path: path}
  end

  test "fetch_candidate_issues returns only active tickets, WSJF-sorted" do
    assert {:ok, [%Issue{id: "T-1"}, %Issue{id: "T-2"}]} = PrdJson.fetch_candidate_issues()
  end

  test "fetch_issues_by_states filters case-insensitively" do
    assert {:ok, [%Issue{id: "T-3"}]} = PrdJson.fetch_issues_by_states(["done"])
  end

  test "update_issue_state writes back idempotently" do
    assert :ok = PrdJson.update_issue_state("T-1", "In Progress")
    assert :ok = PrdJson.update_issue_state("T-1", "In Progress")

    {:ok, after_update} = PrdJsonStore.read()
    t1 = Enum.find(after_update, &(&1["id"] == "T-1"))
    assert t1["state"] == "In Progress"
  end

  test "create_comment appends without losing prior comments" do
    assert :ok = PrdJson.create_comment("T-2", "first")
    assert :ok = PrdJson.create_comment("T-2", "second")

    {:ok, after_update} = PrdJsonStore.read()
    t2 = Enum.find(after_update, &(&1["id"] == "T-2"))
    assert length(t2["comments"]) == 2
    assert Enum.map(t2["comments"], & &1["body"]) == ["first", "second"]
  end
end
