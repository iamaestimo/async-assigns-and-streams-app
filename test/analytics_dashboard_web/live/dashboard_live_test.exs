defmodule AnalyticsDashboardWeb.DashboardLiveTest do
  use AnalyticsDashboardWeb.ConnCase

  import Phoenix.LiveViewTest

  alias AnalyticsDashboard.JobMarket.JobListing
  alias AnalyticsDashboard.Repo

  setup do
    now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

    Repo.insert!(%JobListing{
      id: "listing-1",
      title: "Platform Engineer",
      company_name: "Acme Corp",
      category_label: "Engineering",
      category_tag: "engineering",
      country: "United States",
      location_display: "New York, NY",
      location_area: "New York",
      contract_type: "Permanent",
      contract_time: "Full-time",
      salary_min: 100_000,
      salary_max: 140_000,
      salary_mid: 120_000,
      inserted_at: now,
      updated_at: now
    })

    Repo.insert!(%JobListing{
      id: "listing-2",
      title: "Data Analyst",
      company_name: "Globex",
      category_label: "Analytics",
      category_tag: "analytics",
      country: "Canada",
      location_display: "Toronto, ON",
      location_area: "Toronto",
      contract_type: "Contract",
      contract_time: "Part-time",
      salary_min: 60_000,
      salary_max: 80_000,
      salary_mid: 70_000,
      inserted_at: now,
      updated_at: now
    })

    :ok
  end

  test "renders imported job listings", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")

    render(view)
    render_async(view)
    render(view)

    assert has_element?(view, "tbody#job-listings")
    assert render(view) =~ "Platform Engineer"
    assert render(view) =~ "Data Analyst"
  end

  test "filters listings by search term", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")

    render(view)
    render_async(view)
    render(view)

    view
    |> element("form[phx-submit=search]")
    |> render_submit(%{"q" => "Data"})

    render_async(view)
    render(view)

    refute render(view) =~ "Platform Engineer"
    assert render(view) =~ "Data Analyst"
  end

  test "changes pages via pagination controls", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")

    render(view)
    render_async(view)
    render(view)

    view
    |> element("form[phx-change=change_per_page]")
    |> render_change(%{"per_page" => "1"})

    render_async(view)
    render(view)

    assert render(view) =~ "Platform Engineer"
    refute render(view) =~ "Data Analyst"

    view
    |> element("button[phx-value-page=\"2\"]")
    |> render_click()

    render_async(view)
    render(view)

    assert render(view) =~ "Data Analyst"
  end
end
