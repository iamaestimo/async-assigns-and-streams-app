defmodule AnalyticsDashboardWeb.PageControllerTest do
  use AnalyticsDashboardWeb.ConnCase

  test "GET /", %{conn: conn} do
    conn = get(conn, ~p"/")
    assert html_response(conn, 200) =~ "Job Market Overview"
  end
end
